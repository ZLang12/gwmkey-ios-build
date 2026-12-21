import Foundation
import CommonCrypto
import CryptoKit

/// 网关链路 —— 逐行对齐 APK 反编译出的
/// `com/doubao/gwmkey/SecToken.java`、`CloudCtrl.java`、`CarStatus.java`。
///
/// 这三个类共用一套与 GwmCrypto.btSignHeaders 略有不同的签名：
///   raw = METHOD + 完整 PATH
///       + "bt-auth-appkey:7863128529"
///       + "bt-auth-nonce:" + nonce(16位hex)
///       + "bt-auth-timestamp:" + 毫秒时间戳
///       + (POST ? "json=" + body : "vin=" + vin)
///       + SECRET_KEY("21382b32fea1d5fa03813d806d2dd64f")
///   sign = sha256Hex( URLEncoder.encode(raw,"UTF-8").replace("+","") )
/// 注意：这里是 replace("+","")（删除空格），而 GwmCrypto 是 replace("+","%20")。
enum GatewayClient {
    static let appId    = "097a7099af30d960"
    static let appKey   = "7863128529"
    static let secret32 = "21382b32fea1d5fa03813d806d2dd64f"
    static let userAgent = "okhttp/4.2.2"

    static let genTokenPath = "/app-api/api/v3.0/vehicle/security/generate-token"
    static let remoteCtrlPath = "/app-api/api/v3.0/vehicle/remote-ctrl/timely"
    static let lastStatusPath = "/app-api/api/v3.0/vehicle/getLastStatus"
    static let lastStatusGtspPath = "/mabdm/app-bff-vehicle/app-api/api/v2.0/vehicle/getLastStatus"

    // MARK: - bt-auth-sign

    /// 生成 4 个 bt-auth 头（对齐 SecToken.post / CloudCtrl.doSend / CarStatus.signedGet）
    static func authHeaders(method: String, path: String, suffix: String,
                            account: Account, vin: String = "",
                            requestfrom: String = "app") -> [String: String] {
        let ts = String(Int64(Date().timeIntervalSince1970 * 1000))
        let nonce = String(sha256Hex("\(Date().timeIntervalSince1970)\(UInt64.random(in: 0...UInt64.max))").prefix(16))
        let raw = method.uppercased() + path
            + "bt-auth-appkey:" + appKey
            + "bt-auth-nonce:" + nonce
            + "bt-auth-timestamp:" + ts
            + suffix
            + secret32
        let sign = sha256Hex(javaURLEncode(raw).replacingOccurrences(of: "+", with: ""))
        return [
            "bt-auth-appkey": appKey,
            "bt-auth-nonce": nonce,
            "bt-auth-timestamp": ts,
            "bt-auth-sign": sign,
            "Content-Type": "application/json; charset=utf-8",
            "Accept": "application/json",
            "beanId": account.userId.isEmpty ? account.beanId : account.userId,
            "tenantId": "1",
            "terminal": "GW_APP_GWM",
            "tokenId": account.tokenId,
            "accessToken": account.accessToken,
            "enterPriseId": "CC01",
            "operatorRole": "0",
            "rs": "2",
            "sys": "app-android",
            "vin": vin,
            "cVer": "2.2.3",
            "appId": appId,
            "brand": "10",
            "requestfrom": requestfrom,
            "User-Agent": userAgent,
            "Accept-Encoding": "identity"
        ]
    }

    /// Java URLEncoder.encode(s,"UTF-8")：保留 [A-Za-z0-9.-*_]，空格 -> "+"，其余 %XX 大写
    static func javaURLEncode(_ s: String) -> String {
        var out = ""
        for b in Array(s.utf8) {
            if (b >= 65 && b <= 90) || (b >= 97 && b <= 122) || (b >= 48 && b <= 57)
                || b == 0x2D || b == 0x5F || b == 0x2E || b == 0x2A {
                out.append(Character(UnicodeScalar(b)))
            } else if b == 0x20 {
                out += "+"
            } else {
                out += String(format: "%%%02X", b)
            }
        }
        return out
    }

