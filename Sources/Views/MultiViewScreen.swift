import SwiftUI

struct MultiViewScreen: View {
    let cameras: [CameraConfig]
    let onSelectCamera: (CameraConfig) -> Void

    @Environment(\.presentationMode) private var presentationMode
    @EnvironmentObject private var store: CameraStore
    @StateObject private var networkMonitor = NetworkMonitor()

    var body: some View {
        NavigationView {
            GeometryReader { geo in
                let cols = 2
                let width = (geo.size.width - 12) / CGFloat(cols)
                let height = max(180, (geo.size.height - 24) / 2)

                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4)], spacing: 4) {
                        ForEach(cameras) { cam in
                            MultiCellPlayer(
                                camera: cam,
                                route: networkMonitor.route,
                                cloudConfig: store.cloudConfig
                            )
                            .frame(width: width, height: height)
                            .cornerRadius(8)
                            .onTapGesture {
                                onSelectCamera(cam)
                            }
                        }
                    }
                    .padding(4)
                }
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("Xem nhiều camera (\(cameras.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        presentationMode.wrappedValue.dismiss()
                    }
                    .foregroundColor(.white)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct MultiCellPlayer: View {
    let camera: CameraConfig
    let route: ConnectionRoute
    let cloudConfig: ImouCloudConfig

    @StateObject private var controller = VLCPlayerController()

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            VLCPlayerView(controller: controller)
                .background(Color.black)

            HStack(spacing: 6) {
                Circle()
                    .fill(controller.isPlaying ? Color.green : Color.orange)
                    .frame(width: 7, height: 7)
                Text(camera.name)
                    .font(.caption2.bold())
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.black.opacity(0.65))
            .cornerRadius(6)
            .padding(6)
        }
        .onAppear {
            start()
        }
        .onDisappear {
            controller.stop()
        }
    }

    private func start() {
        if route == .cellular, !camera.hasRemoteAddress, cloudConfig.isConfigured, let sn = camera.serialNumber {
            ImouCloudService.shared.fetchLiveHLSURL(serialNumber: sn, streamId: 1, config: cloudConfig) { res in
                if case .success(let url) = res {
                    DispatchQueue.main.async {
                        controller.play(url: url)
                    }
                }
            }
            return
        }
        let preferRemote = (route == .cellular) && camera.hasRemoteAddress
        if let url = camera.buildRTSPURL(preferRemote: preferRemote, subtype: 1) {
            controller.play(url: url)
        }
    }
}
