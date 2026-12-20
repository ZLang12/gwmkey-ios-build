import Foundation

/// 登录态 —— 对应安卓端 Account / LoginApi.Resp 的 token 链
/// 自定义 Decodable 用 decodeIfPresent，保证 Keychain 里的旧版会话仍可读取。
struct Account: Codable {
    var phone: String = ""
    var ssoId: String = ""
    var ssoToken: String = ""
    var tspToken: String = ""
    var gToken: String = ""
    var accessToken: String = ""
    var jgToken: String = ""
    var beanId: String = ""
    var userId: String = ""       // 网关头 beanId 实际取 Account.userId()
    var tokenId: String = ""      // 网关头 tokenId
    var deviceToken: String = ""
    var navinfoId: String = ""
    var isLoggedIn: Bool = false

    var hasSession: Bool { !ssoToken.isEmpty || !accessToken.isEmpty }

    private enum CodingKeys: String, CodingKey {
        case phone, ssoId, ssoToken, tspToken, gToken, accessToken, jgToken
        case beanId, userId, tokenId, deviceToken, navinfoId, isLoggedIn
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        phone       = try c.decodeIfPresent(String.self, forKey: .phone) ?? ""
        ssoId       = try c.decodeIfPresent(String.self, forKey: .ssoId) ?? ""
        ssoToken    = try c.decodeIfPresent(String.self, forKey: .ssoToken) ?? ""
        tspToken    = try c.decodeIfPresent(String.self, forKey: .tspToken) ?? ""
        gToken      = try c.decodeIfPresent(String.self, forKey: .gToken) ?? ""
        accessToken = try c.decodeIfPresent(String.self, forKey: .accessToken) ?? ""
        jgToken     = try c.decodeIfPresent(String.self, forKey: .jgToken) ?? ""
        beanId      = try c.decodeIfPresent(String.self, forKey: .beanId) ?? ""
        userId      = try c.decodeIfPresent(String.self, forKey: .userId) ?? ""
        tokenId     = try c.decodeIfPresent(String.self, forKey: .tokenId) ?? ""
        deviceToken = try c.decodeIfPresent(String.self, forKey: .deviceToken) ?? ""
        navinfoId   = try c.decodeIfPresent(String.self, forKey: .navinfoId) ?? ""
        isLoggedIn  = try c.decodeIfPresent(Bool.self, forKey: .isLoggedIn) ?? false
    }

    /// 宽松解析登录响应，兼容多种字段命名
    static func parse(_ json: [String: Any]) -> Account {
        var a = Account()
        func s(_ keys: [String]) -> String {
            for k in keys { if let v = json[k] as? String { return v } }
            if let data = json["data"] as? [String: Any] {
                for k in keys { if let v = data[k] as? String { return v } }
            }
            // 数字型 id（userId / beanId 常见）
            for k in keys {
                if let v = json[k] as? Int { return String(v) }
                if let d = json["data"] as? [String: Any], let v = d[k] as? Int { return String(v) }
            }
            return ""
        }
        a.phone = s(["phone", "mobile"])
        a.ssoId = s(["ssoId", "ssoid"])
        a.ssoToken = s(["ssoToken", "ssoTk"])
        a.tspToken = s(["tspToken", "gToken", "jgToken"])
        a.gToken = s(["gToken", "tspToken"])
        a.accessToken = s(["accessToken", "token"])
        a.jgToken = s(["jgToken"])
        a.beanId = s(["beanId"])
        a.userId = s(["userId", "uid", "userCode"])
        a.tokenId = s(["tokenId", "tspToken", "navinfoId"])
        a.deviceToken = s(["deviceToken"])
        a.navinfoId = s(["navinfoId"])
        a.isLoggedIn = !a.ssoToken.isEmpty || !a.accessToken.isEmpty
        return a
    }
}
