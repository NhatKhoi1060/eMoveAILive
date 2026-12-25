import SwiftUI
import UIKit
import MobileVLCKit

final class VLCPlayerController: NSObject, ObservableObject, VLCMediaPlayerDelegate {
    let mediaPlayer = VLCMediaPlayer()
    weak var videoView: UIView?

    @Published var isPlaying = false
    @Published var isPaused = false
    @Published var isMuted = false
    @Published var isRecording = false
    @Published var statusText = "Đang kết nối..."
    @Published var recordingToast: String?

    override init() {
        super.init()
        mediaPlayer.delegate = self
    }

    func play(url: URL) {
        mediaPlayer.stop()
        let media = VLCMedia(url: url)
        media.addOptions([
            "network-caching": 250,
            "rtsp-tcp": true
        ])
        mediaPlayer.media = media
        mediaPlayer.play()
        mediaPlayer.audio?.volume = isMuted ? 0 : 100
        DispatchQueue.main.async {
            self.isPlaying = true
            self.isPaused = false
            self.statusText = "Trực tuyến"
        }
    }

    func togglePause() {
        if isPaused {
            mediaPlayer.play()
            isPaused = false
            statusText = "Trực tuyến"
        } else {
            mediaPlayer.pause()
            isPaused = true
            statusText = "Đã tạm dừng"
        }
    }

    func toggleMute() {
        isMuted.toggle()
        mediaPlayer.audio?.volume = isMuted ? 0 : 100
    }

    func toggleRecording() {
        if isRecording {
            _ = mediaPlayer.stopRecording()
            isRecording = false
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let recDir = docs.appendingPathComponent("NKRLRecordings", isDirectory: true)
            if !FileManager.default.fileExists(atPath: recDir.path) {
                try? FileManager.default.createDirectory(at: recDir, withIntermediateDirectories: true)
            }
            _ = mediaPlayer.startRecording(atPath: recDir.path)
            isRecording = true
        }
    }

    func stop() {
        if isRecording {
            _ = mediaPlayer.stopRecording()
            isRecording = false
        }
        mediaPlayer.stop()
        DispatchQueue.main.async {
            self.isPlaying = false
            self.isPaused = false
            self.statusText = "Đã dừng"
        }
    }

    func captureSnapshot() -> UIImage? {
        guard let view = videoView, view.bounds.width > 0, view.bounds.height > 0 else {
            return nil
        }
        let renderer = UIGraphicsImageRenderer(bounds: view.bounds)
        return renderer.image { _ in
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: false)
        }
    }

    // MARK: - VLCMediaPlayerDelegate
    func mediaPlayerStateChanged(_ aNotification: Notification) {
        DispatchQueue.main.async {
            switch self.mediaPlayer.state {
            case .opening, .buffering:
                self.statusText = "Đang tải luồng..."
            case .playing:
                self.isPlaying = true
                self.isPaused = false
                self.statusText = "Trực tuyến"
            case .paused:
                self.isPaused = true
                self.statusText = "Đã tạm dừng"
            case .error:
                self.isPlaying = false
                self.statusText = "Mất kết nối luồng"
            case .ended, .stopped:
                self.isPlaying = false
                self.statusText = "Đã ngắt kết nối"
            default:
                break
            }
        }
    }

    func mediaPlayer(_ player: VLCMediaPlayer, recordingStoppedAtPath path: String) {
        DispatchQueue.main.async {
            self.isRecording = false
            if UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(path) {
                UISaveVideoAtPathToSavedPhotosAlbum(path, nil, nil, nil)
                self.recordingToast = "Đã lưu video ghi hình vào Thư viện ảnh!"
            } else {
                self.recordingToast = "Đã lưu video ghi hình trong ứng dụng!"
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                self.recordingToast = nil
            }
        }
    }
}

struct VLCPlayerView: UIViewRepresentable {
    @ObservedObject var controller: VLCPlayerController

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        controller.mediaPlayer.drawable = view
        controller.videoView = view
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        if controller.mediaPlayer.drawable as? UIView !== uiView {
            controller.mediaPlayer.drawable = uiView
        }
        controller.videoView = uiView
    }
}
