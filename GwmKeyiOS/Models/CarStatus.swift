import Foundation

/// 车况快照 —— 对应云端 `getLastStatus` 返回的 `vehicleStatusInfo`
/// 字段名对齐安卓端 CarStatus.Snapshot / CarStatus.java
/// 另含一组"展示字段"（续航 / 里程 / 胎压 / 位置 / 车牌），
/// 用于复刻安卓主控界面；云端返回里若有同义字段会自动填入，没有则由 UI 显示占位符。
struct CarStatus: Codable {
    let locked: Bool?
    let windowLeftFront: Int?
    let windowLeftBack: Int?
    let windowRightFront: Int?
    let windowRightBack: Int?
    let sunroof: Int?
    let trunkOpen: Bool?
    let engineOn: Bool?
    let lightOn: Bool?
    let horn: Bool?
    let batteryVoltage: Double?
    let charging: Bool?
    let clock: String?
    let lastUpdate: String?

    // 主控界面展示字段
    let remainingRange: Double?      // 续航 km
    let odometer: Double?            // 总里程 km
    let tireFL: Double?              // 左前胎压
    let tireFR: Double?              // 右前胎压
    let tireRL: Double?              // 左后胎压
    let tireRR: Double?              // 右后胎压
    let location: String?            // 位置名称
    let plateNo: String?             // 车牌

    enum CodingKeys: String, CodingKey {
        case locked
        case windowLeftFront = "leftFront"
        case windowLeftBack = "leftBack"
        case windowRightFront = "rightFront"
        case windowRightBack = "rightBack"
        case sunroof
        case trunkOpen = "trunk"
        case engineOn = "engineSts"
        case lightOn = "light"
        case horn
        case batteryVoltage = "battery"
        case charging
        case clock
        case lastUpdate = "updateTime"
        case remainingRange, odometer, tireFL, tireFR, tireRL, tireRR, location, plateNo
    }

    /// 宽松解析：从云端嵌套的 vehicleStatusInfo 中取值
    static func parse(_ json: [String: Any]) -> CarStatus {
        var src = json
        var outer = json
        if let info = json["vehicleStatusInfo"] as? [String: Any] { src = info }
        if let data = json["data"] as? [String: Any] {
            outer = data
            src = data["vehicleStatusInfo"] as? [String: Any] ?? data
        }
        // 展示字段可能挂在外层（车辆信息）而非 vehicleStatusInfo 里，两处都找
        func pick(_ keys: [String]) -> Any? {
            for k in keys {
                if let v = src[k] { return v }
                if let v = outer[k] { return v }
                if let v = json[k] { return v }
                if let d = src["vehicleStatusInfo"] as? [String: Any], let v = d[k] { return v }
            }
            return nil
        }
        func i(_ keys: [String]) -> Int? {
            if let v = pick(keys) {
                if let x = v as? Int { return x }
                if let x = v as? Double { return Int(x) }
                if let x = v as? String { return Int(x) }
            }
            return nil
        }
        func b(_ keys: [String]) -> Bool? {
            if let v = pick(keys) {
                if let x = v as? Bool { return x }
                if let x = v as? Int { return x != 0 }
                if let x = v as? String { return x == "1" || x.lowercased() == "true" }
            }
            return nil
        }
        func d(_ keys: [String]) -> Double? {
            if let v = pick(keys) {
                if let x = v as? Double { return x }
                if let x = v as? Int { return Double(x) }
                if let x = v as? String { return Double(x.filter { "0123456789.".contains($0) }) }
            }
            return nil
        }
        func s(_ keys: [String]) -> String? {
            if let v = pick(keys), let x = v as? String { return x }
            return nil
        }
        return CarStatus(
            locked: b(["locked", "doorLockStatus", "lock"]),
            windowLeftFront: i(["leftFront", "windowLeftFront"]),
            windowLeftBack: i(["leftBack", "windowLeftBack"]),
            windowRightFront: i(["rightFront", "windowRightFront"]),
            windowRightBack: i(["rightBack", "windowRightBack"]),
            sunroof: i(["sunroof", "roof"]),
            trunkOpen: b(["trunk", "trunkOpen", "backDoor"]),
            engineOn: b(["engineSts", "engineOn", "engine"]),
            lightOn: b(["light", "lightOn"]),
            horn: b(["horn"]),
            batteryVoltage: d(["battery", "batteryVoltage"]),
            charging: b(["charging"]),
            clock: s(["clock"]),
            lastUpdate: s(["updateTime", "lastUpdate"]),
            remainingRange: d(["remainingRange", "remainMileage", "enduranceMileage",
                               "remainKm", "surplusMileage", "fuelRange", "range"]),
            odometer: d(["odometer", "totalMileage", "mileage", "totalKm", "drivenKm"]),
            tireFL: d(["tireFL", "leftFrontTire", "tirePressureLF", "frontLeftTire"]),
            tireFR: d(["tireFR", "rightFrontTire", "tirePressureRF", "frontRightTire"]),
            tireRL: d(["tireRL", "leftRearTire", "tirePressureLR", "rearLeftTire"]),
            tireRR: d(["tireRR", "rightRearTire", "tirePressureRR", "rearRightTire"]),
            location: s(["location", "locationName", "address", "positionName", "poiName"]),
            plateNo: s(["plateNo", "plateNumber", "licensePlate", "vehiclePlate", "carNo"])
        )
    }

    var windowSummary: String {
        let w = [windowLeftFront, windowLeftBack, windowRightFront, windowRightBack]
        return w.map { $0.map { "\($0)" } ?? "-" }.joined(separator: " / ")
    }

    /// 续航进度条占比（按 500km 满量程折算，仅用于视觉呈现）
    var rangeRatio: Double {
        guard let r = remainingRange else { return 0 }
        return min(max(r / 500.0, 0), 1)
    }
}
