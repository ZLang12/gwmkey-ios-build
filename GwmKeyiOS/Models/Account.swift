import Foundation

/// 登录态 —— 对应安卓端 Account / LoginApi.Resp 的 token 链
struct Account: Codable {
    var phone: String = ""
    var ssoId: String = ""
    var ssoToken: String = ""
    var tspToken: String = ""
    var gToken: String = ""
    var accessToken: String = ""
    var jgToken: String = ""
    var beanId: String = ""
    var deviceToken: String = ""
    var navinfoId: String = ""
    var isLoggedIn: Bool = false

    var hasSession: Bool { !ssoToken.isEmpty || !accessToken.isEmpty }

    /// 宽松解析登录响应，兼容多种字段命名
    static func parse(_ json: [String: Any]) -> Account {
        var a = Account()
        func s(_ keys: [String]) -> String {
            for k in keys { if let v = json[k] as? String { return v } }
            if let data = json["data"] as? [String: Any] {
                for k in keys { if let v = data[k] as? String { return v } }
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
        a.deviceToken = s(["deviceToken"])
        a.navinfoId = s(["navinfoId"])
        a.isLoggedIn = !a.ssoToken.isEmpty || !a.accessToken.isEmpty
        return a
    }
}
