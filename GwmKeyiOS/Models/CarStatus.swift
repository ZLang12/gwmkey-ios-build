import Foundation

/// 车况快照 —— 逐行对齐 APK `com/doubao/gwmkey/CarStatus.java` 的 Snapshot / fill / findInfo / findLatLng。
///
/// 云控版主控界面的车牌、定位、续航、里程、四轮胎压全部来自这里（登录后 getLastStatus 真实返回），
/// 云端没给某字段时 UI 才显示 "--"/占位，不会写死：
///   里程  mileage
///   续航  firstNum(preMileage, vehFuelTotDistance, hevRemainMileage, remainViceMileage, batteryPreMileage)
///   电量  remainElectricPercent / powerBatteryPercent（<=1 视为比例，自动 ×100）
///   油量  remainOil / 61
///   胎压  tirePress.{lf,rf,lb,rb}TirePressVal 或 tirePress[] 的 tirePressVal/pressVal/val/pressure（>10 自动 /100 → bar）
///   引擎  engineSts = ON/OFF，power = 下电
///   坐标  递归找 longitude/lng/lon 与 latitude/lat（LocResolver 逆地理用）
struct CarStatus {
    var locked: Bool?
    var windowLeftFront: Int?
    var windowLeftBack: Int?
    var windowRightFront: Int?
    var windowRightBack: Int?
    var sunroof: Int?
    var trunkOpen: Bool?
    var engineOn: Bool?
    var lightOn: Bool?
    var horn: Bool?
    var batteryVoltage: Double?
    var charging: Bool?
    var clock: String?
    var lastUpdate: String?

    // 主控界面展示字段（真实数据）
    var remainingRange: Double?      // 续航 km
    var odometer: Double?            // 总里程 km
    var tireFL: Double?              // 左前胎压 bar
    var tireFR: Double?
    var tireRL: Double?
    var tireRR: Double?
    var rangePercent: Double?        // 电量百分比 0...1
    var fuelPercent: Double?         // 油量 0...1
    var latitude: Double?
    var longitude: Double?
    var location: String?            // 逆地理结果 / 云端位置名
    var plateNo: String?

    /// 递归定位 vehicleStatusInfo（对齐 CarStatus.findInfo）
    static func findInfo(_ obj: Any?, depth: Int = 0) -> [String: Any]? {
        guard depth <= 6 else { return nil }
        if let d = obj as? [String: Any] {
            if let info = d["vehicleStatusInfo"] as? [String: Any] { return info }
            if d["mileage"] != nil || d["vehFuelTotDistance"] != nil || d["tirePress"] != nil { return d }
            for (_, v) in d { if let r = findInfo(v, depth: depth + 1) { return r } }
            return nil
        }
        if let s = obj as? String, s.hasPrefix("{") || s.hasPrefix("["),
           let data = s.data(using: .utf8),
           let o = try? JSONSerialization.jsonObject(with: data) {
            return findInfo(o, depth: depth + 1)
        }
        if let a = obj as? [Any] {
            for v in a { if let r = findInfo(v, depth: depth + 1) { return r } }
        }
        return nil
    }

    /// 对齐 CarStatus.findLatLng：递归找经纬度，返回 (lat, lng)
    static func findLatLng(_ obj: Any?, depth: Int = 0) -> (Double, Double)? {
        guard depth <= 4, let d = obj as? [String: Any] else { return nil }
        let lng = coord(d, ["longitude", "lng", "lon"])
        let lat = coord(d, ["latitude", "lat"])
        if let a = lng, let b = lat, abs(a) <= 180, abs(b) <= 90, abs(a) > 0.01 || abs(b) > 0.01 {
            return (b, a)
        }
        for (_, v) in d where v is [String: Any] {
            if let r = findLatLng(v, depth: depth + 1) { return r }
        }
        return nil
    }

