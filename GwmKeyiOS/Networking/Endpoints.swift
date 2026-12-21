import Foundation

/// 云端端点 —— 全部从 APK 反编译还原
enum Endpoints {
    // 网关 / 车辆 API（从 classes.dex、classes22.dex 提取）
    static let gatewayBase   = "https://gw-app-gateway.gwmapp-h.com"
    static let gappBase      = "https://gapp-api.gwmapp-h.com"   // 登录、token、车辆列表（gappPost）
    static let carAPIBase    = "https://car-api.gwmapp-h.com"
    static let appAPIBase    = "https://gw-app-gateway.gwmapp-h.com/app-api"
    static let cloudBase     = "https://apgdm.gwmcloudcn.com"

    // 登录链路
    static let sendSms       = "/api-guser/v5/user/login-sms/send"
    static let smsLogin      = "/api-guser/v5/user/sms-login"
    static let ssoLogin      = "/app-api/api/v1.0/userAuth/loginSSOAccount"
    static let tokenSubmit   = "/api-guser/v1/token/submit"

    // 车辆 / 车况 / 远控
    static let queryVehicles = "/gcar/v1/app/android/vehicle/query-vehicle-list"
    static let lastStatus    = "/app-api/api/v3.0/vehicle/getLastStatus"
    static let lastStatusAlt = "/mabdm/app-bff-vehicle/app-api/api/v2.0/vehicle/getLastStatus"
    static let remoteCtrl    = "/app-api/api/v3.0/vehicle/remote-ctrl/timely"
    static let genToken      = "/app-api/api/v3.0/vehicle/security/generate-token"

    // 签名鉴权常量（从 APK 提取）
    static let btAppKey      = "7863128529"
    static let appId         = "GWM-APP-ANDROID-1100018"
    static let appIdGw       = "097a7099af30d960"            // SSO 登录头 appId（APP_ID_GW）
    static let deviceId      = "81a79612dcf2453b9643da8c31cb2a7d"
    static let noteId        = "145765423214576567716671"
    static let userAgent     = "okhttp/4.2.2"                // LoginApi.gappPost / SSO 实测值（反编译确认）
}

/// 请求签名协议 —— 可插拔。
/// 安卓端真正的签名在 libingeek-security-engine.so  +  GwmCrypto/SecToken 里，
/// 单靠字符串无法精确还原，所以这里抽象成协议：
///   - 默认实现 DefaultBTSigner 用提取到的常量做一份"尽力而为"的还原；
///   - 一旦拿到开源项目源码 / 抓包样例，替换一个实现即可，无需改动网络层。
protocol BTSigning {
    func headers(for method: String, path: String, body: String?, token: String?) -> [String: String]
}
