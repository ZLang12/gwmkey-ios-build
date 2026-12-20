import Foundation
import CommonCrypto

/// G_A 加密 —— 从 APK 的 GwmCrypto.gaEncrypt() 精确还原（jadx 交叉验证）
///
/// 算法（OpenSSL EVP_BytesToKey 风格）：
///   key/iv = EVP_BytesToKey(password, salt, MD5, 1轮) 取 48 字节：
///             prev = MD5(prev + password + salt)，循环拼接至 48 字节
///             key = [0..<32] (AES-256)，iv = [32..<48]
///   cipher = AES-256-CBC + PKCS7Padding（Java 的 PKCS5Padding 对 AES 等价于 PKCS7）
///   enc = AES-256-CBC(key, iv).encrypt(plain UTF-8)
///   out = "Salted__"(8B) + salt(8B) + enc
///   return "G_A(" + Base64(out) + "," + mode + ")"
///
/// 登录用 mode=2 => 密码 KEY2；mode=1 => KEY1。
/// salt 为 8 字节随机数，随密文一起输出（与安卓一致）。
///
/// 已用 Java 基准程序以固定 salt 对拍，Base64 输出完全一致。
enum GACrypt {
    private static let key1 = "Qin.1^0123456789abcdef0123456789abcdef0123456789abcdef012345cdef"
    private static let key2 = "Gwn*9$0123456789abcdef0123456789abcdef0189abcdef0123456789abcdef"

    /// 加密字符串，mode: 1 或 2；salt 随机
    static func encrypt(_ plain: String, mode: Int) -> String {
        var salt = [UInt8](repeating: 0, count: 8)
        for i in 0..<8 { salt[i] = UInt8.random(in: 0...255) }
        return encrypt(plain, mode: mode, salt: salt)
    }

    /// 可指定 salt（便于测试对拍）
    static func encrypt(_ plain: String, mode: Int, salt: [UInt8]) -> String {
        let password = (mode == 1) ? key1 : key2
        let evp = evpBytesToKey(Array(password.utf8), salt: salt)   // 48 bytes
        let key = Array(evp[0..<32])
        let iv  = Array(evp[32..<48])

        let enc = aes256CBCEncrypt(Array(plain.utf8), key: key, iv: iv)

        var out = Array("Salted__".utf8)   // 8
        out += salt                        // 8
        out += enc                         // n
        return "G_A(" + Data(out).base64EncodedString() + "," + String(mode) + ")"
    }

    /// AES-256-CBC + PKCS7Padding 加密（CommonCrypto，系统库，全 iOS 版本可用）
    static func aes256CBCEncrypt(_ data: [UInt8], key: [UInt8], iv: [UInt8]) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: data.count + Int(kCCBlockSizeAES128))
        var outLen = 0
        let status = CCCrypt(
            CCOperation(kCCEncrypt),
            CCAlgorithm(kCCAlgorithmAES),
            CCOptions(kCCOptionPKCS7Padding),
            key, Int(kCCKeySizeAES256),
            iv,
            data, data.count,
            &out, out.count, &outLen
        )
        guard status == kCCSuccess else { return [] }
        return Array(out[0..<outLen])
    }

    /// AES-256-CBC + PKCS7Padding 解密
    static func aes256CBCDecrypt(_ data: [UInt8], key: [UInt8], iv: [UInt8]) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: data.count + Int(kCCBlockSizeAES128))
        var outLen = 0
        let status = CCCrypt(
            CCOperation(kCCDecrypt),
            CCAlgorithm(kCCAlgorithmAES),
            CCOptions(kCCOptionPKCS7Padding),
            key, Int(kCCKeySizeAES256),
            iv,
            data, data.count,
            &out, out.count, &outLen
        )
        guard status == kCCSuccess else { return [] }
        return Array(out[0..<outLen])
    }

    /// 密码串（供 GADecrypt 复用）
    static func password(for mode: Int) -> String { (mode == 1) ? key1 : key2 }

    /// EVP_BytesToKey: prev = MD5(prev + password + salt)，循环至 48 字节
    static func evpBytesToKey(_ password: [UInt8], salt: [UInt8]) -> [UInt8] {
        var out = [UInt8]()
        var prev = [UInt8]()
        while out.count < 48 {
            var input = prev
            input += password
            input += salt
            prev = MD5.bytes(input)
            out += prev
        }
        return Array(out[0..<48])
    }
}

/// G_A 解密 —— 对应 GwmCrypto.gaDecrypt()
/// 输入形如 "G_A(<base64>,mode)"；base64 解码后 = "Salted__"(8) + salt(8) + ciphertext。
enum GADecrypt {
    static func decrypt(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.hasPrefix("G_A("), t.hasSuffix(")") else { return t }
        let inner = String(t.dropFirst(4).dropLast())
        guard let comma = inner.lastIndex(of: ",") else { return t }
        let b64 = String(inner[..<comma])
        let mode = Int(String(inner[inner.index(after: comma)...]).trimmingCharacters(in: .whitespaces)) ?? 2
        guard let raw = Data(base64Encoded: b64), raw.count >= 24 else { return t }
        let bytes = Array(raw)
        // 校验 "Salted__"
        let magic = Array("Salted__".utf8)
        guard Array(bytes[0..<8]) == magic else { return t }
        let salt = Array(bytes[8..<16])
        let cipher = Array(bytes[16...])
        let password = GACrypt.password(for: mode)
        let evp = GACrypt.evpBytesToKey(Array(password.utf8), salt: salt)
        let key = Array(evp[0..<32])
        let iv = Array(evp[32..<48])
        let plain = GACrypt.aes256CBCDecrypt(cipher, key: key, iv: iv)
        return String(bytes: plain, encoding: .utf8)
    }
}
