import Foundation
import Network
import Darwin

struct DiscoveredCamera: Identifiable, Hashable {
    let id: String
    let ipAddress: String
    let rtspPort: Int
    let detectedModel: String?
    let detectedSerial: String?

    init(ipAddress: String, rtspPort: Int = 554, detectedModel: String? = nil, detectedSerial: String? = nil) {
        self.id = ipAddress
        self.ipAddress = ipAddress
        self.rtspPort = rtspPort
        self.detectedModel = detectedModel
        self.detectedSerial = detectedSerial
    }
}

final class LANDiscoveryService: ObservableObject {
    @Published var isScanning = false
    @Published var discoveredCameras: [DiscoveredCamera] = []
    @Published var statusMessage: String?

    /// Scans the active Wi-Fi `/24` subnet for devices listening on RTSP port 554,
    /// then probes ONVIF DeviceInformation when available to detect model/serial.
    func discoverCameras(matchingSerial: String? = nil, completion: @escaping ([DiscoveredCamera]) -> Void) {
        guard !isScanning else { return }

        guard let localIP = Self.getWiFiIPv4Address() else {
            DispatchQueue.main.async {
                self.statusMessage = "Không tìm thấy kết nối Wi-Fi nội bộ để quét tự động."
                completion([])
            }
            return
        }

        let octets = localIP.split(separator: ".")
        guard octets.count == 4 else {
            DispatchQueue.main.async {
                self.statusMessage = "Không xác định được dải mạng Wi-Fi (\(localIP))."
                completion([])
            }
            return
        }

        let subnetPrefix = "\(octets[0]).\(octets[1]).\(octets[2])"
        DispatchQueue.main.async {
            self.isScanning = true
            self.discoveredCameras = []
            self.statusMessage = "Đang tìm camera trong mạng Wi-Fi (\(subnetPrefix).x)..."
        }

        DispatchQueue.global(qos: .userInitiated).async {
            let group = DispatchGroup()
            let lock = NSLock()
            var openIPs: [String] = []
            let semaphore = DispatchSemaphore(value: 32)

            for host in 1...254 {
                let candidateIP = "\(subnetPrefix).\(host)"
                if candidateIP == localIP { continue }

                semaphore.wait()
                group.enter()
                self.probeTCPPort554(ip: candidateIP, timeout: 0.75) { isOpen in
                    if isOpen {
                        lock.lock()
                        openIPs.append(candidateIP)
                        lock.unlock()
                    }
                    semaphore.signal()
                    group.leave()
                }
            }

            group.wait()

            // Enrich found RTSP hosts with optional ONVIF GetDeviceInformation check
            let infoGroup = DispatchGroup()
            var results: [DiscoveredCamera] = []
            for ip in openIPs.sorted() {
                infoGroup.enter()
                self.fetchONVIFInfo(ip: ip) { model, serial in
                    lock.lock()
                    results.append(DiscoveredCamera(
                        ipAddress: ip,
                        rtspPort: 554,
                        detectedModel: model,
                        detectedSerial: serial
                    ))
                    lock.unlock()
                    infoGroup.leave()
                }
            }
            infoGroup.wait()

            // Prioritize exact serial match if found
            let sorted = results.sorted { lhs, rhs in
                if let targetSN = matchingSerial?.uppercased() {
                    let lMatch = lhs.detectedSerial?.uppercased() == targetSN
                    let rMatch = rhs.detectedSerial?.uppercased() == targetSN
                    if lMatch != rMatch { return lMatch }
                }
                return lhs.ipAddress < rhs.ipAddress
            }

            DispatchQueue.main.async {
                self.isScanning = false
                self.discoveredCameras = sorted
                if sorted.isEmpty {
                    self.statusMessage = "Không tìm thấy camera mở cổng RTSP (554) trong mạng Wi-Fi."
                } else {
                    self.statusMessage = "Tìm thấy \(sorted.count) camera trong mạng Wi-Fi."
                }
                completion(sorted)
            }
        }
    }

    private func probeTCPPort554(ip: String, timeout: TimeInterval, completion: @escaping (Bool) -> Void) {
        let connection = NWConnection(
            host: NWEndpoint.Host(ip),
            port: 554,
            using: .tcp
        )
        let queue = DispatchQueue(label: "com.emoveai.live.probe.\(ip)")
        var finished = false
        let finishOnce: (Bool) -> Void = { result in
            if !finished {
                finished = true
                connection.cancel()
                completion(result)
            }
        }

        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                finishOnce(true)
            case .failed, .cancelled:
                finishOnce(false)
            default:
                break
            }
        }

        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + timeout) {
            finishOnce(false)
        }
    }

    private func fetchONVIFInfo(ip: String, completion: @escaping (String?, String?) -> Void) {
        guard let url = URL(string: "http://\(ip)/onvif/device_service") else {
            completion(nil, nil)
            return
        }
        var request = URLRequest(url: url, timeoutInterval: 1.2)
        request.httpMethod = "POST"
        request.setValue("application/soap+xml; charset=utf-8", forHTTPHeaderField: "Content-Type")
        let soapBody = """
        <?xml version="1.0" encoding="utf-8"?>
        <s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope">
          <s:Body>
            <GetDeviceInformation xmlns="http://www.onvif.org/ver10/device/wsdl"/>
          </s:Body>
        </s:Envelope>
        """
        request.httpBody = soapBody.data(using: .utf8)

        URLSession.shared.dataTask(with: request) { data, _, _ in
            guard let data = data, let xml = String(data: data, encoding: .utf8) else {
                completion(nil, nil)
                return
            }
            let model = Self.extractXMLTag("Model", from: xml)
            let serial = Self.extractXMLTag("SerialNumber", from: xml)
            completion(model, serial)
        }.resume()
    }

    private static func extractXMLTag(_ tag: String, from xml: String) -> String? {
        let pattern = "<(?:[a-zA-Z0-9_-]+:)?\(tag)>([^<]+)</(?:[a-zA-Z0-9_-]+:)?\(tag)>"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: xml, range: NSRange(xml.startIndex..., in: xml)),
              let range = Range(match.range(at: 1), in: xml) else {
            return nil
        }
        return String(xml[range]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func getWiFiIPv4Address() -> String? {
        var address: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = ptr {
            let interface = current.pointee
            guard let ifaAddr = interface.ifa_addr else {
                ptr = interface.ifa_next
                continue
            }
            let addrFamily = ifaAddr.pointee.sa_family
            if addrFamily == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                if name == "en0" {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(
                        ifaAddr,
                        socklen_t(ifaAddr.pointee.sa_len),
                        &hostname,
                        socklen_t(hostname.count),
                        nil,
                        0,
                        NI_NUMERICHOST
                    ) == 0 {
                        address = String(cString: hostname)
                        break
                    }
                }
            }
            ptr = interface.ifa_next
        }
        return address
    }
}
