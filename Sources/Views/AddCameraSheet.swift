import SwiftUI

struct AddCameraSheet: View {
    let existingCamera: CameraConfig?
    let onSave: (CameraConfig) -> Void

    @Environment(\.presentationMode) private var presentationMode
    @StateObject private var discovery = LANDiscoveryService()
    @StateObject private var networkMonitor = NetworkMonitor()

    @State private var name = "Camera Imou"
    @State private var recognizedModel: String?
    @State private var recognizedSerial: String?
    @State private var hostOrURL = ""
    @State private var remoteHostOrURL = ""
    @State private var port = "554"
    @State private var streamPath = "/cam/realmonitor?channel=1&subtype=0"
    @State private var username = "admin"
    @State private var password = ""
    @State private var aiEnabled = true
    @State private var sirenOnAlert = false

    @State private var showQRScanner = false
    @State private var bannerMessage: String?
    @State private var errorMessage: String?

    var body: some View {
        NavigationView {
            Form {
                if existingCamera == nil {
                    Section(header: Text("Quét mã QR trên thiết bị Imou")) {
                        Button {
                            showQRScanner = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "qrcode.viewfinder")
                                    .font(.title2)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Quét mã QR dưới đáy camera")
                                        .fontWeight(.semibold)
                                    Text("Tự nhận diện Model, Safety Code & tìm IP trên Wi-Fi")
                                        .font(.caption)
                                        .opacity(0.9)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                            }
                        }
                        .foregroundColor(.white)
                        .listRowBackground(NKRLTheme.orange)
                    }
                }

                if recognizedModel != nil || recognizedSerial != nil || bannerMessage != nil {
                    Section(header: Text("Thông tin thiết bị nhận diện")) {
                        if let model = recognizedModel {
                            HStack {
                                Text("Model")
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text(model)
                                    .fontWeight(.semibold)
                            }
                        }
                        if let sn = recognizedSerial {
                            HStack {
                                Text("Serial (SN)")
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text(sn)
                                    .font(.system(.footnote, design: .monospaced))
                            }
                        }
                        if let msg = bannerMessage {
                            Text(msg)
                                .font(.footnote)
                                .foregroundColor(.green)
                        }
                    }
                }

                if discovery.isScanning || !discovery.discoveredCameras.isEmpty {
                    Section(header: Text("Camera tìm thấy trên Wi-Fi")) {
                        if discovery.isScanning {
                            HStack(spacing: 10) {
                                ProgressView()
                                Text(discovery.statusMessage ?? "Đang quét mạng Wi-Fi...")
                                    .font(.footnote)
                                    .foregroundColor(.secondary)
                            }
                        }
                        ForEach(discovery.discoveredCameras) { cam in
                            Button {
                                hostOrURL = cam.ipAddress
                                if recognizedModel == nil, let m = cam.detectedModel {
                                    recognizedModel = ImouModelCatalog.friendlyName(for: m)
                                }
                                saveAndFinish()
                            } label: {
                                HStack {
                                    Image(systemName: "dot.radiowaves.left.and.right")
                                        .foregroundColor(NKRLTheme.orange)
                                    VStack(alignment: .leading) {
                                        Text(cam.ipAddress)
                                            .font(.headline)
                                            .foregroundColor(.primary)
                                        if let m = cam.detectedModel {
                                            Text("Model: \(m)")
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Text("Chọn")
                                        .font(.caption.bold())
                                        .foregroundColor(NKRLTheme.orange)
                                }
                            }
                        }
                    }
                }

                Section(header: Text("Cấu hình kết nối (Wi-Fi & 4G)")) {
                    TextField("Tên camera (vd: Phòng khách)", text: $name)

                    HStack {
                        TextField("IP Wi-Fi hoặc link rtsp://...", text: $hostOrURL)
                            .keyboardType(.URL)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                        Button {
                            runDiscovery(autoConnect: false)
                        } label: {
                            Image(systemName: "magnifyingglass.circle.fill")
                                .font(.title3)
                                .foregroundColor(NKRLTheme.orange)
                        }
                        .buttonStyle(BorderlessButtonStyle())
                    }

                    TextField("Địa chỉ xem qua 4G (DDNS / VPN - tùy chọn)", text: $remoteHostOrURL)
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)

                    if !hostOrURL.lowercased().hasPrefix("rtsp://") {
                        HStack {
                            TextField("Cổng (554)", text: $port)
                                .keyboardType(.numberPad)
                            Divider()
                            TextField("Đường dẫn RTSP", text: $streamPath)
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                        }
                    }

                    TextField("Tài khoản (mặc định: admin)", text: $username)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    SecureField("Mật khẩu / Safety Code", text: $password)
                }

                Section(header: Text("Bảo vệ AI")) {
                    Toggle("Bật AI nhận diện người & chuyển động", isOn: $aiEnabled)
                    Toggle("Phát còi cảnh báo khi phát hiện", isOn: $sirenOnAlert)
                }

                if let err = errorMessage {
                    Section {
                        Text(err)
                            .foregroundColor(.red)
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle(existingCamera == nil ? "Thêm thiết bị" : "Cài đặt camera")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu & Xem") {
                        saveAndFinish()
                    }
                    .font(.headline)
                    .foregroundColor(NKRLTheme.orange)
                }
            }
            .sheet(isPresented: $showQRScanner) {
                QRScannerView { rawCode in
                    handleScannedQR(rawCode)
                }
            }
            .onAppear {
                if let cam = existingCamera {
                    name = cam.name
                    recognizedModel = cam.modelName
                    recognizedSerial = cam.serialNumber
                    hostOrURL = cam.hostOrURL
                    remoteHostOrURL = cam.remoteHostOrURL ?? ""
                    port = cam.port
                    streamPath = cam.streamPath
                    username = cam.username
                    password = cam.password
                    aiEnabled = cam.aiEnabled
                    sirenOnAlert = cam.sirenOnAlert
                }
            }
        }
    }

    private func handleScannedQR(_ raw: String) {
        let result = ImouQRParser.parse(raw)
        if let rtsp = result.rtspURL {
            hostOrURL = rtsp
            bannerMessage = "Đã quét link RTSP trực tiếp!"
            saveAndFinish()
            return
        }

        if result.isImouRecognized {
            recognizedModel = result.friendlyModelName ?? result.rawModelCode ?? "Camera Imou"
            recognizedSerial = result.serialNumber
            let title = result.friendlyModelName ?? "Imou"
            name = result.serialNumber.map { "\(title) (\($0.suffix(5)))" } ?? title
            port = "554"
            streamPath = "/cam/realmonitor?channel=1&subtype=0"
            username = "admin"
            if let sc = result.safetyCode {
                password = sc
            }
            errorMessage = nil

            if networkMonitor.route == .wifi {
                bannerMessage = "Đã nhận diện \(title). Đang tự dò IP trên Wi-Fi..."
                runDiscovery(autoConnect: true)
            } else {
                bannerMessage = "Đã nhận diện \(title). Hãy kết nối Wi-Fi cùng camera hoặc điền địa chỉ 4G (DDNS/VPN)."
            }
        } else {
            hostOrURL = raw
            bannerMessage = "Đã điền mã QR vào ô địa chỉ."
        }
    }

    private func runDiscovery(autoConnect: Bool) {
        discovery.discoverCameras(matchingSerial: recognizedSerial) { found in
            guard !found.isEmpty else {
                if autoConnect {
                    errorMessage = "Không tự tìm thấy camera trên Wi-Fi. Hãy kiểm tra lại kết nối Wi-Fi hoặc nhập IP thủ công."
                }
                return
            }

            if let match = found.first(where: {
                guard let sn = recognizedSerial?.uppercased(), let det = $0.detectedSerial?.uppercased() else { return false }
                return sn == det
            }) {
                hostOrURL = match.ipAddress
                if autoConnect { saveAndFinish() }
            } else if found.count == 1, let single = found.first {
                hostOrURL = single.ipAddress
                if autoConnect { saveAndFinish() }
            } else {
                bannerMessage = "Tìm thấy \(found.count) camera trên Wi-Fi. Hãy chạm chọn IP ở danh sách trên."
            }
        }
    }

    private func saveAndFinish() {
        let config = CameraConfig(
            id: existingCamera?.id ?? UUID(),
            name: name.isEmpty ? "Camera NKRL" : name,
            modelName: recognizedModel,
            serialNumber: recognizedSerial,
            hostOrURL: hostOrURL,
            remoteHostOrURL: remoteHostOrURL.isEmpty ? nil : remoteHostOrURL,
            port: port,
            streamPath: streamPath,
            username: username,
            password: password,
            aiEnabled: aiEnabled,
            sirenOnAlert: sirenOnAlert,
            roomName: existingCamera?.roomName ?? "Nhà của tôi",
            lastSnapshotFile: existingCamera?.lastSnapshotFile
        )
        guard config.buildRTSPURL(preferRemote: false) != nil || config.hasRemoteAddress || (config.serialNumber != nil) else {
            errorMessage = "Vui lòng nhập IP Wi-Fi hoặc link RTSP hợp lệ."
            return
        }
        onSave(config)
        presentationMode.wrappedValue.dismiss()
    }
}
