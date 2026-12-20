import Foundation

/// 网络层：对齐 APK 还原出的云端链路
/// 登录链路走 LoginApi.gappPost（appSign + G_A 加密）；车辆/车况/远控走 bt-auth-sign。
@MainActor
final class APIClient: ObservableObject {
    static let shared = APIClient()

    var signer: BTSigning = DefaultBTSigner()
    @Published var account: Account = Account()
    @Published var lastError: String = ""

    private let store = TokenStore()
    private let session = URLSession.shared

    init() {
        if let saved = store.load() { account = saved }
    }

    // MARK: - 登录链路（对齐 LoginApi.gappPost）

    /// 1. 发送短信验证码
    ///    Android: gappPost("/api-guser/v5/user/login-sms/send",
    ///              gaEncrypt("{\"phone\":..,\"flag\":\"LOGIN\"}", 2), "", "", "", "", "", true)
    func sendSms(phone: String) async throws {
        let plain = "{\"phone\":\"\(esc(phone))\",\"flag\":\"LOGIN\"}"
        let body = GACrypt.encrypt(plain, mode: 2)
        _ = try await gappPost(path: "/api-guser/v5/user/login-sms/send",
                               encBody: body, gToken: "", authorization: "", ssoId: "", beanId: "")
    }

    /// 2. 短信登录 → ssoId/ssoToken/gToken/beanId → SSO → navinfo → token/submit
    func smsLogin(phone: String, code: String) async throws -> Account {
        let plain = "{\"code\":\"\(esc(code))\",\"phone\":\"\(esc(phone))\",\"deviceToken\":\"\"}"
        let encBody = GACrypt.encrypt(plain, mode: 2)
        let json = try await gappPost(path: "/api-guser/v5/user/sms-login",
                                      encBody: encBody, gToken: "", authorization: "", ssoId: "", beanId: "")

        var acc = Account.parse(json)
        acc.phone = phone

        guard !acc.ssoId.isEmpty, !acc.ssoToken.isEmpty else {
            throw APIError.login("短信登录响应缺少 ssoId/ssoToken")
        }

        // 数据可能是 G_A(...) 加密字符串，尝试解密后重新解析
        acc = enrich(acc, from: json)

        // 3. SSO 登录换取 accessToken
        let ssoBody = "{\"appType\":0,\"deviceId\":\"\(Endpoints.deviceId)\",\"phone\":\"\(esc(phone))\",\"ssoId\":\"\(esc(acc.ssoId))\",\"ssoToken\":\"\(esc(acc.ssoToken))\"}"
        let ssoURL = Endpoints.gatewayBase + Endpoints.ssoLogin
        let ssoJSON = try await rawRequest(method: "POST", url: ssoURL, body: ssoBody,
                                           headers: ssoLoginHeaders(beanId: acc.beanId))
        let ssoAcc = Account.parse(ssoJSON)
        if !ssoAcc.accessToken.isEmpty { acc.accessToken = ssoAcc.accessToken }
        if !ssoAcc.beanId.isEmpty { acc.beanId = ssoAcc.beanId }
        if acc.accessToken.isEmpty {
            throw APIError.login("loginSSOAccount 未返回 accessToken")
        }

        // 4. navinfo token（尽力而为，失败不阻断）
        if let navinfo = try? await fetchNavinfoToken(phone: phone, ssoId: acc.ssoId, ssoToken: acc.ssoToken),
           !navinfo.isEmpty {
            acc.navinfoId = navinfo
        }

        // 5. token/submit（安卓此处 body 为明文 JSON）
        let submitBody = "{\"jgToken\":\"\",\"beanId\":\"\(esc(acc.beanId))\",\"navinfoId\":\"\(esc(acc.navinfoId))\",\"tspToken\":\"\(esc(acc.accessToken))\"}"
        _ = try? await gappPost(path: "/api-guser/v1/token/submit", encBody: submitBody,
                                gToken: acc.gToken, authorization: acc.accessToken,
                                ssoId: acc.ssoId, beanId: acc.beanId)

        acc.isLoggedIn = true
        account = acc
        store.save(acc)
        return acc
    }

    func logout() {
        account = Account()
        store.clear()
    }

