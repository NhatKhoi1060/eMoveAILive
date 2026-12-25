import SwiftUI

struct MainTabView: View {
    @EnvironmentObject private var store: CameraStore
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeTabView()
                .tabItem {
                    Label("Trang chủ", systemImage: "house.fill")
                }
                .tag(0)

            SmartTabView()
                .tabItem {
                    Label("Thông minh", systemImage: "sparkles")
                }
                .tag(1)

            MessagesTabView()
                .tabItem {
                    Label("Tin nhắn", systemImage: "bell.badge.fill")
                }
                .badge(store.unreadEventCount)
                .tag(2)

            ProfileTabView()
                .tabItem {
                    Label("Tôi", systemImage: "person.crop.circle.fill")
                }
                .tag(3)
        }
        .accentColor(NKRLTheme.orange)
    }
}
