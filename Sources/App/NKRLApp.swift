import SwiftUI
import UserNotifications

@main
struct NKRLApp: App {
    @StateObject private var store = CameraStore()

    init() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(store)
        }
    }
}
