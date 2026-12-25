import Foundation

struct ImouQRResult {
    let serialNumber: String?
    let safetyCode: String?
    let rawModelCode: String?
    let friendlyModelName: String?
    let rtspURL: String?
    let rawValue: String

    var isImouRecognized: Bool {
        serialNumber != nil || safetyCode != nil || rawModelCode != nil || rtspURL != nil
    }
}

enum ImouModelCatalog {
    private static let modelMap: [String: String] = [
        "IPC-A22EP": "Imou Ranger 2 (2MP)",
        "IPC-A42P": "Imou Ranger 2 (4MP)",
        "IPC-A42EP": "Imou Ranger 2 (4MP)",
        "IPC-A26HP": "Imou Ranger Pro",
        "IPC-A26Z": "Imou Ranger Pro Z",
        "IPC-TA22CP": "Imou Ranger 2C (2MP)",
        "IPC-TA32CP": "Imou Ranger 2C (3MP)",
        "IPC-TA42CP": "Imou Ranger 2C (4MP)",
        "IPC-TA42LP": "Imou Rex (4MP)",
        "IPC-TA22LP": "Imou Rex (2MP)",
        "IPC-GS2DP": "Imou Rex 3D",
        "IPC-S2XP": "Imou Ranger Dual",
        "IPC-C22EP": "Imou Cue 2 (2MP)",
        "IPC-C22FP": "Imou Cue 2E (2MP)",
        "IPC-C22SP": "Imou Cue 2C",
        "IPC-F22FP": "Imou Bullet 2 (2MP)",
        "IPC-F42FP": "Imou Bullet 2 (4MP)",
        "IPC-F22P": "Imou Bullet 2C (2MP)",
        "IPC-F42P": "Imou Bullet 2C (4MP)",
        "IPC-F22FEP": "Imou Bullet 2E",
        "IPC-F32FEP": "Imou Bullet 3C (3MP)",
        "IPC-S22FP": "Imou Cruiser (2MP)",
        "IPC-S42FP": "Imou Cruiser (4MP)",
        "IPC-S21FP": "Imou Cruiser SE (2MP)",
        "IPC-S41FP": "Imou Cruiser SE (4MP)",
        "IPC-S7XP": "Imou Cruiser Dual",
        "IPC-S3EP": "Imou Cruiser 2 (3MP)",
        "IPC-S5EP": "Imou Cruiser 2 (5MP)",
        "IPC-K22P": "Imou Knight",
        "IPC-G26EP": "Imou Bullet Pro",
        "IPC-B26EP": "Imou Cell Pro",
        "IPC-B46LP": "Imou Cell 2",
        "IPC-K9EP": "Imou Cell PT",
        "DB6I": "Imou Doorbell 2S",
        "DB2": "Imou Doorbell 2",
        "DK1": "Imou Doorbell Kit"
    ]

    static func friendlyName(for rawCode: String?) -> String? {
        guard let rawCode = rawCode?.trimmingCharacters(in: .whitespacesAndNewlines), !rawCode.isEmpty else {
            return nil
        }
        let upper = rawCode.uppercased()
        if let exact = modelMap[upper] {
            return exact
        }
        for (prefix, name) in modelMap where upper.hasPrefix(prefix) {
            return name
        }
        if upper.hasPrefix("IPC-") || upper.contains("IMOU") {
            return "Imou \(rawCode)"
        }
        return rawCode
    }
}

enum ImouQRParser {
    /// Parses QR payloads from Imou/Dahua bottom stickers:
    /// - `{SN:7H056D3FPAZ8961,DT:IPC-C22EP-imou,SC:L2565F3A}` (unquoted)
    /// - `{"SN":"...","DT":"...","SC":"..."}` (JSON)
    /// - `https://www.imoulife.com/...?sn=...&sc=...` (URL)
    /// - `SN:...,SC:...` or plain serial number
    /// - Direct `rtsp://...`
    static func parse(_ raw: String) -> ImouQRResult {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        // 1. Direct RTSP URL
        if trimmed.lowercased().hasPrefix("rtsp://") {
            return ImouQRResult(
                serialNumber: nil,
                safetyCode: nil,
                rawModelCode: nil,
                friendlyModelName: nil,
                rtspURL: trimmed,
                rawValue: trimmed
            )
        }

        // 2. Standard JSON format
        if trimmed.hasPrefix("{"), let data = trimmed.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let sn = firstString(in: json, keys: ["SN", "sn", "serialNumber", "deviceId", "DID"])
            let sc = firstString(in: json, keys: ["SC", "sc", "V", "v", "safetyCode", "verifyCode", "PWD", "pwd"])
            let dt = firstString(in: json, keys: ["DT", "dt", "model", "Model", "type"])
            if sn != nil || sc != nil || dt != nil {
                return ImouQRResult(
                    serialNumber: sn,
                    safetyCode: sc,
                    rawModelCode: dt,
                    friendlyModelName: ImouModelCatalog.friendlyName(for: dt),
                    rtspURL: nil,
                    rawValue: trimmed
                )
            }
        }

        // 3. URL with query parameters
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
            if sn != nil || sc != nil || dt != nil {
                return ImouQRResult(
                    serialNumber: sn,
                    safetyCode: sc,
                    rawModelCode: dt,
                    friendlyModelName: ImouModelCatalog.friendlyName(for: dt),
                    rtspURL: nil,
                    rawValue: trimmed
                )
            }
        }

        // 4. Unquoted curly-brace or key-value text:
        //    e.g. "{SN:7H056D3FPAZ8961,DT:IPC-C22EP-imou,SC:L2565F3A}"
        let cleaned = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "{}[]()\"' "))
        let separators = CharacterSet(charactersIn: ",;\n\r&|")
        let parts = cleaned.components(separatedBy: separators)
        var kv: [String: String] = [:]
        for part in parts {
            let pair = part.split(maxSplits: 1, omittingEmptySubsequences: true) { $0 == ":" || $0 == "=" }
            if pair.count == 2 {
                let key = pair[0].trimmingCharacters(in: CharacterSet(charactersIn: "\"' ")).uppercased()
                let val = pair[1].trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
                if !key.isEmpty && !val.isEmpty {
                    kv[key] = val
                }
            }
        }
        let sn = kv["SN"] ?? kv["SERIAL"] ?? kv["DID"]
        let sc = kv["SC"] ?? kv["V"] ?? kv["SAFETYCODE"] ?? kv["VERIFYCODE"] ?? kv["PWD"]
        let dt = kv["DT"] ?? kv["MODEL"]
        if sn != nil || sc != nil || dt != nil {
            return ImouQRResult(
                serialNumber: sn,
                safetyCode: sc,
                rawModelCode: dt,
                friendlyModelName: ImouModelCatalog.friendlyName(for: dt),
                rtspURL: nil,
                rawValue: trimmed
            )
        }

        // 5. Plain Imou serial number (typically 12-24 alphanumeric chars)
        let isAlphanumericSN = trimmed.count >= 12 && trimmed.count <= 24 &&
            trimmed.range(of: "^[A-Za-z0-9]+$", options: .regularExpression) != nil
        if isAlphanumericSN {
            return ImouQRResult(
                serialNumber: trimmed,
                safetyCode: nil,
                rawModelCode: nil,
                friendlyModelName: nil,
                rtspURL: nil,
                rawValue: trimmed
            )
        }

        return ImouQRResult(
            serialNumber: nil,
            safetyCode: nil,
            rawModelCode: nil,
            friendlyModelName: nil,
            rtspURL: nil,
            rawValue: trimmed
        )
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
