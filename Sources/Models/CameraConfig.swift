import Foundation
import UIKit

struct CameraConfig: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var modelName: String?
    var serialNumber: String?
    var hostOrURL: String
    var remoteHostOrURL: String?
    var port: String
    var streamPath: String
    var username: String
    var password: String
    var aiEnabled: Bool = true
    var sirenOnAlert: Bool = false
    var roomName: String = "Nhà của tôi"
    var lastSnapshotFile: String?

    func buildRTSPURL(preferRemote: Bool = false, subtype: Int = 0) -> URL? {
        let remoteTrimmed = remoteHostOrURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let targetHost = (preferRemote && !remoteTrimmed.isEmpty) ? remoteTrimmed : hostOrURL
        return Self.makeRTSPURL(
            hostOrURL: targetHost,
            port: port,
            streamPath: streamPath,
            username: username,
            password: password,
            subtype: subtype
        )
    }

    var hasRemoteAddress: Bool {
        !(remoteHostOrURL?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    var resolvedHostIP: String? {
        let trimmed = hostOrURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("rtsp://"), let url = URL(string: trimmed) {
            return url.host
        }
        if trimmed.contains(":"), !trimmed.contains("[") {
            return String(trimmed.split(separator: ":").first ?? "")
        }
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func makeRTSPURL(
        hostOrURL: String,
        port: String,
        streamPath: String,
        username: String,
        password: String,
        subtype: Int
    ) -> URL? {
        let trimmed = hostOrURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let pass = password

        if trimmed.lowercased().hasPrefix("rtsp://") {
            var modified = trimmed
            if modified.contains("subtype=0") && subtype == 1 {
                modified = modified.replacingOccurrences(of: "subtype=0", with: "subtype=1")
            } else if modified.contains("subtype=1") && subtype == 0 {
                modified = modified.replacingOccurrences(of: "subtype=1", with: "subtype=0")
            }
            if !user.isEmpty, var components = URLComponents(string: modified) {
                if components.user == nil {
                    components.user = user
                    components.password = pass.isEmpty ? nil : pass
                }
                return components.url
            }
            return URL(string: modified)
        }

        var resolvedHost = trimmed
        var resolvedPort = Int(port.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 554
        if trimmed.contains(":"), !trimmed.contains("[") {
            let parts = trimmed.split(separator: ":", maxSplits: 1)
            if parts.count == 2, let customPort = Int(parts[1]) {
                resolvedHost = String(parts[0])
                resolvedPort = customPort
            }
        }

        var components = URLComponents()
        components.scheme = "rtsp"
        components.host = resolvedHost
        components.port = resolvedPort > 0 ? resolvedPort : 554
        if !user.isEmpty {
            components.user = user
            components.password = pass.isEmpty ? nil : pass
        }

        var cleanPath = streamPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanPath.contains("subtype=0") && subtype == 1 {
            cleanPath = cleanPath.replacingOccurrences(of: "subtype=0", with: "subtype=1")
        } else if cleanPath.contains("subtype=1") && subtype == 0 {
            cleanPath = cleanPath.replacingOccurrences(of: "subtype=1", with: "subtype=0")
        }

        if !cleanPath.isEmpty {
            // Split path and query so URLComponents doesn't encode '?' into '%3F'
            let pathAndQuery = cleanPath.split(separator: "?", maxSplits: 1)
            let pathPart = String(pathAndQuery[0])
            components.path = pathPart.hasPrefix("/") ? pathPart : "/\(pathPart)"
            if pathAndQuery.count == 2 {
                components.percentEncodedQuery = String(pathAndQuery[1])
            }
        }
        return components.url
    }
}

enum EventCategory: String, Codable, CaseIterable {
    case person = "Người"
    case pet = "Thú cưng"
    case motion = "Chuyển động"
}

struct SecurityEvent: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var cameraID: UUID
    var cameraName: String
    var category: EventCategory
    var message: String
    var timestamp: Date
    var imageFileName: String?
    var isRead: Bool = false
}

enum SmartSecurityMode: String, Codable, CaseIterable {
    case home = "Ở nhà"
    case away = "Ra ngoài"
    case night = "Ban đêm"

    var subtitle: String {
        switch self {
        case .home: return "Tắt cảnh báo AI & còi khi bạn đang ở nhà"
        case .away: return "Bật AI nhận diện người & gửi thông báo mọi camera"
        case .night: return "Bảo vệ tối đa: AI nhận diện + còi báo động ban đêm"
        }
    }

    var iconName: String {
        switch self {
        case .home: return "house.fill"
        case .away: return "figure.walk.departure"
        case .night: return "moon.stars.fill"
        }
    }
}

struct ImouCloudConfig: Codable, Equatable {
    var appId: String = ""
    var appSecret: String = ""
    var region: String = "sg"

    var isConfigured: Bool {
        !appId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !appSecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

enum AISensitivity: String, Codable, CaseIterable {
    case low = "Thấp"
    case medium = "Trung bình"
    case high = "Nhạy"

    var humanThreshold: Float {
        switch self {
        case .low: return 0.65
        case .medium: return 0.45
        case .high: return 0.30
        }
    }

    var motionThreshold: Float {
        switch self {
        case .low: return 0.14
        case .medium: return 0.08
        case .high: return 0.04
        }
    }
}

enum SnapshotStorage {
    private static var folderURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("NKRLSnapshots", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func saveImage(_ image: UIImage, fileName: String) -> String? {
        guard let data = image.jpegData(compressionQuality: 0.78) else { return nil }
        let url = folderURL.appendingPathComponent(fileName)
        do {
            try data.write(to: url)
            return fileName
        } catch {
            return nil
        }
    }

    static func loadImage(named fileName: String?) -> UIImage? {
        guard let fileName = fileName else { return nil }
        let url = folderURL.appendingPathComponent(fileName)
        return UIImage(contentsOfFile: url.path)
    }

    static func deleteImage(named fileName: String?) {
        guard let fileName = fileName else { return }
        let url = folderURL.appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: url)
    }

    static func clearAll() {
        try? FileManager.default.removeItem(at: folderURL)
    }
}

final class CameraStore: ObservableObject {
    @Published var cameras: [CameraConfig] = [] { didSet { saveCameras() } }
    @Published var events: [SecurityEvent] = [] { didSet { saveEvents() } }
    @Published var smartMode: SmartSecurityMode = .away { didSet { saveSettings() } }
    @Published var aiSensitivity: AISensitivity = .medium { didSet { saveSettings() } }
    @Published var cloudConfig: ImouCloudConfig = ImouCloudConfig() { didSet { saveSettings() } }
    @Published var isGridLayout: Bool = false { didSet { saveSettings() } }

    private let camerasKey = "nkrl_cameras_v2"
    private let eventsKey = "nkrl_events_v2"
    private let smartModeKey = "nkrl_smart_mode_v2"
    private let sensitivityKey = "nkrl_ai_sensitivity_v2"
    private let cloudConfigKey = "nkrl_imou_cloud_v2"
    private let gridLayoutKey = "nkrl_grid_layout_v2"

    var unreadEventCount: Int {
        events.filter { !$0.isRead }.count
    }

    init() {
        load()
    }

    func addOrUpdate(_ camera: CameraConfig) {
        if let index = cameras.firstIndex(where: { $0.id == camera.id }) {
            cameras[index] = camera
        } else {
            cameras.insert(camera, at: 0)
        }
    }

    func removeCamera(_ camera: CameraConfig) {
        SnapshotStorage.deleteImage(named: camera.lastSnapshotFile)
        cameras.removeAll { $0.id == camera.id }
    }

    func updateThumbnail(for cameraID: UUID, image: UIImage) {
        guard let index = cameras.firstIndex(where: { $0.id == cameraID }) else { return }
        let fileName = "thumb_\(cameraID.uuidString).jpg"
        if let saved = SnapshotStorage.saveImage(image, fileName: fileName) {
            cameras[index].lastSnapshotFile = saved
        }
    }

    func toggleAI(for cameraID: UUID) {
        guard let index = cameras.firstIndex(where: { $0.id == cameraID }) else { return }
        cameras[index].aiEnabled.toggle()
    }

    func applySmartMode(_ mode: SmartSecurityMode) {
        smartMode = mode
        for index in cameras.indices {
            switch mode {
            case .home:
                cameras[index].aiEnabled = false
                cameras[index].sirenOnAlert = false
            case .away:
                cameras[index].aiEnabled = true
                cameras[index].sirenOnAlert = false
            case .night:
                cameras[index].aiEnabled = true
                cameras[index].sirenOnAlert = true
            }
        }
    }

    func recordEvent(camera: CameraConfig, category: EventCategory, message: String, snapshot: UIImage?) {
        let fileName: String?
        if let snapshot = snapshot {
            fileName = SnapshotStorage.saveImage(snapshot, fileName: "evt_\(UUID().uuidString).jpg")
        } else {
            fileName = nil
        }

        let event = SecurityEvent(
            cameraID: camera.id,
            cameraName: camera.name,
            category: category,
            message: message,
            timestamp: Date(),
            imageFileName: fileName,
            isRead: false
        )
        events.insert(event, at: 0)
        if events.count > 100 {
            let removed = events.removeLast()
            SnapshotStorage.deleteImage(named: removed.imageFileName)
        }
    }

    func markAllEventsRead() {
        for idx in events.indices {
            events[idx].isRead = true
        }
    }

    func clearEvents() {
        for evt in events {
            SnapshotStorage.deleteImage(named: evt.imageFileName)
        }
        events.removeAll()
    }

    private func saveCameras() {
        if let data = try? JSONEncoder().encode(cameras) {
            UserDefaults.standard.set(data, forKey: camerasKey)
        }
    }

    private func saveEvents() {
        if let data = try? JSONEncoder().encode(events) {
            UserDefaults.standard.set(data, forKey: eventsKey)
        }
    }

    private func saveSettings() {
        UserDefaults.standard.set(smartMode.rawValue, forKey: smartModeKey)
        UserDefaults.standard.set(aiSensitivity.rawValue, forKey: sensitivityKey)
        UserDefaults.standard.set(isGridLayout, forKey: gridLayoutKey)
        if let data = try? JSONEncoder().encode(cloudConfig) {
            UserDefaults.standard.set(data, forKey: cloudConfigKey)
        }
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: camerasKey),
           let decoded = try? JSONDecoder().decode([CameraConfig].self, from: data) {
            cameras = decoded
        } else if let legacyData = UserDefaults.standard.data(forKey: "emove_saved_cameras_v1"),
                  let legacy = try? JSONDecoder().decode([CameraConfig].self, from: legacyData) {
            cameras = legacy
        }

        if let data = UserDefaults.standard.data(forKey: eventsKey),
           let decoded = try? JSONDecoder().decode([SecurityEvent].self, from: data) {
            events = decoded
        }

        if let rawMode = UserDefaults.standard.string(forKey: smartModeKey),
           let mode = SmartSecurityMode(rawValue: rawMode) {
            smartMode = mode
        }

        if let rawSens = UserDefaults.standard.string(forKey: sensitivityKey),
           let sens = AISensitivity(rawValue: rawSens) {
            aiSensitivity = sens
        }

        if let data = UserDefaults.standard.data(forKey: cloudConfigKey),
           let decoded = try? JSONDecoder().decode(ImouCloudConfig.self, from: data) {
            cloudConfig = decoded
        }

        isGridLayout = UserDefaults.standard.bool(forKey: gridLayoutKey)
    }
}
