import Foundation

/// 网络层：对齐 APK 还原出的云端链路
/// 登录链路走 LoginApi.gappPost（appSign + G_A 加密）；车辆/车况/远控走 bt-auth-sign。
@MainActor
final class APIClient: ObservableObject {
    static let shared = APIClient()

    var signer: BTSigning = DefaultBTSigner()
    @Published var account: Account = Account()
    @Published var lastError: String = ""
    /// 是否已换取云控令牌（SecToken.ready，30 天免密）
    @Published var securityTokenReady: Bool = SecurityTokenStore.ready
    /// 当前绑定车辆（登录后由车辆列表写入，供 generate-token 的 vin 头使用）
    @Published var boundVin: String = ""
    /// 当前车牌（query-vehicle-list 返回，APK 用 prof("carPlate")）
    @Published var boundPlate: String = ""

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
        SecurityTokenStore.clear()
        securityTokenReady = false
        boundVin = ""
        boundPlate = ""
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

    /// 车况（对齐 CarStatus.fetch → signedGet → gtsp）：
    /// 登录后按 vin 拉取 getLastStatus，主端点失败自动回退 GTSP 备用端点。
    /// 续航 / 里程 / 四轮胎压 / 经纬度 / 车牌 / 位置全部来自云端真实返回。
    func fetchStatus(vin: String) async throws -> CarStatus {
        guard account.isLoggedIn else { throw APIError.notLoggedIn }
        guard vin.count >= 10 else { throw APIError.noVehicle }
        let encoded = vin.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? vin
        let candidates: [(String, String)] = [
            (Endpoints.gatewayBase, GatewayClient.lastStatusPath),
            (Endpoints.cloudBase, GatewayClient.lastStatusGtspPath)
        ]
        var lastMsg = ""
        for (base, path) in candidates {
            do {
                let url = base + path + "?vin=" + encoded
                let h = GatewayClient.authHeaders(method: "GET", path: path,
                                                  suffix: "vin=" + vin, account: account,
                                                  vin: vin, requestfrom: "h5")
                let json = try await rawRequest(method: "GET", url: url, body: nil, headers: h)
                let (ok, msg) = gatewayResult(json)
                if !ok { lastMsg = msg; continue }
                var st = CarStatus.parse(json)
                // 车牌：APK 用 prof("carPlate") 覆盖（车辆列表里带过来的）
                if st.plateNo == nil, !boundPlate.isEmpty { st = st.with(plateNo: boundPlate) }
                // 位置：APK LocResolver 用云端经纬度做逆地理，iOS 用 CLGeocoder
                if let lat = st.latitude, let lng = st.longitude, st.location == nil {
                    if let name = try? await LocationService.reverse(lat: lat, lng: lng) {
                        st = st.with(location: name)
                    }
                }
                if st.hasRealData { return st }
                lastMsg = "无 vehicleStatusInfo（\(msg)）"
            } catch { lastMsg = error.localizedDescription }
        }
        throw APIError.status(lastMsg.isEmpty ? "车况接口无返回" : lastMsg)
    }

    /// 远控指令（对齐 CloudCtrl.doSend）：
    /// 带 securityToken；返回 551120/551021/551014/308026/550001 时抛 securityPasswordRequired，
    /// 上层弹「车控密码」换取令牌后自动重试（对齐 WatchActivity.askSecurityPwd / autoRetried）。
    func send(_ command: Command, to vin: String) async throws -> Bool {
        guard account.isLoggedIn else { throw APIError.notLoggedIn }
        guard vin.count >= 10 else { throw APIError.noVehicle }
        let overrides: [String?] = command == .openWindow
            ? command.openWindowFallbacks.map { Optional($0) } : [nil]
        var lastMsg = ""
        for override in overrides {
            let body = command.cloudJSON(vin: vin, cmdBodyOverride: override)
            var h = GatewayClient.authHeaders(method: "POST", path: GatewayClient.remoteCtrlPath,
                                              suffix: "json=" + body, account: account, vin: vin)
            h["securityToken"] = SecurityTokenStore.token
            let json = try await rawRequest(method: "POST",
                                            url: Endpoints.gatewayBase + GatewayClient.remoteCtrlPath,
                                            body: body, headers: h)
            let (ok, msg) = gatewayResult(json)
            if ok { return true }
            if GatewayClient.needsSecurityPassword(msg) { throw APIError.securityPasswordRequired }
            lastMsg = msg
            if !msg.contains("551101") { break }   // 仅参数不支持时换下一组
        }
        throw APIError.remote(lastMsg.isEmpty ? "指令下发失败" : lastMsg)
    }

