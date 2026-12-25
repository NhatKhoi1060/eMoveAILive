import SwiftUI

struct ConnectionView: View {
    @StateObject private var store = CameraStore()
    @StateObject private var discovery = LANDiscoveryService()
    @StateObject private var networkMonitor = NetworkMonitor()

    @State private var name = "Camera chính"
    @State private var recognizedModel: String?
    @State private var recognizedSerial: String?
    @State private var hostOrURL = ""
    @State private var remoteHostOrURL = ""
    @State private var port = "554"
    @State private var streamPath = "/stream1"
    @State private var username = "admin"
    @State private var password = ""
    @State private var activeCamera: CameraConfig?
    @State private var errorMessage: String?

    @State private var showQRScanner = false
    @State private var imouBanner: String?

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Quét mã QR dưới đáy Camera Imou")) {
                    Button {
                        showQRScanner = true
                    } label: {
                        HStack {
                            Image(systemName: "qrcode.viewfinder")
                                .font(.title2)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Quét mã QR tự động kết nối")
                                    .fontWeight(.semibold)
                                Text("Tự nhận diện Model Imou, Safety Code & tìm IP trên Wi-Fi")
                                    .font(.caption)
                                    .opacity(0.9)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                        }
                    }
                    .foregroundColor(.white)
                    .listRowBackground(Color.orange)

                    if let model = recognizedModel {
                        HStack {
                            Label("Model:", systemImage: "cpu")
                                .foregroundColor(.secondary)
                            Spacer()
                            Text(model)
                                .fontWeight(.semibold)
                        }
                    }

                    if let sn = recognizedSerial {
                        HStack {
                            Label("Serial (SN):", systemImage: "barcode")
                                .foregroundColor(.secondary)
                            Spacer()
                            Text(sn)
                                .font(.system(.footnote, design: .monospaced))
                        }
                    }

                    if let imouBanner = imouBanner {
                        Text(imouBanner)
                            .font(.footnote)
                            .foregroundColor(.green)
                    }

