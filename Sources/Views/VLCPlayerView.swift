import SwiftUI
import MobileVLCKit

final class VLCPlayerController: ObservableObject {
    let mediaPlayer = VLCMediaPlayer()
    weak var videoView: UIView?

    @Published var isPlaying = false
    @Published var statusText = "Đang kết nối..."

    func play(url: URL) {
        mediaPlayer.stop()
        let media = VLCMedia(url: url)
        media.addOptions([
            "network-caching": 300,
            "rtsp-tcp": true
        ])
        mediaPlayer.media = media
        mediaPlayer.play()
        DispatchQueue.main.async {
            self.isPlaying = true
            self.statusText = "Đang phát trực tiếp"
        }
    }

    func stop() {
        mediaPlayer.stop()
        DispatchQueue.main.async {
            self.isPlaying = false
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
