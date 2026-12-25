import Foundation

struct ImouQRResult {
    let serialNumber: String?
    let safetyCode: String?
    let model: String?
    let rtspURL: String?
    let rawValue: String

    var isImouRecognized: Bool {
        serialNumber != nil || safetyCode != nil || rtspURL != nil
    }
}

enum ImouQRParser {
    /// Parses QR payloads from Imou/Dahua camera stickers (JSON, key-value, URL, or plain SN)
    /// as well as direct `rtsp://` QR codes.
    static func parse(_ raw: String) -> ImouQRResult {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        // 1. Direct RTSP URL
        if trimmed.lowercased().hasPrefix("rtsp://") {
            return ImouQRResult(
                serialNumber: nil,
                safetyCode: nil,
                model: nil,
                rtspURL: trimmed,
                rawValue: trimmed
            )
        }

        // 2. JSON format, e.g. {"SN":"8F0A...","SC":"L24...","DT":"IPC-..."}
        if trimmed.hasPrefix("{"), let data = trimmed.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let sn = firstString(in: json, keys: ["SN", "sn", "serialNumber", "deviceId", "DID"])
            let sc = firstString(in: json, keys: ["SC", "sc", "V", "v", "safetyCode", "verifyCode", "PWD", "pwd"])
            let dt = firstString(in: json, keys: ["DT", "dt", "model", "Model", "type"])
            return ImouQRResult(serialNumber: sn, safetyCode: sc, model: dt, rtspURL: nil, rawValue: trimmed)
        }

        // 3. URL with query parameters (e.g. https://www.imoulife.com/...?sn=...&sc=...)
        if let url = URL(string: trimmed),
           let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let items = components.queryItems, !items.isEmpty {
            var map: [String: String] = [:]
            for item in items {
                if let val = item.value, !val.isEmpty {
                    map[item.name.uppercased()] = val
                }
            }
            let sn = map["SN"] ?? map["SERIAL"] ?? map["DEVICEID"]
            let sc = map["SC"] ?? map["V"] ?? map["SAFETYCODE"] ?? map["VERIFYCODE"]
            let dt = map["DT"] ?? map["MODEL"]
            if sn != nil || sc != nil {
                return ImouQRResult(serialNumber: sn, safetyCode: sc, model: dt, rtspURL: nil, rawValue: trimmed)
            }
        }

        // 4. Key-value text separated by comma, semicolon, newline, or ampersand
        //    e.g. "SN:8F0A123PAJ12345,SC:L24ABCDE" or "SN=8F0A...;SC=L24..."
        let separators = CharacterSet(charactersIn: ",;\n\r&|")
        let parts = trimmed.components(separatedBy: separators)
        var kv: [String: String] = [:]
        for part in parts {
            let pair = part.split(maxSplits: 1, omittingEmptySubsequences: true) { $0 == ":" || $0 == "=" }
            if pair.count == 2 {
                let key = pair[0].trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                let val = pair[1].trimmingCharacters(in: .whitespacesAndNewlines)
                if !key.isEmpty && !val.isEmpty {
                    kv[key] = val
                }
            }
        }
        if let sn = kv["SN"] ?? kv["SERIAL"] ?? kv["DID"] {
            let sc = kv["SC"] ?? kv["V"] ?? kv["SAFETYCODE"] ?? kv["PWD"]
            let dt = kv["DT"] ?? kv["MODEL"]
            return ImouQRResult(serialNumber: sn, safetyCode: sc, model: dt, rtspURL: nil, rawValue: trimmed)
        }

        // 5. Plain Imou serial number (typically 12-20 alphanumeric chars)
        let isAlphanumericSN = trimmed.count >= 12 && trimmed.count <= 24 &&
            trimmed.range(of: "^[A-Za-z0-9]+$", options: .regularExpression) != nil
        if isAlphanumericSN {
            return ImouQRResult(serialNumber: trimmed, safetyCode: nil, model: nil, rtspURL: nil, rawValue: trimmed)
        }

        return ImouQRResult(serialNumber: nil, safetyCode: nil, model: nil, rtspURL: nil, rawValue: trimmed)
    }

    private static func firstString(in dict: [String: Any], keys: [String]) -> String? {
        for key in keys {
            if let val = dict[key] as? String, !val.isEmpty {
                return val
            }
        }
        return nil
    }
}
