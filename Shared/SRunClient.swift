import Foundation

// ponytail: 用 JSONSerialization 而不是 Codable，SRun 各版本字段时而 Int 时而 String，Any 兜底最少代码。
struct TrafficInfo {
    let remainBytes: Int64
    let packageRemainBytes: Int64
    let totalRemainBytes: Int64
    let usedBytes: Int64
    let userName: String
    let productName: String
    let onlineIP: String
    let deviceCount: Int
    let fetchedAt: Date
}

/// 校园网 portal 地址集中管理，避免散落在各文件里的魔法字符串。
enum PortalConfig {
    static let host = "http://10.0.31.130"
    static var radUserInfoPath: String { "/cgi-bin/rad_user_info" }
    static var loginURL: URL? {
        URL(string: "\(host)/srun_portal_pc?ac_id=1&theme=pro")
    }
}

enum SRunError: LocalizedError {
    case notOnline(String)
    case badResponse(String)
    case httpStatus(Int)
    case network(Error)

    var errorDescription: String? {
        switch self {
        case .notOnline(let msg): return msg.isEmpty ? "未登录校园网" : msg
        case .badResponse(let msg): return "解析失败：\(msg)"
        case .httpStatus(let code): return "校园网服务异常（HTTP \(code)）"
        case .network(let e): return e.localizedDescription
        }
    }
}

enum SRunClient {
    static func fetch() async throws -> TrafficInfo {
        // callback 名任意，_ 防缓存
        let ms = Int(Date().timeIntervalSince1970 * 1000)
        guard let url = URL(string: "\(PortalConfig.host)\(PortalConfig.radUserInfoPath)?callback=jsonp&_=\(ms)") else {
            throw SRunError.badResponse("URL 非法")
        }
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X) NCUT-Traffic/1.0", forHTTPHeaderField: "User-Agent")
        req.cachePolicy = .reloadIgnoringLocalCacheData

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw SRunError.network(error)
        }
        // 非 2xx（如 302 跳登录页、500）直接按服务异常处理，不再硬塞进 JSONP 解析。
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw SRunError.httpStatus(http.statusCode)
        }
        return try parse(data)
    }

    static func parse(_ data: Data) throws -> TrafficInfo {
        guard let text = String(data: data, encoding: .utf8) else {
            throw SRunError.badResponse("非 UTF-8")
        }
        // jsonp({...}) -> {...}
        guard let l = text.firstIndex(of: "("), let r = text.lastIndex(of: ")"), l < r else {
            throw SRunError.badResponse(text.prefix(80).description)
        }
        let jsonStr = String(text[text.index(after: l)..<r])
        guard let jsonData = jsonStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
            throw SRunError.badResponse(jsonStr.prefix(80).description)
        }

        guard let err = obj["error"] as? String else {
            throw SRunError.badResponse("缺少 error 字段")
        }
        guard err == "ok" else {
            throw SRunError.notOnline(err)
        }

        func i64(_ key: String) -> Int64? {
            // JSONSerialization 的数字是 NSNumber（Int/Double），直接 as? Int64 会失败，
            // 必须先走 NSNumber；字符串形式（如 "12345"）再走 Int64(_:)。
            if let n = obj[key] as? NSNumber { return n.int64Value }
            if let s = obj[key] as? String { return Int64(s.trimmingCharacters(in: .whitespaces)) }
            return nil
        }
        func str(_ key: String) -> String {
            if let v = obj[key] as? String { return v }
            if let v = obj[key] as? NSNumber { return v.stringValue }
            return ""
        }
        func counter(_ key: String) -> Int64 {
            max(0, i64(key) ?? 0)
        }

        guard let remain = i64("remain_bytes"), remain >= 0,
              let packageRemain = i64("package_remain_bytes"), packageRemain >= 0 else {
            throw SRunError.badResponse("缺少有效的余量字段")
        }
        let (totalRemain, overflow) = remain.addingReportingOverflow(packageRemain)
        guard !overflow else { throw SRunError.badResponse("总剩余流量超出范围") }

        let product = str("products_name").isEmpty ? str("billing_name") : str("products_name")
        return TrafficInfo(
            remainBytes: remain,
            packageRemainBytes: packageRemain,
            totalRemainBytes: totalRemain,
            usedBytes: counter("sum_bytes"),
            userName: str("user_name"),
            productName: product,
            onlineIP: str("online_ip"),
            deviceCount: Int(counter("online_device_total")),
            fetchedAt: Date()
        )
    }
}

/// 1024 基，菜单栏 1 位小数紧凑显示，下拉 2 位小数。校园网习惯叫 GB，实际按 GiB 算。
enum ByteFormat {
    /// 固定 POSIX locale，避免部分地区小数点变逗号（如 59,0G）。
    private static let posix = Locale(identifier: "en_US_POSIX")

    static func menu(_ bytes: Int64) -> String {
        String(format: "%.1fG", locale: posix, Double(bytes) / 1024 / 1024 / 1024)
    }
    static func detail(_ bytes: Int64) -> String {
        let g = Double(bytes) / 1024 / 1024 / 1024
        if g >= 1 { return String(format: "%.2f GB", locale: posix, g) }
        let m = Double(bytes) / 1024 / 1024
        if m >= 1 { return String(format: "%.1f MB", locale: posix, m) }
        let k = Double(bytes) / 1024
        return String(format: "%.0f KB", locale: posix, k)
    }
    static func masked(_ name: String) -> String {
        guard name.count > 8 else { return name }
        return String(name.prefix(4)) + "***" + String(name.suffix(4))
    }
}