                    if discovery.isScanning {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(discovery.statusMessage ?? "Đang quét tìm camera trong mạng Wi-Fi...")
                                .font(.footnote)
                                .foregroundColor(.secondary)
                        }
                    } else if !discovery.discoveredCameras.isEmpty {
                        ForEach(discovery.discoveredCameras) { cam in
                            Button {
                                applyDiscoveredIP(cam)
                                connectNow()
                            } label: {
                                HStack {
                                    Image(systemName: "dot.radiowaves.left.and.right")
                                        .foregroundColor(.blue)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(cam.ipAddress)
                                            .font(.headline)
                                            .foregroundColor(.primary)
                                        if let m = cam.detectedModel {
                                            Text("Model ONVIF: \(m)")
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Text("Kết nối")
                                        .font(.caption.bold())
                                        .foregroundColor(.blue)
                                }
                            }
                        }
                    }
                }

                Section(header: Text("Thông số kết nối (Wi-Fi & 4G)")) {
                    HStack {
                        Image(systemName: networkMonitor.route == .wifi ? "wifi" : "antenna.radiowaves.left.and.right")
                            .foregroundColor(networkMonitor.route == .wifi ? .green : .orange)
                        Text(networkMonitor.route.descriptionText)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }

                    TextField("Tên gợi nhớ (ví dụ: Cổng trước)", text: $name)

                    HStack {
                        TextField("IP Wi-Fi nội bộ hoặc link rtsp://...", text: $hostOrURL)
                            .keyboardType(.URL)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)

                        Button {
                            runAutoDiscovery(autoConnectIfSingle: false)
                        } label: {
                            Image(systemName: "magnifyingglass.circle.fill")
                                .font(.title3)
                                .foregroundColor(.blue)
                        }
                        .buttonStyle(BorderlessButtonStyle())
                    }

                    TextField("Địa chỉ xem qua 4G (DDNS / VPN / IP ngoài - tùy chọn)", text: $remoteHostOrURL)
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)

                    if !hostOrURL.lowercased().hasPrefix("rtsp://") {
                        HStack {
                            TextField("Cổng (554)", text: $port)
                                .keyboardType(.numberPad)
                            Divider()
                            TextField("Đường dẫn luồng", text: $streamPath)
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                        }
                    }

                    TextField("Tài khoản camera (vd: admin)", text: $username)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    SecureField("Mật khẩu / Safety Code", text: $password)

                    if let errorMessage = errorMessage {
                        Text(errorMessage)
                            .foregroundColor(.red)
                            .font(.footnote)
                    }

                    Button(action: connectNow) {
                        HStack {
                            Spacer()
                            Image(systemName: "video.fill")
                            Text("Xem trực tiếp ngay")
                                .fontWeight(.semibold)
                            Spacer()
                        }
                    }
                    .foregroundColor(.white)
                    .listRowBackground(Color.blue)
                }

                if !store.cameras.isEmpty {
                    Section(header: Text("Camera đã lưu")) {
                        ForEach(store.cameras) { cam in
                            Button {
                                activeCamera = cam
                            } label: {
                                HStack {
                                    Image(systemName: "web.camera.fill")
                                        .foregroundColor(.blue)
                                    VStack(alignment: .leading) {
                                        Text(cam.name.isEmpty ? cam.hostOrURL : cam.name)
                                            .font(.headline)
                                            .foregroundColor(.primary)
                                        Text(cam.modelName ?? cam.hostOrURL)
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "play.circle.fill")
                                        .foregroundColor(.green)
                                        .font(.title2)
                                }
                            }
                        }
                        .onDelete(perform: store.delete)
                    }
                }

                Section(footer: Text("Lưu ý về 4G: Để xem camera Imou qua 4G mà không qua máy chủ đám mây Imou (yêu cầu tài khoản Imou Open Platform), bạn cần bật VPN về mạng nhà (như Tailscale/WireGuard) hoặc mở cổng DDNS và điền vào ô 'Địa chỉ xem qua 4G'.")) {
                    EmptyView()
                }
            }
            .navigationTitle("eMove AI Live")
            .sheet(isPresented: $showQRScanner) {
                QRScannerView { rawCode in
                    handleScannedQR(rawCode)
                }
            }
            .fullScreenCover(item: $activeCamera) { camera in
                LivePlayerView(camera: camera)
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private func handleScannedQR(_ raw: String) {
        let result = ImouQRParser.parse(raw)
        if let rtsp = result.rtspURL {
            hostOrURL = rtsp
            imouBanner = "Đã quét link RTSP trực tiếp — đang kết nối..."
            connectNow()
            return
        }

        if result.isImouRecognized {
            recognizedModel = result.friendlyModelName ?? result.rawModelCode ?? "Camera Imou"
            recognizedSerial = result.serialNumber

            let displayTitle = result.friendlyModelName ?? "Imou"
            if let sn = result.serialNumber {
                name = "\(displayTitle) (\(sn.suffix(5)))"
            } else {
                name = displayTitle
            }

            port = "554"
            streamPath = "/cam/realmonitor?channel=1&subtype=0"
            username = "admin"
            if let sc = result.safetyCode {
                password = sc
            }
            errorMessage = nil

            if networkMonitor.route == .wifi {
                imouBanner = "Đã nhận diện \(displayTitle). Đang tự tìm IP camera trên Wi-Fi..."
                runAutoDiscovery(autoConnectIfSingle: true)
            } else {
                imouBanner = "Đã nhận diện \(displayTitle). Hãy kết nối Wi-Fi cùng camera hoặc nhập địa chỉ 4G (DDNS/VPN) để xem."
            }
        } else {
            hostOrURL = raw
            imouBanner = "Đã điền nội dung mã QR vào ô địa chỉ."
        }
    }

    private func runAutoDiscovery(autoConnectIfSingle: Bool) {
        discovery.discoverCameras(matchingSerial: recognizedSerial) { found in
            guard !found.isEmpty else {
                if autoConnectIfSingle {
                    errorMessage = "Chưa tự tìm thấy IP camera trên Wi-Fi. Kiểm tra xem camera và iPhone có cùng Wi-Fi không hoặc nhập IP thủ công."
                }
                return
            }

            // Auto-connect if exact SN matches, or if only 1 camera was found on Wi-Fi
            if let exactMatch = found.first(where: {
                guard let sn = recognizedSerial?.uppercased(), let det = $0.detectedSerial?.uppercased() else { return false }
                return sn == det
            }) {
                applyDiscoveredIP(exactMatch)
                if autoConnectIfSingle {
                    connectNow()
                }
            } else if found.count == 1, let single = found.first {
                applyDiscoveredIP(single)
                if autoConnectIfSingle {
                    connectNow()
                }
            } else {
                imouBanner = "Tìm thấy \(found.count) camera trên Wi-Fi. Bấm chọn camera bên dưới để xem ngay."
            }
        }
    }

    private func applyDiscoveredIP(_ cam: DiscoveredCamera) {
        hostOrURL = cam.ipAddress
        if let onvifModel = cam.detectedModel, recognizedModel == nil {
            recognizedModel = ImouModelCatalog.friendlyName(for: onvifModel)
        }
        errorMessage = nil
    }

    private func connectNow() {
        let config = CameraConfig(
            name: name.isEmpty ? "Camera" : name,
            modelName: recognizedModel,
            serialNumber: recognizedSerial,
            hostOrURL: hostOrURL,
            remoteHostOrURL: remoteHostOrURL.isEmpty ? nil : remoteHostOrURL,
            port: port,
            streamPath: streamPath,
            username: username,
            password: password
        )
        let preferRemote = (networkMonitor.route == .cellular) && config.hasRemoteAddress
        guard config.buildRTSPURL(preferRemote: preferRemote) != nil else {
            errorMessage = "Chưa có địa chỉ IP hoặc đường dẫn RTSP hợp lệ."
            return
        }
        errorMessage = nil
        store.addOrUpdate(config)
        activeCamera = config
    }
}