    static func sha256Hex(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - 车控密码 AES 加密（SecToken.VARIANTS）

    /// AES_KEY = {24,18,121,53,117,30,5,39,36,110,42,72,63,1,12,109}（SecToken.java 常量）
    /// 已核实：这正是 com.sapp.CryptoTool 的 static field "a"（<clinit> fill-array-data），
    /// native 的 aesEncryptStringWithBase64(md5Hex, key) 用的就是这把 key。
    private static let aesKey: [UInt8] = [24, 18, 121, 53, 117, 30, 5, 39, 36, 110, 42, 72, 63, 1, 12, 109]

    /// 对齐 SecToken.variantEncrypt(str, variant)，返回 Base64(NO_WRAP)
    static func variantEncrypt(password: String, variant: String) -> String? {
        let hex = MD5.hash(password)
        let raw = MD5.bytes(Array(password.utf8))
        // 明文类变体：服务端报「安防密码格式错误」，可能它期望的是明文/纯 md5Hex 而非 AES 密文
        // （APK SecToken.encryptWith 里有 plainmd5 / plainmd5up 模式）
        if variant == "plain_md5" { return hex }                       // 32 位小写 md5
        if variant == "plain_md5up" { return hex.uppercased() }        // 32 位大写 md5
        if variant == "plain_pwd" { return password }                  // 原始 6 位密码
        if variant == "b64_md5raw" { return Data(raw).base64EncodedString() } // 16 字节 digest 的 base64
        let data: [UInt8] = variant.hasPrefix("raw16") ? raw : Array(hex.utf8)
        let cbc = variant.contains("cbc")
        let noPad = variant.contains("nopad")
        let zeroIV = variant.contains("zero")
        let iv: [UInt8] = cbc ? (zeroIV ? [UInt8](repeating: 0, count: 16) : aesKey)
                              : [UInt8](repeating: 0, count: 16)
        var options: CCOptions = 0
        if !cbc { options |= CCOptions(kCCOptionECBMode) }
        if !noPad { options |= CCOptions(kCCOptionPKCS7Padding) }

        var out = [UInt8](repeating: 0, count: data.count + Int(kCCBlockSizeAES128) + 16)
        var outLen = 0
        let status = CCCrypt(
            CCOperation(kCCEncrypt), CCAlgorithm(kCCAlgorithmAES), options,
            aesKey, Int(kCCKeySizeAES128), iv,
            data, data.count, &out, out.count, &outLen
        )
        guard status == kCCSuccess, outLen > 0 else { return nil }
        return Data(out[0..<outLen]).base64EncodedString()
    }

    /// SecToken.VARIANTS 的尝试顺序
    /// 明文类放最前：服务端报「安防密码格式错误」，优先验证明文/纯 md5 是否被接受
    static let variants = [
        "plain_md5", "plain_md5up", "plain_pwd", "b64_md5raw",
        "ecb_nopad", "cbc_key_nopad", "cbc_zero_nopad", "ecb_p5",
        "cbc_key_p5", "cbc_zero_p5", "raw16_ecb_p5", "raw16_ecb_nopad"
    ]

    /// 对齐 CloudCtrl.doSend 的 seqNo：md5Hex(nanoTime+random).uppercased() + 1000..8999
    static func seqNo() -> String {
        let n = "\(DispatchTime.now().uptimeNanoseconds)\(Double.random(in: 0...1))"
        return MD5.hash(n).uppercased() + String(Int.random(in: 1000...8999))
    }

    /// 对齐 WatchActivity.cloudCmd：这些错误码表示需要车控密码换令牌
    static let passwordRequiredCodes = ["551120", "551021", "551014", "308026", "550001"]

    static func needsSecurityPassword(_ message: String) -> Bool {
        passwordRequiredCodes.contains { message.contains($0) }
    }
}

/// 云控令牌（对齐 SecToken 的 PREF="gwm_watch_sec"，LIFE_MS=30 天）
struct SecurityTokenStore {
    private static let tokenKey = "gwm_ios_security_token"
    private static let expireKey = "gwm_ios_security_token_expire"
    static let lifeMs: TimeInterval = 2_592_000   // expireTime=2592000 秒

    static func save(_ token: String) {
        UserDefaults.standard.set(token, forKey: tokenKey)
        UserDefaults.standard.set(Date().timeIntervalSince1970 + lifeMs, forKey: expireKey)
    }

    static var token: String {
        let expire = UserDefaults.standard.double(forKey: expireKey)
        guard Date().timeIntervalSince1970 < expire else { return "" }
        return UserDefaults.standard.string(forKey: tokenKey) ?? ""
    }

    static var ready: Bool { !token.isEmpty }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: tokenKey)
        UserDefaults.standard.removeObject(forKey: expireKey)
    }
}
