import SwiftUI

struct ProfileTabView: View {
    @EnvironmentObject private var store: CameraStore
    @State private var clearedBanner = false

    var body: some View {
        NavigationView {
            Form {
                Section {
                    HStack(spacing: 14) {
                        Image("NKRLThumbnail")
                            .resizable()
                            .scaledToFill()
                            .frame(width: 64, height: 64)
                            .clipShape(RoundedRectangle(cornerRadius: 16))

                        VStack(alignment: .leading, spacing: 4) {
                            Text("NKRL Smart Camera")
                                .font(.headline.bold())
                            Text("Phiên bản 2.0 • Phong cách Imou Life")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Text("\(store.cameras.count) Camera • \(store.events.count) Sự kiện AI")
                                .font(.caption2.bold())
                                .foregroundColor(NKRLTheme.orange)
                        }
                    }
                    .padding(.vertical, 6)
                }

                Section(header: Text("Độ nhạy AI trên iPhone (Miễn phí)")) {
                    Picker("Độ nhạy nhận diện", selection: $store.aiSensitivity) {
                        ForEach(AISensitivity.allCases, id: \.self) { level in
                            Text(level.rawValue).tag(level)
                        }
                    }
                    .pickerStyle(SegmentedPickerStyle())
                }

                Section(
                    header: Text("Imou Open Platform Cloud (Tùy chọn cho 4G)"),
                    footer: Text("Nếu muốn xem qua 4G trực tiếp qua máy chủ Imou mà không mở cổng router hay dùng VPN, bạn có thể nhập AppId và AppSecret từ open.imoulife.com tại đây.")
                ) {
                    TextField("Imou AppId", text: $store.cloudConfig.appId)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    SecureField("Imou AppSecret", text: $store.cloudConfig.appSecret)
                    Picker("Khu vực máy chủ", selection: $store.cloudConfig.region) {
                        Text("Châu Á - Singapore (sg)").tag("sg")
                        Text("Châu Âu (eu)").tag("eu")
                        Text("Bắc Mỹ (us)").tag("us")
                    }
                }

                Section(header: Text("Quản lý bộ nhớ")) {
                    Button {
                        SnapshotStorage.clearAll()
                        store.clearEvents()
                        clearedBanner = true
                    } label: {
                        Label("Xóa toàn bộ ảnh sự kiện & bộ nhớ đệm", systemImage: "trash")
                            .foregroundColor(.red)
                    }

                    if clearedBanner {
                        Text("Đã dọn dẹp bộ nhớ ảnh thành công!")
                            .font(.caption)
                            .foregroundColor(.green)
                    }
                }
            }
            .navigationTitle("Tôi")
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}
