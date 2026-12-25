import SwiftUI
import AudioToolbox

struct LivePlayerView: View {
    let camera: CameraConfig

    @Environment(\.presentationMode) private var presentationMode
    @EnvironmentObject private var store: CameraStore

    @StateObject private var playerController = VLCPlayerController()
    @StateObject private var aiDetector = AIDetector()
    @StateObject private var ptzService = ONVIFPTZService()
    @StateObject private var networkMonitor = NetworkMonitor()

    @State private var aiEnabled: Bool = true
    @State private var isHD: Bool = true
    @State private var selectedPanel: LiveControlPanel = .ptz
    @State private var zoomScale: CGFloat = 1.0
    @State private var lastZoomScale: CGFloat = 1.0
    @State private var snapshotBanner: String?
    @State private var connectionBanner: String?
    @State private var routeBadgeText: String = "Wi-Fi"
    @State private var sirenActive = false
    @State private var isPTZDragging = false
    @State private var previewEvent: SecurityEvent?

    private let aiTimer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    enum LiveControlPanel: String, CaseIterable {
        case ptz = "Điều khiển PTZ"
        case ai = "AI & Bảo vệ"
        case events = "Sự kiện hôm nay"
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top Dark Bar (Imou Life style)
            HStack {
                Button {
                    saveLatestThumbnail()
                    playerController.stop()
                    presentationMode.wrappedValue.dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.title3.bold())
                        .foregroundColor(.white)
                        .padding(8)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(camera.name)
                        .font(.headline)
                        .foregroundColor(.white)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Circle()
                            .fill(playerController.isPlaying ? Color.green : Color.orange)
                            .frame(width: 7, height: 7)
                        Text("\(playerController.statusText) • \(routeBadgeText)")
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.75))
                    }
                }

                Spacer()

                Text(isHD ? "HD" : "SD")
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(NKRLTheme.orange)
                    .foregroundColor(.white)
                    .cornerRadius(6)
                    .onTapGesture {
                        isHD.toggle()
                        startStream(for: networkMonitor.route)
                    }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(NKRLTheme.navy)

            // Video Player Viewport (16:10 / responsive)
            ZStack {
                Color.black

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
                                let boxColor = color(for: box.category)

                                ZStack(alignment: .topLeading) {
                                    ReticleCornersShape()
                                        .stroke(boxColor, lineWidth: 2.5)
                                        .frame(width: rect.width, height: rect.height)

                                    Text(box.label)
                                        .font(.system(size: 10, weight: .bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(boxColor)
                                        .foregroundColor(.white)
                                        .cornerRadius(4)
                                }
                                .position(x: rect.midX, y: rect.midY)
                            }
                        }
                    }
                    .scaleEffect(zoomScale)
                    .gesture(
                        MagnificationGesture()
                            .onChanged { value in
                                zoomScale = min(max(lastZoomScale * value, 1.0), 4.0)
                            }
                            .onEnded { _ in
                                lastZoomScale = zoomScale
                            }
                    )
                    .onTapGesture(count: 2) {
                        withAnimation(.spring()) {
                            zoomScale = zoomScale > 1.2 ? 1.0 : 2.0
                            lastZoomScale = zoomScale
                        }
                    }
                }
                .clipped()

                // Floating AI Alert & Banners inside video frame
                VStack {
                    if let warning = connectionBanner {
                        Text(warning)
                            .font(.caption2.bold())
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.orange.opacity(0.92))
                            .foregroundColor(.white)
                            .cornerRadius(8)
                            .padding(.top, 8)
                            .padding(.horizontal, 12)
                    }

                    if aiEnabled, let alert = aiDetector.alertMessage {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                            Text(alert)
                                .font(.caption.bold())
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.red.opacity(0.9))
                        .foregroundColor(.white)
                        .cornerRadius(20)
                        .padding(.top, 8)
                    }

                    if let toast = snapshotBanner ?? playerController.recordingToast {
                        Text(toast)
                            .font(.caption.bold())
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.green.opacity(0.9))
                            .foregroundColor(.white)
                            .cornerRadius(16)
                            .padding(.top, 6)
                    }

                    Spacer()

                    if playerController.isRecording {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 8, height: 8)
                            Text("ĐANG GHI HÌNH")
                                .font(.caption2.bold())
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.65))
                        .cornerRadius(12)
                        .padding(.bottom, 8)
                    }
                }
            }
            .frame(height: 270)

            // Quick Action Toolbar (matching Imou Life)
            HStack(spacing: 0) {
                LiveQuickToolButton(
                    icon: playerController.isPaused ? "play.fill" : "pause.fill",
                    title: playerController.isPaused ? "Phát" : "Tạm dừng",
                    isActive: !playerController.isPaused
                ) {
                    playerController.togglePause()
                }

                LiveQuickToolButton(
                    icon: playerController.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                    title: playerController.isMuted ? "Tắt tiếng" : "Âm thanh",
                    isActive: !playerController.isMuted
                ) {
                    playerController.toggleMute()
                }

                LiveQuickToolButton(
                    icon: "camera.fill",
                    title: "Chụp ảnh",
                    isActive: false
                ) {
                    takeSnapshot()
                }

                LiveQuickToolButton(
                    icon: playerController.isRecording ? "stop.circle.fill" : "record.circle",
                    title: playerController.isRecording ? "Dừng ghi" : "Ghi hình",
                    isActive: playerController.isRecording,
                    activeColor: .red
                ) {
                    playerController.toggleRecording()
                }

                LiveQuickToolButton(
                    icon: "bell.and.waves.left.and.right.fill",
                    title: "Còi hú",
                    isActive: sirenActive,
                    activeColor: .red
                ) {
                    triggerManualSiren()
                }
            }
            .padding(.vertical, 10)
            .background(NKRLTheme.cardBackground)

            Divider()

            // Sub-panel Picker
            Picker("", selection: $selectedPanel) {
                ForEach(LiveControlPanel.allCases, id: \.self) { panel in
                    Text(panel.rawValue).tag(panel)
                }
            }
            .pickerStyle(SegmentedPickerStyle())
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(NKRLTheme.background)

            // Control Panel Area
            ScrollView {
                switch selectedPanel {
                case .ptz:
                    ptzControlPanel
                case .ai:
                    aiControlPanel
                case .events:
                    todayEventsPanel
                }
            }
            .background(NKRLTheme.background)
        }
        .onAppear {
            aiEnabled = camera.aiEnabled
            aiDetector.sensitivity = store.aiSensitivity
            startStream(for: networkMonitor.route)
        }
        .onChange(of: networkMonitor.route) { newRoute in
            startStream(for: newRoute)
        }
        .onDisappear {
            saveLatestThumbnail()
            playerController.stop()
        }
        .onReceive(aiTimer) { _ in
            guard aiEnabled, !playerController.isPaused, let frame = playerController.captureSnapshot() else { return }
            aiDetector.analyze(image: frame, playSirenOnAlert: camera.sirenOnAlert) { category, msg, snap in
                store.recordEvent(camera: camera, category: category, message: msg, snapshot: snap)
                store.updateThumbnail(for: camera.id, image: snap)
            }
        }
        .sheet(item: $previewEvent) { evt in
            EventSnapshotPreviewSheet(event: evt)
        }
    }

    // MARK: - PTZ D-Pad Panel
    private var ptzControlPanel: some View {
        VStack(spacing: 18) {
            Text(ptzService.statusText ?? "Chạm giữ các hướng để xoay camera Imou (ONVIF PTZ)")
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.top, 8)

            ZStack {
                Circle()
                    .fill(NKRLTheme.cardBackground)
                    .frame(width: 196, height: 196)
                    .shadow(color: Color.black.opacity(0.08), radius: 10, y: 4)

                // Up
                ptzDirectionButton(icon: "chevron.up", pan: 0, tilt: 0.6)
                    .offset(y: -64)
                // Down
                ptzDirectionButton(icon: "chevron.down", pan: 0, tilt: -0.6)
                    .offset(y: 64)
                // Left
                ptzDirectionButton(icon: "chevron.left", pan: -0.6, tilt: 0)
                    .offset(x: -64)
                // Right
                ptzDirectionButton(icon: "chevron.right", pan: 0.6, tilt: 0)
                    .offset(x: 64)

                // Center lens icon
                Circle()
                    .fill(NKRLTheme.orangeSoft)
                    .frame(width: 62, height: 62)
                    .overlay(
                        Image(systemName: "viewfinder")
                            .font(.title2)
                            .foregroundColor(NKRLTheme.orange)
                    )
            }

            // Zoom Controls
            HStack(spacing: 20) {
                ptzZoomButton(title: "Phóng to +", zoom: 0.5)
                ptzZoomButton(title: "Thu nhỏ -", zoom: -0.5)
            }
            .padding(.horizontal, 30)
            .padding(.bottom, 20)
        }
    }

    private func ptzDirectionButton(icon: String, pan: Double, tilt: Double) -> some View {
        Image(systemName: icon)
            .font(.title2.bold())
            .foregroundColor(.primary)
            .frame(width: 52, height: 52)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !isPTZDragging, let host = camera.resolvedHostIP else { return }
                        isPTZDragging = true
                        ptzService.move(host: host, username: camera.username, password: camera.password, pan: pan, tilt: tilt, zoom: 0)
                    }
                    .onEnded { _ in
                        isPTZDragging = false
                        guard let host = camera.resolvedHostIP else { return }
                        ptzService.stop(host: host, username: camera.username, password: camera.password)
                    }
            )
    }

    private func ptzZoomButton(title: String, zoom: Double) -> some View {
        Text(title)
            .font(.subheadline.bold())
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(NKRLTheme.cardBackground)
            .cornerRadius(12)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !isPTZDragging, let host = camera.resolvedHostIP else { return }
                        isPTZDragging = true
                        ptzService.move(host: host, username: camera.username, password: camera.password, pan: 0, tilt: 0, zoom: zoom)
                    }
                    .onEnded { _ in
                        isPTZDragging = false
                        guard let host = camera.resolvedHostIP else { return }
                        ptzService.stop(host: host, username: camera.username, password: camera.password)
                    }
            )
    }

    // MARK: - AI & Protection Panel
    private var aiControlPanel: some View {
        VStack(spacing: 12) {
            VStack(spacing: 0) {
                Toggle(isOn: $aiEnabled) {
                    Label("Bật AI NKRL (Imou Sense™)", systemImage: "brain.head.profile")
                        .font(.subheadline.bold())
                }
                .onChange(of: aiEnabled) { enabled in
                    if !enabled { aiDetector.reset() }
                }
                .padding()

                Divider().padding(.leading)

                Toggle("Nhận diện con người", isOn: $aiDetector.detectHumans)
                    .padding()
                    .disabled(!aiEnabled)

                Divider().padding(.leading)

                Toggle("Nhận diện thú cưng", isOn: $aiDetector.detectPets)
                    .padding()
                    .disabled(!aiEnabled)

                Divider().padding(.leading)

                Toggle("Phát hiện chuyển động", isOn: $aiDetector.detectMotion)
                    .padding()
                    .disabled(!aiEnabled)
            }
            .background(NKRLTheme.cardBackground)
            .cornerRadius(14)
            .padding(.horizontal)
        }
        .padding(.vertical, 8)
    }

    // MARK: - Today Events Strip
    private var todayEventsPanel: some View {
        let camEvents = store.events.filter { $0.cameraID == camera.id }
        return VStack(alignment: .leading, spacing: 10) {
            if camEvents.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.shield")
                        .font(.largeTitle)
                        .foregroundColor(.green)
                    Text("Chưa có cảnh báo nào hôm nay")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
            } else {
                ForEach(camEvents) { evt in
                    Button {
                        previewEvent = evt
                    } label: {
                        HStack(spacing: 12) {
                            if let img = SnapshotStorage.loadImage(named: evt.imageFileName) {
                                Image(uiImage: img)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 72, height: 48)
                                    .cornerRadius(8)
                                    .clipped()
                            } else {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(NKRLTheme.navy)
                                    .frame(width: 72, height: 48)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text(evt.category.rawValue)
                                    .font(.caption.bold())
                                    .foregroundColor(color(for: evt.category))
                                Text(evt.message)
                                    .font(.subheadline)
                                    .foregroundColor(.primary)
                                    .lineLimit(1)
                                Text(evt.timestamp, style: .time)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding(10)
                        .background(NKRLTheme.cardBackground)
                        .cornerRadius(12)
                    }
                    .padding(.horizontal)
                }
            }
        }
        .padding(.vertical, 8)
    }

    // MARK: - Helpers
    private func color(for category: EventCategory) -> Color {
        switch category {
        case .person: return .red
        case .pet: return NKRLTheme.cyan
        case .motion: return NKRLTheme.orange
        }
    }

    private func startStream(for route: ConnectionRoute) {
        let subtype = isHD ? 0 : 1

        if route == .cellular {
            if camera.hasRemoteAddress {
                connectionBanner = nil
                routeBadgeText = "4G / Từ xa"
                if let url = camera.buildRTSPURL(preferRemote: true, subtype: subtype) {
                    playerController.play(url: url)
                }
            } else if store.cloudConfig.isConfigured, let sn = camera.serialNumber {
                connectionBanner = "Đang kết nối luồng Cloud 4G..."
                routeBadgeText = "4G Cloud"
                ImouCloudService.shared.fetchLiveHLSURL(
                    serialNumber: sn,
                    streamId: isHD ? 0 : 1,
                    config: store.cloudConfig
                ) { result in
                    DispatchQueue.main.async {
                        switch result {
                        case .success(let hlsURL):
                            self.connectionBanner = nil
                            self.playerController.play(url: hlsURL)
                        case .failure(let err):
                            self.connectionBanner = "Lỗi 4G Cloud: \(err.localizedDescription)"
                        }
                    }
                }
            } else {
                connectionBanner = "Đang dùng 4G: Camera chưa có địa chỉ từ xa (DDNS/VPN) hoặc Imou Cloud AppId."
                routeBadgeText = "4G"
            }
            return
        }

        connectionBanner = nil
        routeBadgeText = "Wi-Fi"
        if let url = camera.buildRTSPURL(preferRemote: false, subtype: subtype) {
            playerController.play(url: url)
        }
    }

    private func takeSnapshot() {
        guard let image = playerController.captureSnapshot() else { return }
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
        store.updateThumbnail(for: camera.id, image: image)
        snapshotBanner = "Đã lưu ảnh chụp vào Thư viện!"
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            snapshotBanner = nil
        }
    }

    private func saveLatestThumbnail() {
        if let image = playerController.captureSnapshot() {
            store.updateThumbnail(for: camera.id, image: image)
        }
    }

    private func triggerManualSiren() {
        sirenActive = true
        AudioServicesPlaySystemSound(1005)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            sirenActive = false
        }
    }
}

private struct LiveQuickToolButton: View {
    let icon: String
    let title: String
    let isActive: Bool
    var activeColor: Color = NKRLTheme.orange
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(isActive ? activeColor : .primary)
                Text(title)
                    .font(.system(size: 11))
                    .foregroundColor(isActive ? activeColor : .secondary)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

struct EventSnapshotPreviewSheet: View {
    let event: SecurityEvent
    @Environment(\.presentationMode) private var presentationMode

    var body: some View {
        NavigationView {
            VStack(spacing: 16) {
                if let img = SnapshotStorage.loadImage(named: event.imageFileName) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .cornerRadius(12)
                        .padding()
                } else {
                    Text("Không có ảnh đính kèm")
                        .foregroundColor(.secondary)
                        .padding()
                }

                VStack(spacing: 6) {
                    Text(event.cameraName)
                        .font(.headline)
                    Text(event.message)
                        .font(.subheadline)
                        .foregroundColor(.red)
                    Text(event.timestamp.formatted(date: .abbreviated, time: .standard))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
            }
            .navigationTitle("Chi tiết cảnh báo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
            }
        }
    }
}