    /// gappPost：登录/令牌链路通用请求（对齐 LoginApi.gappPost）
    private func gappPost(path: String, encBody: String, gToken: String,
                          authorization: String, ssoId: String, beanId: String) async throws -> [String: Any] {
        let url = Endpoints.gappBase + path
        let ts = String(Int64(Date().timeIntervalSince1970 * 1000))
        let sign = AppSigner.sign(method: "POST", path: url, body: encBody,
                                  authorization: authorization, timestamp: ts)

        let h: [String: String] = [
            "Accept": "application/json",
            "G-TOKEN": gToken,
            "Authorization": authorization,
            "ssoId": ssoId,
            "SourceApp": "GWM",
            "Content-Type": "application/json; charset=utf-8",
            "SourceType": "ANDROID",
            "SourceAppVer": "2.2.3",
            "SourceAppCode": "2230",
            "AppId": Endpoints.appId,
            "TimeStamp": ts,
            "DeviceId": Endpoints.deviceId,
            "beanId": beanId,
            "NoteId": Endpoints.noteId,
            "Sign": sign,
            "User-Agent": Endpoints.userAgent
        ]
        return try await rawRequest(method: "POST", url: url, body: encBody, headers: h)
    }

    /// loginSSOAccount 请求头（对齐 LoginApi.login：业务头 + btSignHeaders）
    private func ssoLoginHeaders(beanId: String) -> [String: String] {
        let url = Endpoints.gatewayBase + Endpoints.ssoLogin
        var h: [String: String] = [
            "Accept": "application/json",
            "beanId": beanId,
            "tenantId": "1",
            "terminal": "GW_APP_GWM",
            "tokenId": "",
            "accessToken": "",
            "enterPriseId": "CC01",
            "operatorRole": "0",
            "rs": "2",
            "system": "app-android",
            "vin": "",
            "cVer": "2.2.3",
            "appId": Endpoints.appIdGw,
            "brand": "GWM",
            "Content-Type": "application/json",
            "User-Agent": Endpoints.userAgent
        ]
        let bt = signer.headers(for: "POST", path: url, body: nil, token: nil)
        for (k, v) in bt where k.hasPrefix("bt-auth-") { h[k] = v }
        return h
    }

    /// navinfo token（对齐 LoginApi.fetchNavinfoToken）
    private func fetchNavinfoToken(phone: String, ssoId: String, ssoToken: String) async throws -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMddHHmmssSSS"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        let ts = formatter.string(from: Date())

        let bodyObj: [String: Any] = [
            "pushId": "0", "pushKey": "0", "ssoid": ssoId,
            "phone": phone, "appType": 0, "ssoTk": ssoToken
        ]
        let headerObj: [String: Any] = [
            "brandType": "GWM", "cVer": "2.2.3", "fn": "GW.M.APP_LOGIN",
            "fv": "0202", "mobileId": Endpoints.deviceId, "osType": "Android:MI 5X",
            "osVer": "8.1.0", "rs": "2", "ts": ts, "tk": "", "ver": "1.0"
        ]
        let pObj: [String: Any] = ["body": bodyObj, "header": headerObj]
        let pStr = jsonCompact(pObj)
        let pEncoded = pStr.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? pStr
        let url = "\(Endpoints.carAPIBase)/tsp/v1/proxy/navinfo/GW.M.APP_LOGIN?p=\(pEncoded)"