    /// 车控密码换云控令牌（对齐 SecToken.request：native 不可用 → 逐个尝试 8 种 Java AES 变体）
    /// 成功后令牌存 30 天，之后远控免密（对齐 LIFE_MS=2592000000 / expireTime=2592000）。
    func exchangeSecurityToken(password: String) async throws {
        guard account.isLoggedIn else { throw APIError.notLoggedIn }
        guard !password.isEmpty else { throw APIError.securityToken("密码不能为空") }
        var lastMsg = "未尝试"
        for variant in GatewayClient.variants {
            guard let enc = GatewayClient.variantEncrypt(password: password, variant: variant),
                  !enc.isEmpty else { continue }
            let body = "{\"eventType\":1,\"expireTime\":2592000,\"securityPwd\":\"\(enc)\",\"version\":1}"
            let h = GatewayClient.authHeaders(method: "POST", path: GatewayClient.genTokenPath,
                                              suffix: "json=" + body, account: account, vin: boundVin)
            let json: [String: Any]
            do {
                json = try await rawRequest(method: "POST",
                                            url: Endpoints.gatewayBase + GatewayClient.genTokenPath,
                                            body: body, headers: h)
            } catch { throw APIError.securityToken("[\(variant)] \(error.localizedDescription)") }
            let (ok, msg) = gatewayResult(json)
            if ok {
                let token = gatewayData(json)
                if token.count >= 8 {
                    SecurityTokenStore.save(token)
                    securityTokenReady = true
                    return
                }
                lastMsg = "返回无令牌（\(msg)）"
                continue
            }
            lastMsg = "[\(variant)] \(msg)"
            if !msg.contains("格式") { throw APIError.securityToken(lastMsg) }
        }
        throw APIError.securityToken(lastMsg)
    }

    /// 网关业务码判定：code = 000000 / 0 视为成功
    private func gatewayResult(_ json: [String: Any]) -> (Bool, String) {
        let code: String
        if let c = json["code"] as? String { code = c }
        else if let c = json["code"] as? Int { code = String(c) }
        else { code = "000000" }
        if code == "000000" || code == "0" { return (true, "指令已提交") }
        let desc = json["description"] as? String ?? json["message"] as? String ?? ""
        return (false, "code \(code) \(desc)".trimmingCharacters(in: .whitespaces))
    }

    /// generate-token 的成功响应把令牌放在 data（字符串或对象）
    private func gatewayData(_ json: [String: Any]) -> String {
        if let s = json["data"] as? String { return s }
        if let d = json["data"] as? [String: Any] {
            for k in ["securityToken", "token", "tokenId"] {
                if let s = d[k] as? String { return s }
            }
            return String(describing: d)
        }
        return json["securityToken"] as? String ?? ""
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
    case notLoggedIn
    case noVehicle
    case status(String)
    case remote(String)
    case securityToken(String)
    /// 云端返回 551120/551021/551014/308026/550001：需要车控密码换令牌
    case securityPasswordRequired

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "无效的请求地址"
        case .noResponse: return "无响应"
        case .http(let code, let body): return "HTTP \(code): \(String(body.prefix(200)))"
        case .network(let e): return "网络错误: \(e.localizedDescription)"
        case .login(let m): return "登录失败: \(m)"
        case .notLoggedIn: return "请先在设置里登录"
        case .noVehicle: return "未绑定车辆"
        case .status(let m): return "车况获取失败: \(m)"
        case .remote(let m): return m
        case .securityToken(let m): return "换取令牌失败: \(m)"
        case .securityPasswordRequired: return "需要车控密码验证"
        }
    }
}
