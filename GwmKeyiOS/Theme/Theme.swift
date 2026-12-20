import SwiftUI

/// 主题系统 —— 对应安卓端 ThemeStore/theme.json（21 个色值）
///
/// 主控界面按 WatchMain.java 的精确常量自绘（见 CarControlView.Ink / Metrics）。
/// 本类型只在暗色主题下对精确色板做覆盖：背景、卡片、文字与强调色；
/// 默认「冰川蓝」完全使用 APK 原版色值。
struct Theme {
    let name: String
    let accent: Color
    let bgTop: Color
    let bgBottom: Color
    let card: Color
    let text: Color
    let dark: Bool

    static let ocean = Theme(
        name: "冰川蓝", accent: Color(hex: "#0E8BC4"),
        bgTop: Color(hex: "#E8F6FF"), bgBottom: Color(hex: "#FFFFFF"),
        card: Color(hex: "#FFFFFF"), text: Color(hex: "#123244"), dark: false
    )
    static let ink = Theme(
        name: "暗夜黑", accent: Color(hex: "#2F80FF"),
        bgTop: Color(hex: "#111A22"), bgBottom: Color(hex: "#101B24"),
        card: Color(hex: "#1B242D"), text: Color(hex: "#E3E8EE"), dark: true
    )
    static let brutal = Theme(
        name: "粗犷越野", accent: Color(hex: "#E8B93B"),
        bgTop: Color(hex: "#182834"), bgBottom: Color(hex: "#101B24"),
        card: Color(hex: "#22303C"), text: Color(hex: "#E7F0F8"), dark: true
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
