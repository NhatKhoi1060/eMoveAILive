import Foundation
import CryptoKit

/// Controls pan, tilt, and zoom on ONVIF-compliant cameras (including Imou Ranger / Cruiser / Rex).
final class ONVIFPTZService: ObservableObject {
    @Published var statusText: String?

    private var cachedPTZURL: URL?
    private var cachedProfileToken: String?
    private var cachedHost: String?

    func move(host: String, username: String, password: String, pan: Double, tilt: Double, zoom: Double) {
        ensureSetup(host: host, username: username, password: password) { [weak self] ptzURL, profileToken in
            guard let self = self, let ptzURL = ptzURL, let profileToken = profileToken else {
                DispatchQueue.main.async {
                    self?.statusText = "Camera không hỗ trợ PTZ hoặc sai mật khẩu"
                }
                return
            }

            let security = self.makeSecurityHeader(username: username, password: password)
            let body = """
            <?xml version="1.0" encoding="utf-8"?>
            <s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope"
                        xmlns:wsdl="http://www.onvif.org/ver20/ptz/wsdl"
                        xmlns:sch="http://www.onvif.org/ver10/schema">
              <s:Header>\(security)</s:Header>
              <s:Body>
                <wsdl:ContinuousMove>
                  <wsdl:ProfileToken>\(profileToken)</wsdl:ProfileToken>
                  <wsdl:Velocity>
                    <sch:PanTilt x="\(pan)" y="\(tilt)" space="http://www.onvif.org/ver10/tptz/PanTiltSpaces/VelocityGenericSpace"/>
                    <sch:Zoom x="\(zoom)" space="http://www.onvif.org/ver10/tptz/ZoomSpaces/VelocityGenericSpace"/>
                  </wsdl:Velocity>
                  <wsdl:Timeout>PT2S</wsdl:Timeout>
                </wsdl:ContinuousMove>
              </s:Body>
            </s:Envelope>
            """
            self.sendSOAP(
                to: ptzURL,
                action: "http://www.onvif.org/ver20/ptz/wsdl/ContinuousMove",
                body: body
            ) { ok in
                DispatchQueue.main.async {
                    self.statusText = ok ? "Đang xoay camera..." : "Không gửi được lệnh PTZ"
                }
            }
        }
    }

    func stop(host: String, username: String, password: String) {
        ensureSetup(host: host, username: username, password: password) { [weak self] ptzURL, profileToken in
            guard let self = self, let ptzURL = ptzURL, let profileToken = profileToken else { return }
            let security = self.makeSecurityHeader(username: username, password: password)
            let body = """
            <?xml version="1.0" encoding="utf-8"?>
            <s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope"
                        xmlns:wsdl="http://www.onvif.org/ver20/ptz/wsdl">
              <s:Header>\(security)</s:Header>
              <s:Body>
                <wsdl:Stop>
                  <wsdl:ProfileToken>\(profileToken)</wsdl:ProfileToken>
                  <wsdl:PanTilt>true</wsdl:PanTilt>
                  <wsdl:Zoom>true</wsdl:Zoom>
                </wsdl:Stop>
              </s:Body>
            </s:Envelope>
            """
            self.sendSOAP(to: ptzURL, action: "http://www.onvif.org/ver20/ptz/wsdl/Stop", body: body) { _ in
                DispatchQueue.main.async {
                    self.statusText = nil
                }
            }
        }
    }

