import SwiftUI

struct MessagesTabView: View {
    @EnvironmentObject private var store: CameraStore
    @State private var selectedFilter: EventCategory? = nil
    @State private var selectedEvent: SecurityEvent?

    private var filteredEvents: [SecurityEvent] {
        guard let filter = selectedFilter else { return store.events }
        return store.events.filter { $0.category == filter }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Filter chips
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        filterChip(title: "Tất cả", category: nil)
                        ForEach(EventCategory.allCases, id: \.self) { cat in
                            filterChip(title: cat.rawValue, category: cat)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                }
                .background(NKRLTheme.cardBackground)

                if filteredEvents.isEmpty {
                    Spacer()
                    VStack(spacing: 12) {
                        Image(systemName: "bell.slash")
                            .font(.system(size: 46))
                            .foregroundColor(.secondary)
                        Text("Chưa có thông báo cảnh báo")
                            .font(.headline)
                        Text("Khi AI phát hiện người, thú cưng hoặc chuyển động trên camera, ảnh và thời gian sẽ xuất hiện tại đây.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                    Spacer()
                } else {
                    List {
                        ForEach(filteredEvents) { evt in
                            Button {
                                selectedEvent = evt
                            } label: {
                                HStack(spacing: 12) {
                                    if let img = SnapshotStorage.loadImage(named: evt.imageFileName) {
                                        Image(uiImage: img)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 84, height: 56)
                                            .cornerRadius(8)
                                            .clipped()
                                    } else {
                                        RoundedRectangle(cornerRadius: 8)
                                            .fill(NKRLTheme.navy)
                                            .frame(width: 84, height: 56)
                                            .overlay(
                                                Image(systemName: "exclamationmark.shield.fill")
                                                    .foregroundColor(NKRLTheme.orange)
                                            )
                                    }

                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(evt.category.rawValue)
                                                .font(.caption2.bold())
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(badgeColor(for: evt.category).opacity(0.15))
                                                .foregroundColor(badgeColor(for: evt.category))
                                                .cornerRadius(4)
                                            Spacer()
                                            Text(evt.timestamp, style: .time)
                                                .font(.caption2)
                                                .foregroundColor(.secondary)
                                        }

                                        Text(evt.message)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundColor(.primary)
                                            .lineLimit(1)

                                        Text(evt.cameraName)
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                    .listStyle(InsetGroupedListStyle())
                }
            }
            .background(NKRLTheme.background.ignoresSafeArea())
            .navigationTitle("Tin nhắn cảnh báo")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    if !store.events.isEmpty {
                        Button("Xóa hết") {
                            store.clearEvents()
                        }
                        .foregroundColor(.red)
                    }
                }
            }
            .onAppear {
                store.markAllEventsRead()
            }
            .sheet(item: $selectedEvent) { evt in
                EventSnapshotPreviewSheet(event: evt)
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private func filterChip(title: String, category: EventCategory?) -> some View {
        let isSelected = selectedFilter == category
        return Button {
            selectedFilter = category
        } label: {
            Text(title)
                .font(.caption.bold())
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(isSelected ? NKRLTheme.orange : NKRLTheme.background)
                .foregroundColor(isSelected ? .white : .primary)
                .cornerRadius(18)
        }
    }

    private func badgeColor(for category: EventCategory) -> Color {
        switch category {
        case .person: return .red
        case .pet: return .blue
        case .motion: return NKRLTheme.orange
        }
    }
}
