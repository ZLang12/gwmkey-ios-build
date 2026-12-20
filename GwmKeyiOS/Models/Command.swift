import Foundation

/// 远控指令 —— 对应安卓端 CmdServer / CloudCtrl 的指令码
enum Command: String, CaseIterable, Identifiable {
    case lock        = "lock"
    case unlock      = "unlock"
    case openWindow  = "openWindow"
    case closeWindow = "closeWindow"
    case openTrunk   = "openTrunk"
    case whistle     = "horn"
    case light       = "light"
    case openSunroof = "openSunroof"
    case closeSunroof = "closeSunroof"
    case acOn        = "airConditionerStart"
    case acOff       = "airConditionerStop"
    case engineOn    = "engineStart"
    case engineOff   = "engineStop"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .lock: return "锁车"
        case .unlock: return "解锁"
        case .openWindow: return "开车窗"
        case .closeWindow: return "关车窗"
        case .openTrunk: return "开后备箱"
        case .whistle: return "鸣笛"
        case .light: return "闪灯"
        case .openSunroof: return "开天窗"
        case .closeSunroof: return "关天窗"
        case .acOn: return "开空调"
        case .acOff: return "关空调"
        case .engineOn: return "启动发动机"
        case .engineOff: return "熄火"
        }
    }

    var symbol: String {
        switch self {
        case .lock: return "lock.fill"
        case .unlock: return "lock.open.fill"
        case .openWindow: return "rectangle.inset.filled"
        case .closeWindow: return "rectangle"
        case .openTrunk: return "trunk.open"
        case .whistle: return "speaker.wave.2.fill"
        case .light: return "lightbulb.fill"
        case .openSunroof: return "square.on.square"
        case .closeSunroof: return "square"
        case .acOn: return "snowflake"
        case .acOff: return "snowflake.circle"
        case .engineOn: return "engine"
        case .engineOff: return "engine.circle"
        }
    }

    var isDestructive: Bool {
        switch self {
        case .engineOn, .engineOff, .openTrunk: return true
        default: return false
        }
    }

    /// 下发给云端的操作码（与指令码一致，远端按 operation 字段识别）
    var operationCode: String { rawValue }

    /// `CloudCtrl.java` 里明确出现的 controlType；其余为同类命名推断，抓包可校准
    var controlType: String {
        switch self {
        case .engineOn:    return "ENGINE_START"
        case .engineOff:   return "ENGINE_STOP"
        case .acOn:        return "AIR_CONDITIONER_START"
        case .acOff:       return "AIR_CONDITIONER_STOP"
        case .openWindow:  return "OPEN_WINDOW"
        case .closeWindow: return "CLOSE_WINDOW"
        case .openTrunk:   return "OPEN_TRUNK"
        case .lock:        return "LOCK"
        case .unlock:      return "UNLOCK"
        case .whistle:     return "WHISTLE"
        case .light:       return "FLASH_LIGHT"
        case .openSunroof: return "OPEN_SUNROOF"
        case .closeSunroof:return "CLOSE_SUNROOF"
        }
    }

    /// `CloudCtrl.doSend` 的 commands[].cmdBody
    var cmdBody: [String: Any] {
        switch self {
        case .engineOn:     return ["operationTime": 900]
        case .openWindow:   return ["isSelect": true, "leftFront": 4, "leftBack": 4,
                                    "rightFront": 4, "rightBack": 4]
        case .closeWindow:  return ["leftFront": 0, "leftBack": 0, "rightFront": 0, "rightBack": 0]
        default:            return [:]
        }
    }

    /// OPEN_WINDOW 参数不被支持（551101）时 CloudCtrl.openWindow 依次重试的三组参数
    var openWindowFallbacks: [String] {
        ["{\"leftFront\":4,\"rightBack\":4}",
         "{\"leftFront\":4,\"leftBack\":4,\"rightFront\":4,\"rightBack\":4}",
         "{\"isSelect\":true,\"leftFront\":4,\"leftBack\":4,\"rightFront\":4,\"rightBack\":4}"]
    }

    /// cmdBody 的 JSON 串：顺序必须与 CloudCtrl.doSend 的 JSONObject 一致，
    /// 因为 bt-auth-sign 把整个 body 拼进签名串。
    var cmdBodyJSON: String {
        switch self {
        case .engineOn:    return "{\"operationTime\":900}"
        case .openWindow:  return "{\"isSelect\":true,\"leftFront\":4,\"leftBack\":4,\"rightFront\":4,\"rightBack\":4}"
        case .closeWindow: return "{\"leftFront\":0,\"leftBack\":0,\"rightFront\":0,\"rightBack\":0}"
        default:           return "{}"
        }
    }

    /// 对齐 CloudCtrl.doSend 的完整请求体（固定字段顺序，供签名使用）
    func cloudJSON(vin: String, cmdBodyOverride: String? = nil) -> String {
        "{\"vin\":\"\(vin)\",\"seqNo\":\"\(GatewayClient.seqNo())\",\"sendType\":0,"
        + "\"commands\":[{\"controlType\":\"\(controlType)\",\"cmdBody\":\(cmdBodyOverride ?? cmdBodyJSON)}]}"
    }

    /// 旧版 operation 请求体保留（兼容 / 诊断用），确保原有接口不丢
    func requestBody(vin: String) -> [String: Any] {
        var body: [String: Any] = [
            "vin": vin,
            "operation": operationCode,
            "operationTime": 900
        ]
        switch self {
        case .openWindow:
            body["window"] = ["isSelect": true, "leftFront": 4, "leftBack": 4, "rightFront": 4, "rightBack": 4]
        case .closeWindow:
            body["window"] = ["leftFront": 0, "leftBack": 0, "rightFront": 0, "rightBack": 0]
        case .acOn, .acOff:
            body["vehicleVersion"] = 13
        default:
            break
        }
        return body
    }
}
