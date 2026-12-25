import SwiftUI

struct HomeTabView: View {
    @EnvironmentObject private var store: CameraStore
    @StateObject private var networkMonitor = NetworkMonitor()

    @State private var showAddCamera = false
    @State private var showMultiView = false
    @State private var activeCamera: CameraConfig?
    @State private var editingCamera: CameraConfig?

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    // Status & Multi-view quick bar (like Imou Life)
                    HStack(spacing: 10) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(networkMonitor.route == .offline ? Color.red : Color.green)
                                .frame(width: 8, height: 8)
                            Text(networkMonitor.route.descriptionText)
                                .font(.caption.weight(.medium))
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(NKRLTheme.cardBackground)
                        .cornerRadius(20)

                        Spacer()

                        if store.cameras.count >= 2 {
                            Button {
                                showMultiView = true
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "rectangle.grid.2x2.fill")
                                    Text("Xem 4 cam")
                                }
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(NKRLTheme.orangeSoft)
                                .foregroundColor(NKRLTheme.orange)
                                .cornerRadius(20)
                            }
                        }
                    }
                    .padding(.horizontal)

                    // Smart Mode Quick Pill Bar
                    HStack(spacing: 8) {
                        ForEach(SmartSecurityMode.allCases, id: \.self) { mode in
                            let selected = store.smartMode == mode
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    store.applySmartMode(mode)
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: mode.iconName)
                                        .font(.caption)
                                    Text(mode.rawValue)
                                        .font(.caption.bold())
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(selected ? NKRLTheme.orange : NKRLTheme.cardBackground)
                                .foregroundColor(selected ? .white : .primary)
                                .cornerRadius(12)
                            }
                        }
                    }
                    .padding(.horizontal)

                    if store.cameras.isEmpty {
                        emptyStateView
                    } else if store.isGridLayout {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            ForEach(store.cameras) { cam in
                                CameraGridCard(
                                    camera: cam,
                                    isCellular: networkMonitor.route == .cellular,
                                    onPlay: { activeCamera = cam },
                                    onToggleAI: { store.toggleAI(for: cam.id) },
                                    onEdit: { editingCamera = cam }
                                )
                            }
                        }
                        .padding(.horizontal)
                    } else {
                        LazyVStack(spacing: 14) {
                            ForEach(store.cameras) { cam in
                                CameraFullCard(
                                    camera: cam,
                                    isCellular: networkMonitor.route == .cellular,
                                    onPlay: { activeCamera = cam },
                                    onToggleAI: { store.toggleAI(for: cam.id) },
                                    onEdit: { editingCamera = cam },
                                    onDelete: { store.removeCamera(cam) }
                                )
                            }
                        }
                        .padding(.horizontal)
                    }
                }
                .padding(.vertical, 12)
            }
            .background(NKRLTheme.background.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    HStack(spacing: 8) {
                        Image("NKRLThumbnail")
                            .resizable()
                            .scaledToFill()
                            .frame(width: 30, height: 30)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        VStack(alignment: .leading, spacing: 0) {
                            Text("NKRL")
                                .font(.headline.bold())
                            Text("Nhà của tôi • \(store.cameras.count) thiết bị")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }

                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button {
                        withAnimation {
                            store.isGridLayout.toggle()
                        }
                    } label: {
                        Image(systemName: store.isGridLayout ? "rectangle.grid.1x2.fill" : "square.grid.2x2.fill")
                            .foregroundColor(.primary)
                    }

                    Button {
                        showAddCamera = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundColor(NKRLTheme.orange)
                    }
                }
            }
            .sheet(isPresented: $showAddCamera) {
                AddCameraSheet(existingCamera: nil) { newCam in
                    store.addOrUpdate(newCam)
                    activeCamera = newCam
                }
            }
            .sheet(item: $editingCamera) { cam in
                AddCameraSheet(existingCamera: cam) { updated in
                    store.addOrUpdate(updated)
                }
            }
            .fullScreenCover(item: $activeCamera) { cam in
                LivePlayerView(camera: cam)
            }
            .fullScreenCover(isPresented: $showMultiView) {
                MultiViewScreen(cameras: Array(store.cameras.prefix(4))) { chosen in
                    showMultiView = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        activeCamera = chosen
                    }
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var emptyStateView: some View {
        VStack(spacing: 18) {
            Image("NKRLThumbnail")
                .resizable()
                .scaledToFill()
                .frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .shadow(color: NKRLTheme.orange.opacity(0.25), radius: 14, y: 6)

            VStack(spacing: 6) {
                Text("Chào mừng đến với NKRL")
                    .font(.title3.bold())
                Text("Quét mã QR dưới đáy camera Imou để tự động nhận diện model và xem trực tiếp ngay.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
            }

            Button {
                showAddCamera = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "qrcode.viewfinder")
                    Text("Thêm Camera / Quét QR Imou")
                        .fontWeight(.semibold)
                }
                .foregroundColor(.white)
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
                .background(NKRLTheme.orange)
                .cornerRadius(14)
                .shadow(color: NKRLTheme.orange.opacity(0.3), radius: 8, y: 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
        .padding(.horizontal)
        .background(NKRLTheme.cardBackground)
        .cornerRadius(20)
        .padding(.horizontal)
    }
}

private struct CameraFullCard: View {
    let camera: CameraConfig
    let isCellular: Bool
    let onPlay: () -> Void
    let onToggleAI: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 16:9 Preview Area
            ZStack {
                if let snapshot = SnapshotStorage.loadImage(named: camera.lastSnapshotFile) {
                    Image(uiImage: snapshot)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 190)
                        .clipped()
                } else {
                    LinearGradient(
                        colors: [NKRLTheme.navy, Color(red: 0.11, green: 0.16, blue: 0.28)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .frame(height: 190)
                    .overlay(
                        VStack(spacing: 8) {
                            Image(systemName: "video.circle.fill")
                                .font(.system(size: 42))
                                .foregroundColor(.white.opacity(0.35))
                            Text(camera.modelName ?? "Camera AI")
                                .font(.caption)
                                .foregroundColor(.white.opacity(0.6))
                        }
                    )
                }

                // Subtle dark gradient overlay
                LinearGradient(
                    colors: [Color.black.opacity(0.4), Color.clear, Color.black.opacity(0.5)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 190)

                // Top status badges
                VStack {
                    HStack {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(Color.green)
                                .frame(width: 7, height: 7)
                            Text(isCellular ? (camera.hasRemoteAddress ? "4G Sẵn sàng" : "4G (Cần DDNS/Cloud)") : "Wi-Fi Sẵn sàng")
                                .font(.caption2.bold())
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.55))
                        .cornerRadius(12)

                        Spacer()

                        if camera.aiEnabled {
                            Label("AI Bảo vệ", systemImage: "shield.checkered")
                                .font(.caption2.bold())
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(NKRLTheme.orange)
                                .foregroundColor(.white)
                                .cornerRadius(12)
                        }
                    }
                    .padding(10)

                    Spacer()
                }
                .frame(height: 190)

                // Centered Imou-style Play Button
                Button(action: onPlay) {
                    Circle()
                        .fill(Color.black.opacity(0.5))
                        .frame(width: 54, height: 54)
                        .overlay(
                            Circle().stroke(Color.white.opacity(0.75), lineWidth: 1.5)
                        )
                        .overlay(
                            Image(systemName: "play.fill")
                                .font(.title3)
                                .foregroundColor(.white)
                                .offset(x: 2)
                        )
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onPlay)

            // Bottom Card Info & Quick Toolbar
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(camera.name)
                        .font(.headline)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text(camera.modelName ?? "RTSP Camera")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        if let sn = camera.serialNumber {
                            Text("• \(sn)")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }

                Spacer()

                HStack(spacing: 12) {
                    Button(action: onToggleAI) {
                        Image(systemName: camera.aiEnabled ? "eye.fill" : "eye.slash")
                            .foregroundColor(camera.aiEnabled ? NKRLTheme.orange : .secondary)
                            .padding(8)
                            .background(camera.aiEnabled ? NKRLTheme.orangeSoft : Color.secondary.opacity(0.1))
                            .clipShape(Circle())
                    }

                    Menu {
                        Button(action: onPlay) {
                            Label("Xem trực tiếp", systemImage: "play.fill")
                        }
                        Button(action: onEdit) {
                            Label("Cài đặt kết nối / 4G", systemImage: "gearshape")
                        }
                        Button(role: .destructive, action: onDelete) {
                            Label("Xóa camera", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .foregroundColor(.primary)
                            .padding(10)
                            .background(Color.secondary.opacity(0.1))
                            .clipShape(Circle())
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .background(NKRLTheme.cardBackground)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.06), radius: 8, y: 3)
    }
}

private struct CameraGridCard: View {
    let camera: CameraConfig
    let isCellular: Bool
    let onPlay: () -> Void
    let onToggleAI: () -> Void
    let onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                if let snapshot = SnapshotStorage.loadImage(named: camera.lastSnapshotFile) {
                    Image(uiImage: snapshot)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 108)
                        .clipped()
                } else {
                    NKRLTheme.navy
                        .frame(height: 108)
                        .overlay(
                            Image(systemName: "video.fill")
                                .foregroundColor(.white.opacity(0.4))
                                .font(.title2)
                        )
                }

                Button(action: onPlay) {
                    Image(systemName: "play.circle.fill")
                        .font(.largeTitle)
                        .foregroundColor(.white.opacity(0.9))
                }
            }
            .cornerRadius(12)
            .onTapGesture(perform: onPlay)

            VStack(alignment: .leading, spacing: 2) {
                Text(camera.name)
                    .font(.subheadline.bold())
                    .lineLimit(1)
                Text(camera.modelName ?? camera.hostOrURL)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            HStack {
                Button(action: onToggleAI) {
                    Text(camera.aiEnabled ? "AI Bật" : "AI Tắt")
                        .font(.caption2.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(camera.aiEnabled ? NKRLTheme.orangeSoft : Color.secondary.opacity(0.12))
                        .foregroundColor(camera.aiEnabled ? NKRLTheme.orange : .secondary)
                        .cornerRadius(8)
                }
                Spacer()
                Button(action: onEdit) {
                    Image(systemName: "gearshape.fill")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(10)
        .background(NKRLTheme.cardBackground)
        .cornerRadius(14)
    }
}
