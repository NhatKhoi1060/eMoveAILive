import Foundation
import CryptoKit

/// Optional Imou Open Platform client (`open.imoulife.com`) for 4G Cloud HLS streaming
/// when the user configures an AppId & AppSecret in Settings -> Imou Cloud 4G.
final class ImouCloudService {
    static let shared = ImouCloudService()
    private var cachedToken: String?
    private var tokenExpiry: Date = .distantPast

    func fetchLiveHLSURL(
        serialNumber: String,
        streamId: Int,
        config: ImouCloudConfig,
        completion: @escaping (Result<URL, Error>) -> Void
    ) {
        guard config.isConfigured else {
            completion(.failure(NSError(domain: "NKRL.Cloud", code: -1, userInfo: [NSLocalizedDescriptionKey: "Chưa cấu hình AppId / AppSecret Imou Cloud."])))
            return
        }

        obtainAccessToken(config: config) { [weak self] result in
            switch result {
            case .failure(let err):
                completion(.failure(err))
            case .success(let token):
                self?.requestLiveStreamInfo(deviceId: serialNumber, streamId: streamId, token: token, config: config, completion: completion)
            }
        }
    }

    private func obtainAccessToken(config: ImouCloudConfig, completion: @escaping (Result<String, Error>) -> Void) {
        if let token = cachedToken, Date() < tokenExpiry {
            completion(.success(token))
            return
        }

        postOpenAPI(endpoint: "accessToken", params: [:], config: config) { [weak self] result in
            switch result {
            case .failure(let err):
                completion(.failure(err))
            case .success(let dataDict):
                if let token = dataDict["accessToken"] as? String {
                    let expireTime = (dataDict["expireTime"] as? TimeInterval) ?? 250000
                    self?.cachedToken = token
                    self?.tokenExpiry = Date().addingTimeInterval(max(60, expireTime - 120))
                    completion(.success(token))
                } else {
                    completion(.failure(NSError(domain: "NKRL.Cloud", code: -2, userInfo: [NSLocalizedDescriptionKey: "Không nhận được accessToken từ Imou Cloud."])))
                }
            }
        }
    }

    private func requestLiveStreamInfo(
        deviceId: String,
        streamId: Int,
        token: String,
        config: ImouCloudConfig,
        completion: @escaping (Result<URL, Error>) -> Void
    ) {
        let params: [String: Any] = [
            "token": token,
            "deviceId": deviceId,
            "channelId": "0"
        ]
        postOpenAPI(endpoint: "getLiveStreamInfo", params: params, config: config) { [weak self] result in
            switch result {
            case .success(let dataDict):
                if let url = self?.extractHLSURL(from: dataDict, preferredStreamId: streamId) {
                    completion(.success(url))
                } else {
                    self?.bindDeviceLive(deviceId: deviceId, streamId: streamId, token: token, config: config, completion: completion)
                }
            case .failure:
                self?.bindDeviceLive(deviceId: deviceId, streamId: streamId, token: token, config: config, completion: completion)
            }
        }
    }

    private func bindDeviceLive(
        deviceId: String,
        streamId: Int,
        token: String,
        config: ImouCloudConfig,
        completion: @escaping (Result<URL, Error>) -> Void
    ) {
        let params: [String: Any] = [
            "token": token,
            "deviceId": deviceId,
            "channelId": "0",
            "streamId": streamId
        ]
        postOpenAPI(endpoint: "bindDeviceLive", params: params, config: config) { [weak self] result in
            switch result {
            case .failure(let err):
                completion(.failure(err))
            case .success(let dataDict):
                if let url = self?.extractHLSURL(from: dataDict, preferredStreamId: streamId) {
                    completion(.success(url))
                } else {
                    completion(.failure(NSError(domain: "NKRL.Cloud", code: -3, userInfo: [NSLocalizedDescriptionKey: "Camera chưa bật luồng Live trên Imou Cloud."])))
                }
            }
        }
    }

    private func extractHLSURL(from dataDict: [String: Any], preferredStreamId: Int) -> URL? {
        guard let streams = dataDict["streams"] as? [[String: Any]], !streams.isEmpty else {
            return nil
        }
        let matching = streams.first(where: { ($0["streamId"] as? Int) == preferredStreamId }) ?? streams.first
        if let hls = matching?["hls"] as? String, let url = URL(string: hls) {
            return url
        }
        return nil
    }

    private func postOpenAPI(
        endpoint: String,
        params: [String: Any],
        config: ImouCloudConfig,
        completion: @escaping (Result<[String: Any], Error>) -> Void
    ) {
        let region = config.region.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let urlString = "https://openapi-\(region.isEmpty ? "sg" : region).easy4ip.com:443/openapi/\(endpoint)"
        guard let url = URL(string: urlString) else {
            completion(.failure(NSError(domain: "NKRL.Cloud", code: -4, userInfo: [NSLocalizedDescriptionKey: "URL Imou Cloud không hợp lệ."])))
            return
        }

        let time = Int(Date().timeIntervalSince1970)
        let nonce = UUID().uuidString.lowercased()
        let appId = config.appId.trimmingCharacters(in: .whitespacesAndNewlines)
        let appSecret = config.appSecret.trimmingCharacters(in: .whitespacesAndNewlines)

        let raw = "time:\(time),nonce:\(nonce),appSecret:\(appSecret)"
        let secretHash = SHA256.hash(data: Data(appSecret.utf8)).map { String(format: "%02x", $0) }.joined()
        let hmac = HMAC<SHA256>.authenticationCode(for: Data(raw.utf8), using: SymmetricKey(data: Data(secretHash.utf8)))
        let sign = Data(hmac).base64EncodedString()

        let body: [String: Any] = [
            "system": [
                "ver": "1.0",
                "appId": appId,
                "sign": sign,
                "time": time,
                "nonce": nonce
            ],
            "id": UUID().uuidString.lowercased(),
            "params": params
        ]

        var request = URLRequest(url: url, timeoutInterval: 10)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        URLSession.shared.dataTask(with: request) { data, _, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let result = json["result"] as? [String: Any] else {
                completion(.failure(NSError(domain: "NKRL.Cloud", code: -5, userInfo: [NSLocalizedDescriptionKey: "Phản hồi không hợp lệ từ Imou Cloud."])))
                return
            }
            let code = result["code"] as? String ?? ""
            if code == "0", let dataObj = result["data"] as? [String: Any] {
                completion(.success(dataObj))
            } else {
                let msg = result["msg"] as? String ?? "Lỗi Imou Cloud (\(code))"
                completion(.failure(NSError(domain: "NKRL.Cloud", code: -6, userInfo: [NSLocalizedDescriptionKey: msg])))
            }
        }.resume()
    }
}
