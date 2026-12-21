import Foundation

/// 车辆基本信息 —— 对应安卓端 `query-vehicle-list` 返回的车辆对象
struct Vehicle: Codable, Identifiable, Hashable {
    var id: String { vin }
    let vin: String
    let modelCode: String?
    let modelName: String?
    let color: String?
    let colorName: String?
    let beanId: String?
    let isDefault: Bool?
    // 主控界面展示字段（云端不一定返回，缺失时 UI 显示占位）
    let plateNo: String?
    let location: String?

    enum CodingKeys: String, CodingKey {
        case vin
        case modelCode = "vehicleModelCode"
        case modelName = "vehicleName"
        case color
        case colorName
        case beanId
        case isDefault
        case plateNo, location
    }

    /// 从任意 JSON 容错解析：云端字段命名在不同版本间有差异，这里做宽松映射
    static func parse(_ dict: [String: Any]) -> Vehicle {
        func s(_ keys: [String]) -> String? {
            for k in keys { if let v = dict[k] as? String { return v } }
            return nil
        }
        // 车牌/车型可能在嵌套对象里（如 vehicleInfo / vehicle / data），递归兜底
        func deep(_ keys: [String], _ obj: Any?, _ depth: Int) -> String? {
            guard depth <= 6 else { return nil }
            if let d = obj as? [String: Any] {
                for k in keys { if let v = d[k] as? String, !v.isEmpty { return v } }
                for (_, v) in d { if let r = deep(keys, v, depth + 1) { return r } }
            } else if let a = obj as? [Any] {
                for v in a { if let r = deep(keys, v, depth + 1) { return r } }
            } else if let str = obj as? String, str.hasPrefix("{"),
                      let data = str.data(using: .utf8),
                      let o = try? JSONSerialization.jsonObject(with: data) {
                return deep(keys, o, depth + 1)
            }
            return nil
        }
        let plateKeys = ["licenseNumber", "carPlate", "plateNo", "plateNumber", "licensePlate", "vehiclePlate", "carNo", "plate"]
        return Vehicle(
            // 对齐 APK LoginApi：车牌字段是 licenseNumber，车型是 commonModelName/showBrandName/brandName
            vin: s(["vin", "vinCode"]) ?? deep(["vin", "vinCode"], dict, 0) ?? "",
            modelCode: s(["vehicleModelCode", "modelCode", "vehicleModel"]),
            modelName: s(["commonModelName", "showBrandName", "brandName", "vehicleName", "modelName", "vehicleAlias"])
                ?? deep(["commonModelName", "showBrandName", "brandName", "vehicleName"], dict, 0),
            color: s(["color", "bodyColor", "vehicleColor"]),
            colorName: s(["colorName", "vehicleColorName"]),
            beanId: s(["beanId"]),
            isDefault: dict["isDefault"] as? Bool ?? dict["defaultVehicle"] as? Bool,
            plateNo: s(plateKeys) ?? deep(plateKeys, dict, 0),
            location: s(["location", "locationName", "address", "positionName", "poiName"])
        )
    }
}