    /// 递归在任意嵌套层找车牌字符串（车牌常在 vehicleInfo / vehicle 子对象里）
    static func findStringRecursive(_ obj: Any?, keys: [String], depth: Int = 0) -> String? {
        guard depth <= 6 else { return nil }
        if let d = obj as? [String: Any] {
            for k in keys {
                if let v = d[k] as? String, !v.isEmpty { return v }
            }
            for (_, v) in d { if let r = findStringRecursive(v, keys: keys, depth: depth + 1) { return r } }
        } else if let a = obj as? [Any] {
            for v in a { if let r = findStringRecursive(v, keys: keys, depth: depth + 1) { return r } }
        } else if let s = obj as? String, s.hasPrefix("{"),
                  let data = s.data(using: .utf8),
                  let o = try? JSONSerialization.jsonObject(with: data) {
            return findStringRecursive(o, keys: keys, depth: depth + 1)
        }
        return nil
    }

    private static func coord(_ d: [String: Any], _ keys: [String]) -> Double? {
        for k in keys { if let v = cleanDouble(d[k]) { return v } }
        return nil
    }

    /// 对齐 CarStatus.cleanDouble：数字/数字字符串/含数字的字符串
    static func cleanDouble(_ v: Any?) -> Double? {
        guard let v else { return nil }
        if let x = v as? Double, !x.isNaN { return x }
        if let x = v as? Int { return Double(x) }
        if let x = v as? NSNumber, !x.doubleValue.isNaN { return x.doubleValue }
        if let s = v as? String {
            let t = s.filter { "0123456789.-".contains($0) }
            if let x = Double(t) { return x }
        }
        return nil
    }

