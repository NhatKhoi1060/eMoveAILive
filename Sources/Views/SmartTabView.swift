import SwiftUI

struct SmartTabView: View {
    @EnvironmentObject private var store: CameraStore

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Kịch bản thông minh một chạm")
                            .font(.headline)
                        Text("Bật hoặc tắt nhanh AI nhận diện & còi báo động cho toàn bộ camera chỉ với 1 lần chạm, giống hệ sinh thái Imou Link.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)

                    ForEach(SmartSecurityMode.allCases, id: \.self) { mode in
                        let isSelected = store.smartMode == mode
                        Button {
                            withAnimation {
                                store.applySmartMode(mode)
                            }
                        } label: {
                            HStack(spacing: 14) {
                                Circle()
                                    .fill(isSelected ? Color.white.opacity(0.22) : NKRLTheme.orangeSoft)
                                    .frame(width: 50, height: 50)
                                    .overlay(
                                        Image(systemName: mode.iconName)
                                            .font(.title3)
                                            .foregroundColor(isSelected ? .white : NKRLTheme.orange)
                                    )

                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Chế độ \(mode.rawValue)")
                                        .font(.headline)
                                    Text(mode.subtitle)
                                        .font(.caption)
                                        .opacity(0.85)
                                        .multilineTextAlignment(.leading)
                                }

                                Spacer()

                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.title3)
                                }
                            }
                            .padding(16)
                            .background(isSelected ? NKRLTheme.orange : NKRLTheme.cardBackground)
                            .foregroundColor(isSelected ? .white : .primary)
                            .cornerRadius(16)
                            .shadow(color: Color.black.opacity(0.05), radius: 6, y: 2)
                        }
                        .padding(.horizontal)
                    }

                    // Per-camera quick automation toggles
                    if !store.cameras.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Trạng thái bảo vệ từng camera")
                                .font(.headline)
                                .padding(.horizontal)

                            ForEach(store.cameras) { cam in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(cam.name)
                                            .font(.subheadline.bold())
                                        Text(cam.modelName ?? "Camera AI")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    Button {
                                        store.toggleAI(for: cam.id)
                                    } label: {
                                        Text(cam.aiEnabled ? "Đang bảo vệ" : "Tạm tắt AI")
                                            .font(.caption.bold())
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(cam.aiEnabled ? Color.green.opacity(0.15) : Color.secondary.opacity(0.15))
                                            .foregroundColor(cam.aiEnabled ? .green : .secondary)
                                            .cornerRadius(12)
                                    }
                                }
                                .padding(14)
                                .background(NKRLTheme.cardBackground)
                                .cornerRadius(14)
                                .padding(.horizontal)
                            }
                        }
                        .padding(.top, 8)
                    }
                }
                .padding(.vertical)
            }
            .background(NKRLTheme.background.ignoresSafeArea())
            .navigationTitle("Thông minh")
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}
