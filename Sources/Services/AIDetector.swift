import Foundation
import UIKit
import Vision
import CoreImage
import AudioToolbox
import UserNotifications

struct DetectionBox: Identifiable {
    let id = UUID()
    let rect: CGRect
    let label: String
    let category: EventCategory
}

final class AIDetector: ObservableObject {
    @Published var detections: [DetectionBox] = []
    @Published var alertMessage: String?

    var detectHumans = true
    var detectPets = true
    var detectMotion = true
    var sensitivity: AISensitivity = .medium

    private let analysisQueue = DispatchQueue(label: "com.nkrl.cam.ai", qos: .userInitiated)
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    private var isAnalyzing = false
    private var previousImage: CIImage?
    private var lastAlertDate: Date = .distantPast
    private let alertCooldown: TimeInterval = 6.0

    func reset() {
        analysisQueue.async {
            self.previousImage = nil
            DispatchQueue.main.async {
                self.detections = []
                self.alertMessage = nil
            }
        }
    }

    func analyze(
        image: UIImage,
        playSirenOnAlert: Bool,
        onEventTriggered: @escaping (EventCategory, String, UIImage) -> Void
    ) {
        guard !isAnalyzing, let cgImage = image.cgImage else { return }
        isAnalyzing = true

        let humanEnabled = detectHumans
        let petEnabled = detectPets
        let motionEnabled = detectMotion
        let humanCutoff = sensitivity.humanThreshold
        let motionCutoff = sensitivity.motionThreshold

        analysisQueue.async { [weak self] in
            guard let self = self else { return }
            defer { self.isAnalyzing = false }

            var boxes: [DetectionBox] = []
            var topCategory: EventCategory?

            // 1. Vision requests (Humans + Pets)
            var requests: [VNRequest] = []
            let humanReq = VNDetectHumanRectanglesRequest()
            humanReq.upperBodyOnly = false
            if humanEnabled { requests.append(humanReq) }

            let animalReq = VNRecognizeAnimalsRequest()
            if petEnabled { requests.append(animalReq) }

            if !requests.isEmpty {
                let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
                try? handler.perform(requests)

                if humanEnabled, let results = humanReq.results {
                    for obs in results where obs.confidence >= humanCutoff {
                        topCategory = .person
                        boxes.append(DetectionBox(
                            rect: Self.flipRect(obs.boundingBox),
                            label: "Người \(Int(obs.confidence * 100))%",
                            category: .person
                        ))
                    }
                }

                if petEnabled, let results = animalReq.results {
                    for obs in results where obs.confidence >= humanCutoff {
                        if topCategory == nil { topCategory = .pet }
                        let animalLabel = obs.labels.first?.identifier == "Cat" ? "Mèo" : (obs.labels.first?.identifier == "Dog" ? "Chó" : "Thú cưng")
                        boxes.append(DetectionBox(
                            rect: Self.flipRect(obs.boundingBox),
                            label: "\(animalLabel) \(Int(obs.confidence * 100))%",
                            category: .pet
                        ))
                    }
                }
            }

            // 2. Motion detection
            let currentCI = CIImage(cgImage: cgImage)
            if motionEnabled, let prev = self.previousImage {
                if let score = self.computeMotionScore(previous: prev, current: currentCI), score > motionCutoff {
                    if topCategory == nil {
                        topCategory = .motion
                        boxes.append(DetectionBox(
                            rect: CGRect(x: 0.06, y: 0.06, width: 0.88, height: 0.88),
                            label: "Chuyển động",
                            category: .motion
                        ))
                    }
                }
            }
            self.previousImage = currentCI

            DispatchQueue.main.async {
                self.detections = boxes
                if let category = topCategory {
                    let message: String
                    switch category {
                    case .person:
                        message = "Phát hiện có người trong khung hình!"
                    case .pet:
                        message = "Phát hiện thú cưng di chuyển!"
                    case .motion:
                        message = "Phát hiện chuyển động bất thường!"
                    }
                    self.alertMessage = message
                    self.triggerNotificationAndEvent(
                        category: category,
                        message: message,
                        snapshot: image,
                        playSiren: playSirenOnAlert,
                        onEventTriggered: onEventTriggered
                    )
                } else {
                    self.alertMessage = nil
                }
            }
        }
    }

    private static func flipRect(_ box: CGRect) -> CGRect {
        CGRect(
            x: box.origin.x,
            y: 1.0 - box.origin.y - box.height,
            width: box.width,
            height: box.height
        )
    }

    private func computeMotionScore(previous: CIImage, current: CIImage) -> Float? {
        guard let diffFilter = CIFilter(name: "CIDifferenceBlendMode") else { return nil }
        diffFilter.setValue(current, forKey: kCIInputImageKey)
        diffFilter.setValue(previous, forKey: kCIInputBackgroundImageKey)
        guard let diffOutput = diffFilter.outputImage else { return nil }

        let extent = diffOutput.extent
        guard let avgFilter = CIFilter(name: "CIAreaAverage", parameters: [
            kCIInputImageKey: diffOutput,
            kCIInputExtentKey: CIVector(cgRect: extent)
        ]), let avgOutput = avgFilter.outputImage else {
            return nil
        }

        var bitmap = [UInt8](repeating: 0, count: 4)
        ciContext.render(
            avgOutput,
            toBitmap: &bitmap,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: nil
        )
        return (Float(bitmap[0]) + Float(bitmap[1]) + Float(bitmap[2])) / (3.0 * 255.0)
    }

    private func triggerNotificationAndEvent(
        category: EventCategory,
        message: String,
        snapshot: UIImage,
        playSiren: Bool,
        onEventTriggered: @escaping (EventCategory, String, UIImage) -> Void
    ) {
        let now = Date()
        guard now.timeIntervalSince(lastAlertDate) >= alertCooldown else { return }
        lastAlertDate = now

        onEventTriggered(category, message, snapshot)

        if playSiren {
            AudioServicesPlaySystemSound(1005)
        }

        let content = UNMutableNotificationContent()
        content.title = "NKRL Cảnh báo AI"
        content.body = message
        content.sound = .default

        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
