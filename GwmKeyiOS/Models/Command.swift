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

    /// 请求体；车窗类指令按安卓端四门位置格式下发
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