        let h: [String: String] = [
            "ver": "1.0", "cid": Endpoints.deviceId, "client": "phone", "sign": "",
            "time": String(Int64(Date().timeIntervalSince1970 * 1000)),
            "ckey": "ea49a50f914b8d38af1c84809d302683", "protocolVer": "2.1.2",
            "token": "", "brandType": "GWM"
        ]
        let json = try await rawRequest(method: "GET", url: url, body: nil, headers: h)
        if let b = json["body"] as? [String: Any] { return b["tokenId"] as? String ?? "" }
        if let b = json["data"] as? [String: Any] { return b["tokenId"] as? String ?? "" }
        return json["tokenId"] as? String ?? ""
    }

    // MARK: - 车辆 / 车况 / 远控（沿用 bt-auth-sign）

    func queryVehicles() async throws -> [Vehicle] {
        let body = "{\"vehicleVersion\":13}"
        let json = try await gappPost(path: Endpoints.queryVehicles, encBody: body,
                                      gToken: account.gToken, authorization: account.accessToken,
                                      ssoId: account.ssoId, beanId: account.beanId)
        let list = extractArray(json, keys: ["acquireVehiclesList", "vehicleList", "vehicles", "list", "data", "result"])
        return list.compactMap { Vehicle.parse($0) }
    }

    func fetchStatus(vin: String) async throws -> CarStatus {
        let path = Endpoints.lastStatus + "?vin=" + vin
        let json = try await request(method: "GET", path: path, body: nil, base: Endpoints.appAPIBase)
        return CarStatus.parse(json)
    }

    func send(_ command: Command, to vin: String) async throws -> Bool {
        let body = command.requestBody(vin: vin)
        let json = try await request(method: "POST", path: Endpoints.remoteCtrl,
                                     body: body, base: Endpoints.appAPIBase)
        if let code = json["code"] as? Int { return code == 0 }
        if let success = json["success"] as? Bool { return success }
        return true
    }

    // MARK: - 底层请求

    /// 车辆/车况/远控：bt-auth-sign 注入
    private func request(method: String, path: String, body: [String: Any]?,
                         base: String, auth: Bool = true) async throws -> [String: Any] {
        guard let url = URL(string: base + path) else { throw APIError.invalidURL }
        var bodyString: String?
        var httpBody: Data?
        if let body {
            httpBody = try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
            bodyString = String(data: httpBody ?? Data(), encoding: .utf8)
        }
        let token = auth ? (account.accessToken.isEmpty ? account.ssoToken : account.accessToken) : nil
        let headers = signer.headers(for: method, path: path, body: bodyString, token: token)
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.httpBody = httpBody
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        return try await perform(req)
    }

    /// 原始字符串 body + 自定义头（登录链路用）
    private func rawRequest(method: String, url: String, body: String?,
                            headers: [String: String]) async throws -> [String: Any] {
        guard let u = URL(string: url) else { throw APIError.invalidURL }
        var req = URLRequest(url: u)
        req.httpMethod = method
        if let body { req.httpBody = Data(body.utf8) }
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        return try await perform(req)
    }

    /// 执行请求并解析 JSON（兼容 G_A 加密响应）
    private func perform(_ req: URLRequest) async throws -> [String: Any] {
        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else { throw APIError.noResponse }
            let text = String(data: data, encoding: .utf8) ?? ""
            guard (200..<300).contains(http.statusCode) else {
                throw APIError.http(http.statusCode, text)
            }
            if data.isEmpty { return [:] }
            var payload = text
            if text.hasPrefix("G_A("), let decrypted = GADecrypt.decrypt(text) {
                payload = decrypted
            }
            guard let d = payload.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: d) else {
                return ["raw": payload]
            }
            if let dict = obj as? [String: Any] { return dict }
            return ["data": obj]
        } catch let e as APIError {
            lastError = e.localizedDescription
            throw e
        } catch {
            lastError = error.localizedDescription
            throw APIError.network(error)
        }
    }

    // MARK: - 工具

    private func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    private func jsonCompact(_ obj: [String: Any]) -> String {
        guard let d = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]),
              let s = String(data: d, encoding: .utf8) else { return "{}" }
        return s
    }

    /// 若 data 字段是 G_A(...) 字符串，解密后重解析补全账户
    private func enrich(_ acc: Account, from json: [String: Any]) -> Account {
        var a = acc
        var candidates: [[String: Any]] = [json]
        if let data = json["data"] as? [String: Any] { candidates.append(data) }
        if let ds = json["data"] as? String, ds.hasPrefix("G_A("), let dec = GADecrypt.decrypt(ds),
           let dd = dec.data(using: .utf8), let obj = try? JSONSerialization.jsonObject(with: dd),
           let dict = obj as? [String: Any] { candidates.append(dict) }
        for c in candidates {
            let parsed = Account.parse(c)
            if a.ssoId.isEmpty { a.ssoId = parsed.ssoId }
            if a.ssoToken.isEmpty { a.ssoToken = parsed.ssoToken }
            if a.beanId.isEmpty { a.beanId = parsed.beanId }
            if a.gToken.isEmpty { a.gToken = parsed.gToken }
            if a.accessToken.isEmpty { a.accessToken = parsed.accessToken }
            if a.deviceToken.isEmpty { a.deviceToken = parsed.deviceToken }
        }
        return a
    }

    private func extractArray(_ json: [String: Any], keys: [String]) -> [[String: Any]] {
        for k in keys {
            if let arr = json[k] as? [[String: Any]] { return arr }
            if let arr = json[k] as? [Any] { return arr.compactMap { $0 as? [String: Any] } }
            if let nested = json[k] as? [String: Any] {
                for nk in keys { if let arr = nested[nk] as? [[String: Any]] { return arr } }
            }
            if let text = json[k] as? String, text.hasPrefix("G_A("),
               let dec = GADecrypt.decrypt(text), let d = dec.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: d),
               let nested = obj as? [String: Any] {
                for nk in keys { if let arr = nested[nk] as? [[String: Any]] { return arr } }
            }
        }
        return []
    }
}

enum APIError: LocalizedError {
    case invalidURL
    case noResponse
    case http(Int, String)
    case network(Error)
    case login(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "无效的请求地址"
        case .noResponse: return "无响应"
        case .http(let code, let body): return "HTTP \(code): \(String(body.prefix(200)))"
        case .network(let e): return "网络错误: \(e.localizedDescription)"
        case .login(let m): return "登录失败: \(m)"
        }
    }
}
