import Foundation
import Network

enum ConnectionRoute: Equatable {
    case wifi
    case cellular
    case offline
    case other

    var descriptionText: String {
        switch self {
        case .wifi: return "Đang kết nối Wi-Fi nội bộ"
        case .cellular: return "Đang dùng mạng 4G/5G di động"
        case .offline: return "Không có kết nối mạng"
        case .other: return "Đang dùng kết nối mạng"
        }
    }
}

final class NetworkMonitor: ObservableObject {
    @Published var route: ConnectionRoute = .other

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.emoveai.live.network")

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let nextRoute: ConnectionRoute
            if path.status != .satisfied {
                nextRoute = .offline
            } else if path.usesInterfaceType(.wifi) || path.usesInterfaceType(.wiredEthernet) {
                nextRoute = .wifi
            } else if path.usesInterfaceType(.cellular) {
                nextRoute = .cellular
            } else {
                nextRoute = .other
            }
            DispatchQueue.main.async {
                self?.route = nextRoute
            }
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }
}
