import Foundation
import CryptoKit

/// bt-auth 签名实现 —— 从 APK 的 GwmCrypto.btSignHeaders() 字节码逐条还原
///
/// 还原依据（classes.dex 反汇编）：
///   GwmCrypto.btSignHeaders(String method, String path, String body, String nonce, String ts):
///     raw = method.toUpperCase()
///         + formatUrlPath(path)
///         + "bt-auth-appkey:" + APPKEY
///         + (nonce 非空 ? "bt-auth-nonce:"  + nonce : "")
///         + (ts    非空 ? "bt-auth-timestamp:" + ts : "")
///         + (body  非空 ? "json=" + body : "")
///         + SECRET32
///     sign = sha256Hex( URLEncoder.encode(raw, "UTF-8")
///                         .replace("+","%20").replace("%0A","")
///                         .replace("%09","").replace("%0D","") )
///   返回 4 个头：appkey / timestamp / sign / nonce
///
///   - APPKEY   = "7863128529"
///   - SECRET32 = "21382b32fea1d5fa03813d806d2dd64f"
///   - sha256Hex = SHA-256 后转小写 hex（GwmCrypto.hex 用 "0123456789abcdef"）
///   - formatUrlPath = 取 URL 的 path，按 "/" 分段首段保留（见字节码）
///
/// 注意：这是签名链路（GwmCrypto）的还原。登录/令牌接口另有一套
/// appSign()（用 SECRET36 + reorderSecret36 + AES），若登录报鉴权错，
/// 那是另一条签名，后续按需补。
struct DefaultBTSigner: BTSigning {

    private let appKey = Endpoints.btAppKey
    private let secret32 = "21382b32fea1d5fa03813d806d2dd64f"

    func headers(for method: String, path: String, body: String?, token: String?) -> [String: String] {
        let nonce = randomNonce()
        let ts = String(Int(Date().timeIntervalSince1970 * 1000))
        let sign = computeSign(method: method, path: path, body: body, nonce: nonce, ts: ts)

        var h: [String: String] = [
            "bt-auth-appkey": appKey,
            "bt-auth-nonce": nonce,
            "bt-auth-timestamp": ts,
            "bt-auth-sign": sign,
            "Content-Type": "application/json; charset=UTF-8",
            "Accept": "application/json"
        ]
        if let token, !token.isEmpty {
            h["Authorization"] = token
            h["G-TOKEN"] = token
        }
        return h
    }

    private func computeSign(method: String, path: String, body: String?, nonce: String, ts: String) -> String {
        var raw = method.uppercased()
        raw += formatUrlPath(path)
        raw += "bt-auth-appkey:" + appKey
        raw += "bt-auth-nonce:" + nonce
        raw += "bt-auth-timestamp:" + ts
        if let body, !body.isEmpty { raw += "json=" + body }
        raw += secret32

        let encoded = urlEncode(raw)
        return sha256Hex(encoded)
    }

    /// 对应 URLEncoder.encode(s,"UTF-8") + 三个 replace
    private func urlEncode(_ s: String) -> String {
        var out = ""
        for b in Array(s.utf8) {
            let c = b
            if (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || (c >= 48 && c <= 57)
                || c == 0x2D || c == 0x5F || c == 0x2E || c == 0x2A {
                out.append(Character(UnicodeScalar(c)))
            } else if c == 0x20 {
                out += "%20"
            } else {
                out += String(format: "%%%02X", c)
            }
        }
        return out
            .replacingOccurrences(of: "+", with: "%20")
            .replacingOccurrences(of: "%0A", with: "")
            .replacingOccurrences(of: "%09", with: "")
            .replacingOccurrences(of: "%0D", with: "")
    }

    /// 取 URL path 首段：字节码 formatUrlPath 取 new URL(s).getPath() 后 split("/")，
    /// 空段跳过，拼回第一段非空路径（形如 "/app-api/api/..." -> "/app-api"）
    private func formatUrlPath(_ s: String) -> String {
        // 去掉查询串（java new URL(s).getPath() 不含 ? 之后）
        let noQuery = s.split(separator: "?").first.map(String.init) ?? s
        var path = noQuery
        if let u = URL(string: noQuery), u.path.hasPrefix("/") { path = u.path }
        // 字节码行为：split("/") 后仅保留第一段非空 -> "/app-api"
        let parts = path.split(separator: "/").filter { !$0.isEmpty }
        return parts.first.map { "/" + $0 } ?? ""
    }

    private func randomNonce() -> String {
        let t = Int(Date().timeIntervalSince1970 * 1000)
        let n = Int(Date().timeIntervalSince1970 * 1_000_000) & 0x7fffffff
        return sha256Hex("\(t)\(n)").prefix(19).map { String($0) }.joined()
    }

    private func sha256Hex(_ s: String) -> String {
        let hash = SHA256.hash(data: Data(s.utf8))
        return hash.map { String(format: "%02x", $0) }.joined()
    }
}
