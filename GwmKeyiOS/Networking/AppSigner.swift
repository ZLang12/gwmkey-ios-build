import Foundation
import CryptoKit

/// 登录签名 appSign —— 从 APK 的 GwmCrypto.appSign() 字节码精确还原（jadx + androguard 双验证）
///
/// 安卓调用点（LoginApi.gappPost）：
///   timestamp = String.valueOf(System.currentTimeMillis())
///   sign = GwmCrypto.appSign("POST", fullURL, encryptedBody, authorization, timestamp)
///   请求头放入 "Sign"，同时 "TimeStamp" = timestamp
///
/// 完整算法（GwmCrypto.appSign，见反编译源码）：
///   method     -> 大写（null 视为 POST）
///   parseInt   = Integer.parseInt(ts 末5位) % 32
///   secret36   = (Long.parseLong(ts) % 2 != 0) ? reorderSecret36() : SECRET36
///   重复 secret36 至长度 >= parseInt+6，截取 [parseInt, parseInt+6)  -> segmentA
///   parseLong  = (int)(Long.parseLong(ts) % 8)
///   segmentB   = DEVICE_ID[parseLong, parseLong+6)
///   authTail   = authorization.trim().length()>9 ? authorization.trim()[3,9) : ""
///   dynamicKey = SECRET32 + segmentA + segmentB + authTail
///
///   sb = METHOD + path(完整URL)
///   appendKv(sb,"appid",APP_ID_APP) / authorization / deviceid / noteid /
///           sourceapp / sourceappver / sourcetype / timestamp
///   if METHOD=="POST": sb += "json=" + body
///   sb += dynamicKey
///   return sha256Hex(sb)
///
///   appendKv: sb += key.lowercased() + ":" + (value ?? "")
///   sha256Hex: SHA-256 后小写 hex（"0123456789abcdef"）
///
/// 已用 Java 基准程序对拍验证（ts 奇/偶、auth 空/非空）完全一致。
enum AppSigner {
    // 常量（与 GwmCrypto 一致）
    private static let appId     = "GWM-APP-ANDROID-1100018"
    private static let deviceId  = "81a79612dcf2453b9643da8c31cb2a7d"
    private static let noteId    = "145765423214576567716671"
    private static let secret32  = "E3*138%pb=GcflmhmsaA4WU^J-f&0Ofe"
    private static let secret36  = "t8X_MybKFjp-Kg^mt99ALe-ArGzJE5mpCOra"

    /// method: "POST"; path: 完整请求 URL; body: 已加密的 body; authorization: 授权串; timestamp: 毫秒时间戳字符串
    static func sign(method: String?, path: String, body: String?, authorization: String?, timestamp: String) -> String {
        let upper = (method == nil) ? "POST" : method!.uppercased()

        // ts 末 5 位 % 32（Java Integer.parseInt，输入为纯数字）
        let last5 = timestamp.suffix(5)
        let parseInt = (Int(last5) ?? 0) % 32

        // ts 全值 % 2：奇数用重排密钥，偶数用原始 SECRET36
        let tsVal = Int64(timestamp) ?? 0
        let secret = (tsVal % 2 != 0) ? reorderSecret36() : secret36

        // 重复密钥至长度 >= parseInt+6，截取 6 字符
        var repeated = secret
        while repeated.count < parseInt + 6 { repeated += secret }
        let a = Array(repeated)
        let segmentA = String(a[parseInt..<(parseInt + 6)])

        // DEVICE_ID 截取 [parseLong, parseLong+6)
        let parseLong = Int(tsVal % 8)
        let dev = Array(deviceId)
        let segmentB = String(dev[parseLong..<(parseLong + 6)])

        // authorization trim 后长度>9 取 [3,9)
        let auth = authorization ?? ""
        let trimmed = auth.trimmingCharacters(in: .whitespacesAndNewlines)
        let authTail = trimmed.count > 9 ? String(Array(trimmed)[3..<9]) : ""

        let dynamicKey = secret32 + segmentA + segmentB + authTail

        var sb = upper + path
        sb = appendKv(sb, "appid", appId)
        sb = appendKv(sb, "authorization", auth)
        sb = appendKv(sb, "deviceid", deviceId)
        sb = appendKv(sb, "noteid", noteId)
        sb = appendKv(sb, "sourceapp", "GWM")
        sb = appendKv(sb, "sourceappver", "2.2.3")
        sb = appendKv(sb, "sourcetype", "ANDROID")
        sb = appendKv(sb, "timestamp", timestamp)
        if upper == "POST" {
            sb += "json=" + (body ?? "")
        }
        sb += dynamicKey
        return sha256Hex(sb)
    }

    /// key.lowercased() + ":" + (value ?? "")
    private static func appendKv(_ sb: String, _ key: String, _ value: String?) -> String {
        return sb + key.lowercased() + ":" + (value ?? "")
    }

    /// 36 字符按 6x6 矩阵转置：for i in 0..<6 { for j in 0..<6 { append(SECRET36[j*6+i]) } }
    private static func reorderSecret36() -> String {
        let s = Array(secret36)
        var out = ""
        for i in 0..<6 {
            for j in 0..<6 {
                out.append(s[j * 6 + i])
            }
        }
        return out
    }

    private static func sha256Hex(_ s: String) -> String {
        let hash = SHA256.hash(data: Data(s.utf8))
        return hash.map { String(format: "%02x", $0) }.joined()
    }
}
