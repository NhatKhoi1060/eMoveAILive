import Foundation
import UIKit
import Vision
import CoreImage
import UserNotifications

struct DetectionBox: Identifiable {
    let id = UUID()
    /// Normalized bounding box in UIKit/SwiftUI coordinates (origin top-left, 0...1).
    let rect: CGRect
    let label: String
    let isPerson: Bool
}

final class AIDetector: ObservableObject {
    @Published var detections: [DetectionBox] = []
    @Published var alertMessage: String?

    private let analysisQueue = DispatchQueue(label: "com.emoveai.live.ai", qos: .userInitiated)
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    private var isAnalyzing = false
    private var previousImage: CIImage?
    private var lastAlertDate: Date = .distantPast
    private let alertCooldown: TimeInterval = 5.0

    func reset() {
        analysisQueue.async {
            self.previousImage = nil
            DispatchQueue.main.async {
                self.detections = []
                self.alertMessage = nil
            }
        }
    }

    func analyze(image: UIImage) {
        guard !isAnalyzing, let cgImage = image.cgImage else { return }
        isAnalyzing = true

        analysisQueue.async { [weak self] in
            guard let self = self else { return }
            defer { self.isAnalyzing = false }

            var boxes: [DetectionBox] = []
            var detectedPerson = false
            var detectedMotion = false

            // 1. On-device Person Detection using Apple Vision
            let humanRequest = VNDetectHumanRectanglesRequest()
            humanRequest.upperBodyOnly = false
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
            do {
                try handler.perform([humanRequest])
                if let results = humanRequest.results {
                    for obs in results where obs.confidence >= 0.45 {
                        detectedPerson = true
                        // Convert Vision normalized rect (bottom-left origin) to top-left origin
                        let flipped = CGRect(
                            x: obs.boundingBox.origin.x,
                            y: 1.0 - obs.boundingBox.origin.y - obs.boundingBox.height,
                            width: obs.boundingBox.width,
                            height: obs.boundingBox.height
                        )
                        let percent = Int(obs.confidence * 100)
                        boxes.append(DetectionBox(rect: flipped, label: "Người \(percent)%", isPerson: true))
                    }
                }
            } catch {
                // Ignore transient Vision frame errors
            }

            // 2. Frame-difference motion detection using CoreImage
            let currentCI = CIImage(cgImage: cgImage)
            if let prev = self.previousImage {
                if let motionScore = self.computeMotionScore(previous: prev, current: currentCI), motionScore > 0.08 {
                    detectedMotion = true
                    if !detectedPerson {
                        boxes.append(
                            DetectionBox(
                                rect: CGRect(x: 0.05, y: 0.05, width: 0.90, height: 0.90),
                                label: "Phát hiện chuyển động",
                                isPerson: false
                            )
                        )
                    }
                }
            }
            self.previousImage = currentCI

            DispatchQueue.main.async {
                self.detections = boxes
                if detectedPerson {
                    self.triggerAlert("Cảnh báo: Phát hiện có người trước camera!")
                } else if detectedMotion {
                    self.triggerAlert("Cảnh báo: Phát hiện chuyển động bất thường!")
                } else {
                    self.alertMessage = nil
                }
            }
        }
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
        let r = Float(bitmap[0]) / 255.0
        let g = Float(bitmap[1]) / 255.0
        let b = Float(bitmap[2]) / 255.0
        return (r + g + b) / 3.0
    }

    private func triggerAlert(_ message: String) {
        alertMessage = message
        let now = Date()
        guard now.timeIntervalSince(lastAlertDate) >= alertCooldown else { return }
        lastAlertDate = now

        let content = UNMutableNotificationContent()
        content.title = "eMove AI Live"
        content.body = message
        content.sound = .default

        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