    private func ensureSetup(
        host: String,
        username: String,
        password: String,
        completion: @escaping (URL?, String?) -> Void
    ) {
        if cachedHost == host, let ptz = cachedPTZURL, let token = cachedProfileToken {
            completion(ptz, token)
            return
        }

        let mediaURL = URL(string: "http://\(host)/onvif/media_service")
        let fallbackPTZ = URL(string: "http://\(host)/onvif/ptz_service")
        guard let deviceURL = URL(string: "http://\(host)/onvif/device_service"),
              let mediaEndpoint = mediaURL else {
            completion(nil, nil)
            return
        }

        let security = makeSecurityHeader(username: username, password: password)
        let profilesBody = """
        <?xml version="1.0" encoding="utf-8"?>
        <s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope"
                    xmlns:trt="http://www.onvif.org/ver10/media/wsdl">
          <s:Header>\(security)</s:Header>
          <s:Body>
            <trt:GetProfiles/>
          </s:Body>
        </s:Envelope>
        """

        sendSOAPData(to: mediaEndpoint, action: "http://www.onvif.org/ver10/media/wsdl/GetProfiles", body: profilesBody) { [weak self] xml in
            let token = xml.flatMap { Self.extractProfileToken(from: $0) } ?? "MediaProfile000"
            let servicesBody = """
            <?xml version="1.0" encoding="utf-8"?>
            <s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope"
                        xmlns:tds="http://www.onvif.org/ver10/device/wsdl">
              <s:Header>\(self?.makeSecurityHeader(username: username, password: password) ?? "")</s:Header>
              <s:Body>
                <tds:GetServices><tds:IncludeCapability>false</tds:IncludeCapability></tds:GetServices>
              </s:Body>
            </s:Envelope>
            """
            self?.sendSOAPData(to: deviceURL, action: "http://www.onvif.org/ver10/device/wsdl/GetServices", body: servicesBody) { servicesXML in
                let ptzURL = servicesXML.flatMap { Self.extractPTZXAddr(from: $0) } ?? fallbackPTZ
                self?.cachedHost = host
                self?.cachedPTZURL = ptzURL
                self?.cachedProfileToken = token
                completion(ptzURL, token)
            }
        }
    }

    private func makeSecurityHeader(username: String, password: String) -> String {
        var nonceBytes = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, nonceBytes.count, &nonceBytes)
        let nonceData = Data(nonceBytes)
        let nonceBase64 = nonceData.base64EncodedString()

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let created = formatter.string(from: Date())

        var digestInput = Data()
        digestInput.append(nonceData)
        digestInput.append(Data(created.utf8))
        digestInput.append(Data(password.utf8))
        let sha1 = Insecure.SHA1.hash(data: digestInput)
        let digestBase64 = Data(sha1).base64EncodedString()

        return """
        <Security s:mustUnderstand="1" xmlns="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-secext-1.0.xsd">
          <UsernameToken>
            <Username>\(username)</Username>
            <Password Type="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-username-token-profile-1.0#PasswordDigest">\(digestBase64)</Password>
            <Nonce EncodingType="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-soap-message-security-1.0#Base64Binary">\(nonceBase64)</Nonce>
            <Created xmlns="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-utility-1.0.xsd">\(created)</Created>
          </UsernameToken>
        </Security>
        """
    }

    private func sendSOAP(to url: URL, action: String, body: String, completion: @escaping (Bool) -> Void) {
        sendSOAPData(to: url, action: action, body: body) { xml in
            completion(xml != nil)
        }
    }

    private func sendSOAPData(to url: URL, action: String, body: String, completion: @escaping (String?) -> Void) {
        var request = URLRequest(url: url, timeoutInterval: 2.5)
        request.httpMethod = "POST"
        request.setValue("application/soap+xml; charset=utf-8; action=\"\(action)\"", forHTTPHeaderField: "Content-Type")
        request.httpBody = body.data(using: .utf8)
        URLSession.shared.dataTask(with: request) { data, response, _ in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status >= 200 && status < 300, let data = data, let text = String(data: data, encoding: .utf8) else {
                completion(nil)
                return
            }
            completion(text)
        }.resume()
    }

    private static func extractProfileToken(from xml: String) -> String? {
        let pattern = "Profiles[^>]*token=\"([^\"]+)\""
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: xml, range: NSRange(xml.startIndex..., in: xml)),
              let range = Range(match.range(at: 1), in: xml) else {
            return nil
        }
        return String(xml[range])
    }

    private static func extractPTZXAddr(from xml: String) -> URL? {
        let pattern = "ptz/wsdl</[^>]*Namespace>\\s*<[^>]*XAddr>([^<]+)</"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: xml, range: NSRange(xml.startIndex..., in: xml)),
              let range = Range(match.range(at: 1), in: xml) else {
            return nil
        }
        return URL(string: String(xml[range]).trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
