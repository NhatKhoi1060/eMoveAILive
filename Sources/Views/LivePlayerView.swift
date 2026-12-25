import SwiftUI

struct LivePlayerView: View {
    let camera: CameraConfig

    @Environment(\.presentationMode) private var presentationMode
    @StateObject private var playerController = VLCPlayerController()
    @StateObject private var aiDetector = AIDetector()
    @StateObject private var networkMonitor = NetworkMonitor()

    @State private var aiEnabled = true
    @State private var snapshotBanner: String?
    @State private var connectionWarning: String?
    @State private var currentRouteLabel = ""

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

                    VStack(spacing: 2) {
                        Text(camera.name)
                            .font(.headline)
                            .foregroundColor(.white)
                        if !currentRouteLabel.isEmpty {
                            Text(currentRouteLabel)
                                .font(.caption2)
                                .foregroundColor(.green)
                        }
                    }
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

                if let warning = connectionWarning {
                    Text(warning)
                        .font(.caption.bold())
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.orange.opacity(0.9))
                        .foregroundColor(.white)
                        .cornerRadius(10)
                        .padding(.horizontal)
                }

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
            startStream(for: networkMonitor.route)
        }
        .onChange(of: networkMonitor.route) { newRoute in
            startStream(for: newRoute)
        }
        .onDisappear {
            playerController.stop()
        }
        .onReceive(aiTimer) { _ in
            guard aiEnabled, let frame = playerController.captureSnapshot() else { return }
            aiDetector.analyze(image: frame)
        }
    }

    private func startStream(for route: ConnectionRoute) {
        if route == .cellular && !camera.hasRemoteAddress {
            connectionWarning = "Đang dùng 4G: Camera này chưa có địa chỉ từ xa (DDNS/VPN), chỉ xem được khi cùng Wi-Fi hoặc bật VPN về mạng nhà."
            currentRouteLabel = "4G (thiếu địa chỉ từ xa)"
        } else {
            connectionWarning = nil
            currentRouteLabel = (route == .cellular) ? "4G / Từ xa" : "Wi-Fi nội bộ"
        }

        let preferRemote = (route == .cellular) && camera.hasRemoteAddress
        if let url = camera.buildRTSPURL(preferRemote: preferRemote) {
            playerController.play(url: url)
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
