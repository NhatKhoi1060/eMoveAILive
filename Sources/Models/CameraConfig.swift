import Foundation

struct CameraConfig: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var hostOrURL: String
    var port: String
    var streamPath: String
    var username: String
    var password: String

    /// Builds a valid RTSP URL from either a full `rtsp://` string or IP/host + credentials.
    func buildRTSPURL() -> URL? {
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

        var components = URLComponents()
        components.scheme = "rtsp"
        components.host = trimmed
        if let portInt = Int(port.trimmingCharacters(in: .whitespacesAndNewlines)), portInt > 0 {
            components.port = portInt
        } else {
            components.port = 554
        }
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
