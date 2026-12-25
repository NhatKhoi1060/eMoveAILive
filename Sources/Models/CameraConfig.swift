import Foundation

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

    /// Builds a valid RTSP URL. When `preferRemote` is true (e.g. on 4G/5G) and `remoteHostOrURL`
    /// is configured (DDNS, public IP, or VPN IP), it uses that route automatically.
    func buildRTSPURL(preferRemote: Bool = false) -> URL? {
        let remoteTrimmed = remoteHostOrURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let targetHost = (preferRemote && !remoteTrimmed.isEmpty) ? remoteTrimmed : hostOrURL
        return Self.makeRTSPURL(
            hostOrURL: targetHost,
            port: port,
            streamPath: streamPath,
            username: username,
            password: password
        )
    }

    var hasRemoteAddress: Bool {
        !(remoteHostOrURL?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    private static func makeRTSPURL(
        hostOrURL: String,
        port: String,
        streamPath: String,
        username: String,
        password: String
    ) -> URL? {
        let trimmed = hostOrURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let pass = password

        if trimmed.lowercased().hasPrefix("rtsp://") {
            if !user.isEmpty, var components = URLComponents(string: trimmed) {
                if components.user == nil {
                    components.user = user
                    components.password = pass.isEmpty ? nil : pass
                }
                return components.url
            }
            return URL(string: trimmed)
        }

        // Allow "host:port" in remoteHostOrURL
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
        let cleanPath = streamPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanPath.isEmpty {
            components.path = cleanPath.hasPrefix("/") ? cleanPath : "/\(cleanPath)"
        }
        return components.url
    }
}

final class CameraStore: ObservableObject {
    @Published var cameras: [CameraConfig] = [] {
        didSet { save() }
    }

    private let storageKey = "emove_saved_cameras_v1"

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

    func delete(at offsets: IndexSet) {
        cameras.remove(atOffsets: offsets)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(cameras) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([CameraConfig].self, from: data) else {
            return
        }
        cameras = decoded
    }
}
