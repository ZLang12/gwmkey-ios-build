import SwiftUI

/// 主题系统 —— 对应安卓端 ThemeStore/theme.json（21 个色值）
struct Theme {
    let name: String
    let accent: Color
    let bgTop: Color
    let bgBottom: Color
    let card: Color
    let text: Color
    let dark: Bool
    /// 该主题对应的车辆大图（直接取自 APK 的 skin/widget 皮肤素材，均为哈弗大狗 2022 款）
    let hero: String

    static let ocean = Theme(
        name: "冰川蓝", accent: Color(hex: "#0E8BC4"),
        bgTop: Color(hex: "#E8F6FF"), bgBottom: Color(hex: "#FFFFFF"),
        card: Color(hex: "#FFFFFF"), text: Color(hex: "#123244"), dark: false,
        hero: "hero_ocean"
    )
    static let ink = Theme(
        name: "暗夜黑", accent: Color(hex: "#2F80FF"),
        bgTop: Color(hex: "#111A22"), bgBottom: Color(hex: "#101B24"),
        card: Color(hex: "#1B242D"), text: Color(hex: "#E3E8EE"), dark: true,
        hero: "hero_ink"
    )
    static let brutal = Theme(
        name: "粗犷越野", accent: Color(hex: "#E8B93B"),
        bgTop: Color(hex: "#182834"), bgBottom: Color(hex: "#101B24"),
        card: Color(hex: "#22303C"), text: Color(hex: "#E7F0F8"), dark: true,
        hero: "hero_brutal"
    )

    static let all: [Theme] = [.ocean, .ink, .brutal]
}

extension Color {
    init(hex: String) {
        let h = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        var rgb: UInt64 = 0
        Scanner(string: h).scanHexInt64(&rgb)
        let r = Double((rgb >> 16) & 0xff) / 255
        let g = Double((rgb >> 8) & 0xff) / 255
        let b = Double(rgb & 0xff) / 255
        self.init(red: r, green: g, blue: b)
    }
}
