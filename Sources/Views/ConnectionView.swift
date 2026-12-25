import SwiftUI

struct ConnectionView: View {
    @StateObject private var store = CameraStore()

    @State private var name = "Camera chính"
    @State private var hostOrURL = ""
    @State private var port = "554"
    @State private var streamPath = "/stream1"
    @State private var username = "admin"
    @State private var password = ""
    @State private var activeCamera: CameraConfig?
    @State private var errorMessage: String?

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Kết nối Camera mới")) {
                    TextField("Tên gợi nhớ (ví dụ: Cổng trước)", text: $name)
                    TextField("Địa chỉ IP hoặc link rtsp://...", text: $hostOrURL)
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)

                    if !hostOrURL.lowercased().hasPrefix("rtsp://") {
                        HStack {
                            TextField("Cổng (mặc định 554)", text: $port)
                                .keyboardType(.numberPad)
                            Divider()
                            TextField("Đường dẫn (vd: /stream1)", text: $streamPath)
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                        }
                    }

                    TextField("Tài khoản camera (vd: admin)", text: $username)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    SecureField("Mật khẩu camera", text: $password)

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
                                        Text(cam.hostOrURL)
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

                Section(footer: Text("AI nhận diện người và chuyển động chạy hoàn toàn trên iPhone, không cần API Key hay Internet.")) {
                    EmptyView()
                }
            }
            .navigationTitle("eMove AI Live")
            .fullScreenCover(item: $activeCamera) { camera in
                LivePlayerView(camera: camera)
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private func connectNow() {
        let config = CameraConfig(
            name: name.isEmpty ? "Camera" : name,
            hostOrURL: hostOrURL,
            port: port,
            streamPath: streamPath,
            username: username,
            password: password
        )
        guard config.buildRTSPURL() != nil else {
            errorMessage = "Vui lòng nhập địa chỉ IP hoặc đường dẫn RTSP hợp lệ."
            return
        }
        errorMessage = nil
        store.addOrUpdate(config)
        activeCamera = config
    }
}
