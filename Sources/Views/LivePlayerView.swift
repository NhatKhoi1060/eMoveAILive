import SwiftUI

struct LivePlayerView: View {
    let camera: CameraConfig

    @Environment(\.presentationMode) private var presentationMode
    @StateObject private var playerController = VLCPlayerController()
    @StateObject private var aiDetector = AIDetector()

    @State private var aiEnabled = true
    @State private var snapshotBanner: String?

    private let aiTimer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            GeometryReader { geo in
                ZStack {
                    VLCPlayerView(controller: playerController)
                        .frame(width: geo.size.width, height: geo.size.height)

                    if aiEnabled {
                        ForEach(aiDetector.detections) { box in
                            let rect = CGRect(
                                x: box.rect.origin.x * geo.size.width,
                                y: box.rect.origin.y * geo.size.height,
                                width: box.rect.width * geo.size.width,
                                height: box.rect.height * geo.size.height
                            )
                            ZStack(alignment: .topLeading) {
                                Rectangle()
                                    .stroke(box.isPerson ? Color.red : Color.yellow, lineWidth: 2.5)
                                    .frame(width: rect.width, height: rect.height)

                                Text(box.label)
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(box.isPerson ? Color.red : Color.yellow)
                                    .foregroundColor(box.isPerson ? .white : .black)
                            }
                            .position(x: rect.midX, y: rect.midY)
                        }
                    }
                }
            }
            .ignoresSafeArea()

            VStack {
                // Top Bar
                HStack {
                    Button {
                        playerController.stop()
                        presentationMode.wrappedValue.dismiss()
                    } label: {
                        Label("Đóng", systemImage: "xmark.circle.fill")
                            .padding(8)
                            .background(Color.black.opacity(0.6))
                            .foregroundColor(.white)
                            .cornerRadius(10)
                    }

                    Spacer()

                    Text(camera.name)
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.6))
                        .cornerRadius(10)

                    Spacer()

                    Button(action: takeSnapshot) {
                        Image(systemName: "camera.fill")
                            .padding(10)
                            .background(Color.black.opacity(0.6))
                            .foregroundColor(.white)
                            .clipShape(Circle())
                    }
                }
                .padding()

                if aiEnabled, let alert = aiDetector.alertMessage {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text(alert)
                            .font(.subheadline.bold())
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.red.opacity(0.9))
                    .foregroundColor(.white)
                    .cornerRadius(10)
                    .padding(.horizontal)
                }

                if let snapshotBanner = snapshotBanner {
                    Text(snapshotBanner)
                        .font(.caption.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.green.opacity(0.85))
                        .foregroundColor(.white)
                        .cornerRadius(8)
                }

                Spacer()

                // Bottom Controls
                HStack {
                    Toggle(isOn: $aiEnabled) {
                        Label("AI Nhận diện", systemImage: "brain.head.profile")
                            .foregroundColor(.white)
                    }
                    .onChange(of: aiEnabled) { enabled in
                        if !enabled { aiDetector.reset() }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.65))
                    .cornerRadius(12)
                }
                .padding()
            }
        }
        .onAppear {
            if let url = camera.buildRTSPURL() {
                playerController.play(url: url)
            }
        }
        .onDisappear {
            playerController.stop()
        }
        .onReceive(aiTimer) { _ in
            guard aiEnabled, let frame = playerController.captureSnapshot() else { return }
            aiDetector.analyze(image: frame)
        }
    }

    private func takeSnapshot() {
        guard let image = playerController.captureSnapshot() else { return }
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
        snapshotBanner = "Đã lưu ảnh vào Thư viện!"
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            snapshotBanner = nil
        }
    }
}