    /// 宽松解析：优先 findInfo 命中的 vehicleStatusInfo，其次外层（车牌/位置常在车辆信息里）
    static func parse(_ json: [String: Any]) -> CarStatus {
        let info = findInfo(json["data"] ?? json) ?? findInfo(json) ?? json
        var st = CarStatus()
        func pick(_ keys: [String]) -> Any? {
            for k in keys {
                if let v = info[k] { return v }
                if let v = json[k] { return v }
                if let d = json["data"] as? [String: Any], let v = d[k] { return v }
            }
            return nil
        }
        func d(_ keys: [String]) -> Double? {
            for k in keys { if let v = cleanDouble(info[k]) { return v } }
            for k in keys { if let v = cleanDouble(pick([k])) { return v } }
            return nil
        }
        func b(_ keys: [String]) -> Bool? {
            guard let v = pick(keys) else { return nil }
            if let x = v as? Bool { return x }
            if let x = v as? Int { return x != 0 }
            if let s = v as? String {
                let u = s.uppercased()
                if u == "ON" || u == "1" || u == "TRUE" { return true }
                if u == "OFF" || u == "0" || u == "FALSE" { return false }
            }
            return nil
        }
        func i(_ keys: [String]) -> Int? { d(keys).map { Int($0) } }
        func s(_ keys: [String]) -> String? { pick(keys) as? String }

        st.locked = b(["locked", "doorLockStatus", "lock"])
        st.windowLeftFront = i(["leftFront", "windowLeftFront"])
        st.windowLeftBack = i(["leftBack", "windowLeftBack"])
        st.windowRightFront = i(["rightFront", "windowRightFront"])
        st.windowRightBack = i(["rightBack", "windowRightBack"])
        st.sunroof = i(["sunroof", "roof"])
        st.trunkOpen = b(["trunk", "trunkOpen", "backDoor"])
        st.engineOn = b(["engineSts", "engineOn", "engine"])
        st.lightOn = b(["light", "lightOn"])
        st.horn = b(["horn"])
        st.batteryVoltage = d(["battery", "batteryVoltage"])
        st.charging = b(["charging"])
        st.clock = s(["clock"])
        st.lastUpdate = s(["updateTime", "lastUpdate"])

        // firstNum：按 APK 的固定顺序取第一个有效续航字段
        st.remainingRange = d(["preMileage", "vehFuelTotDistance", "hevRemainMileage",
                               "remainViceMileage", "batteryPreMileage"])
        st.odometer = d(["mileage", "odometer", "totalMileage", "totalKm", "drivenKm"])

        // pctInt：<=1 视为比例（×100），再折算成 0...1
        if let p = d(["remainElectricPercent", "powerBatteryPercent"]) {
            let pct = p <= 1 ? p * 100 : p
            st.rangePercent = min(max(pct / 100.0, 0), 1)
        }
        // fuelPct = remainOil / 61（APK 常量）
        if let oil = d(["remainOil"]) {
            st.fuelPercent = min(max(oil / 61.0, 0), 1)
        }

        // tirePress 对象 / 数组（bar()：>10 自动 /100）
        if let tp = info["tirePress"] as? [String: Any] {
            st.tireFL = bar(tp["lfTirePressVal"])
            st.tireFR = bar(tp["rfTirePressVal"])
            st.tireRL = bar(tp["lbTirePressVal"])
            st.tireRR = bar(tp["rbTirePressVal"])
        } else if let arr = info["tirePress"] as? [Any] {
            let vals = arr.prefix(4).map { o -> Double? in
                if let d = o as? [String: Any] {
                    for k in ["tirePressVal", "pressVal", "val", "pressure"] {
                        if let v = bar(d[k]) { return v }
                    }
                    return nil
                }
                return bar(o)
            }
            if vals.count > 0 { st.tireFL = vals[0] }
            if vals.count > 1 { st.tireFR = vals[1] }
            if vals.count > 2 { st.tireRL = vals[2] }
            if vals.count > 3 { st.tireRR = vals[3] }
        }
        // 兼容平铺命名
        if st.tireFL == nil { st.tireFL = d(["tireFL", "leftFrontTire", "tirePressureLF", "frontLeftTire"]) }
        if st.tireFR == nil { st.tireFR = d(["tireFR", "rightFrontTire", "tirePressureRF", "frontRightTire"]) }
        if st.tireRL == nil { st.tireRL = d(["tireRL", "leftRearTire", "tirePressureLR", "rearLeftTire"]) }
        if st.tireRR == nil { st.tireRR = d(["tireRR", "rightRearTire", "tirePressureRR", "rearRightTire"]) }

        if let c = findLatLng(json["data"] ?? json) ?? findLatLng(json) {
            st.latitude = c.0
            st.longitude = c.1
        }
        st.location = s(["location", "locationName", "address", "positionName", "poiName"])
        // 车牌字段各版本命名不一，APK 侧对应 prof("carPlate")；补 licenseNumber 等真实字段
        st.plateNo = s(["licenseNumber", "plateNo", "plateNumber", "licensePlate",
                        "vehiclePlate", "carPlate", "carNo", "plate", "licenseNum"])
            ?? findStringRecursive(json, keys: ["licenseNumber", "carPlate", "plateNo", "plateNumber", "licensePlate"])
        return st
    }

    /// 对齐 CarStatus.bar()
    private static func bar(_ v: Any?) -> Double? {
        guard var x = cleanDouble(v), x >= 0 else { return nil }
        if x > 10 { x /= 100.0 }
        return x
    }

    func with(plateNo: String? = nil, location: String? = nil) -> CarStatus {
        var s = self
        if let plateNo { s.plateNo = plateNo }
        if let location { s.location = location }
        return s
    }

    var hasRealData: Bool {
        remainingRange != nil || odometer != nil
        || tireFL != nil || tireFR != nil || tireRL != nil || tireRR != nil
    }

    var windowSummary: String {
        [windowLeftFront, windowLeftBack, windowRightFront, windowRightBack]
            .map { $0.map { "\($0)" } ?? "-" }.joined(separator: " / ")
    }

    /// 续航进度条占比：优先云端电量/油量百分比，否则按 500km 满量程折算
    var rangeRatio: Double {
        if let p = rangePercent ?? fuelPercent { return min(max(p, 0), 1) }
        guard let r = remainingRange else { return 0 }
        return min(max(r / 500.0, 0), 1)
    }
}
