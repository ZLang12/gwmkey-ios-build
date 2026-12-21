import SwiftUI
import UIKit

/// 主控界面 —— 逐行对齐 APK `com/doubao/gwmkey/watch/WatchMain.java` 的 Canvas 绘制。
///
/// 原版以 D=480 的逻辑画布自绘（onDraw → drawBg / hero / drawHeader / drawPlateRegion /
/// drawStats / drawWire / drawButtons / drawFooter），坐标、字号、颜色、圆角均为常量；
/// 这里用 GeometryReader 把逻辑坐标按 s = width/480 缩放后绝对定位，
/// 并复刻 onDraw 的富余高度分配 f = max(0, (h-18)-520)、midDy = 0.45f、bottomDy = f。
/// Android drawText 的 y 是基线，SwiftUI .position 是中心，按 baseline - 0.34*size 换算。
struct CarControlView: View {
    @EnvironmentObject var api: APIClient
    let vehicle: Vehicle
    let theme: Theme
    @Binding var showSettings: Bool

    @State private var status: CarStatus?
    @State private var pending: Command?
    @State private var toast = ""
    @State private var showToast = false
    @State private var showMoreCommands = false
    /// 底部控制条分页：对齐 WatchMain.page（0 / 1）
    @State private var page = 0
    /// 第二页按钮组：0 = PAGE1，1 = PAGE1_CLOUD
    @AppStorage("secondPageMode") private var secondPageMode = 0

    // 按钮状态：对齐 WatchMain 的 locked / acOn / engineOn，并按需求扩展「点击即变红」
    @State private var locked = true            // 默认闭锁常亮
    @State private var acOn = false
    @State private var engineOn = false
    @State private var lastAction: String?      // 最近点击的按钮（其余项点击后变红）
    @State private var showPassword = false
    @State private var pendingForPassword: Command?

    // MARK: - 反编译常量（逻辑单位，画布宽 480）

    private enum Ink {
        static let bg          = Color(hex: "#F1F5F8")
        static let clock       = Color(hex: "#1F2A33")
        static let date        = Color(hex: "#76838F")
        static let gear        = Color(hex: "#5B6B7B")
        static let cardTop     = Color.white
        static let cardBottom  = Color(hex: "#E7F0F6")
        static let cardStroke  = Color(hex: "#E2E9EF")
        static let cardGlow    = Color(hex: "#2F7CF6")
        static let glyph       = Color(hex: "#566875")
        static let red         = Color(hex: "#EF5347")
        static let label       = Color(hex: "#626F7B")
        static let number      = Color(hex: "#141C24")
        static let barBg       = Color(hex: "#E7EAEE")
        static let barA        = Color(hex: "#F2645A")
        static let barB        = Color(hex: "#D92D20")
        static let plateStroke = Color(hex: "#D6DDE4")
        static let locIcon     = Color(hex: "#5F6C78")
        static let locText     = Color(hex: "#3E4B57")
        static let wireLine    = Color(hex: "#B7C0C8")
        static let pillStroke  = Color(hex: "#D9DEE4")
        static let tireText    = Color(hex: "#222D37")
        static let dockStroke  = Color(hex: "#E6EAF0")
        static let dotOn       = Color(hex: "#2F7CF6")
        static let dotOff      = Color(hex: "#D7DEE5")
        static let footText    = Color(hex: "#5C6975")
        static let swipeText   = Color(hex: "#84919D")
        static let pillText    = Color(hex: "#6E7B88")    // 未连接时文字/图标色 (i3)
        static let pillEdge    = Color(hex: "#E3E8EE")    // 未连接时描边 (i2)
        static let pillBlue    = Color(hex: "#0A84FF")    // 已连接时填充/描边
    }

    private struct Metrics {
        let s: CGFloat, h: CGFloat, f: CGFloat, midDy: CGFloat, bottomDy: CGFloat
        /// top/bottom 为安全区 inset（状态栏 / home 指示条）。
        /// 背景用全屏 Metrics(top:0,bottom:0) 铺满；内容用带安全区的 Metrics 避开状态栏。
        init(_ size: CGSize, top: CGFloat = 0, bottom: CGFloat = 0) {
            s = size.width / 480
            let usableH = size.height - top - bottom
            h = max(520, usableH / s)
            f = max(0, (h - 18) - 520)
            midDy = 0.45 * f
            bottomDy = f
        }
    }

    private enum TAlign { case left, center, right }

    private struct DockItem: Identifiable {
        let title: String
        let image: String
        var command: Command? = nil
        var isRefresh = false
        var id: String { title }
    }

    /// 对齐 WatchMain.page0Items()：engineOn 时第 3 项由「启动」变「熄火」(stop)。
    /// 空调与启动均为双态开关：command 随当前状态取「开」或「关」，
    /// 对应 CloudCtrl.acStart/acStop 与 engineStart/engineStop，
    /// 再点一次会真的下发 AIR_CONDITIONER_STOP / ENGINE_STOP，而不是只恢复颜色。
    private var page0: [DockItem] {
        [
            .init(title: "解锁", image: "ic_unlock", command: .unlock),
            .init(title: "上锁", image: "ic_lock", command: .lock),
            engineOn ? .init(title: "熄火", image: "ic_power", command: .engineOff)
                     : .init(title: "启动", image: "ic_power", command: .engineOn),
            .init(title: "空调", image: "ic_ac", command: acOn ? .acOff : .acOn),
        ]
    }

    private var page1: [DockItem] {
        secondPageMode == 0
        ? [
            .init(title: "鸣笛", image: "ic_horn", command: .whistle),
            .init(title: "闪灯", image: "ic_light", command: .light),
            .init(title: "关窗", image: "ic_window", command: .closeWindow),
            .init(title: "同步", image: "ic_refresh", isRefresh: true),
        ]
        : [
            // PAGE1_CLOUD 的「启动」保持 APK 标题不变，但同样做双态开关
            .init(title: "启动", image: "ic_power", command: engineOn ? .engineOff : .engineOn),
            .init(title: "空调", image: "ic_ac", command: acOn ? .acOff : .acOn),
            .init(title: "开窗", image: "ic_window", command: .openWindow),
            .init(title: "同步", image: "ic_refresh", isRefresh: true),
        ]
    }

    // MARK: - 视图骨架

    var body: some View {
        GeometryReader { g in
            // 背景用全屏尺寸铺满（含状态栏/home 区），内容用安全区尺寸避开状态栏
            let full = Metrics(g.size)
            let m = Metrics(g.size, top: g.safeAreaInsets.top, bottom: g.safeAreaInsets.bottom)
            let topInset = g.safeAreaInsets.top
            ZStack(alignment: .topLeading) {
                background(m: full)
                ZStack(alignment: .topLeading) {
                    heroCard(m: m)
                    header(m: m)
                    plateRegion(m: m)
                    stats(m: m)
                    wire(m: m)
                    dock(m: m)
                    footer(m: m)

                    if showToast {
                        Text(toast)
                            .font(.system(size: 12 * m.s))
                            .padding(.horizontal, 20 * m.s).padding(.vertical, 10 * m.s)
                            .background(Color.black.opacity(0.8))
                            .foregroundColor(.white)
                            .cornerRadius(20 * m.s)
                            .position(x: 240 * m.s, y: 470 * m.s)
                    }
                }
                .frame(width: 480 * m.s, height: m.h * m.s)
                .offset(y: topInset)
            }
            .contentShape(Rectangle())
            .gesture(swipeGesture(m: m))
        }
        .ignoresSafeArea()
        .navigationTitle("")
        .navigationBarHidden(true)
        // 跟随 vin 变化刷新车况：登录瞬间车辆列表还没返回（vin 为空），
        // 若只在 isLoggedIn 变化时拉一次，车况会永远停在 "--"。车辆列表写入真 vin 后这里会重新触发。
        .task(id: "\(api.account.isLoggedIn)-\(vehicle.vin)") { await refresh() }
        .sheet(isPresented: $showMoreCommands) { moreCommandsSheet }
        .sheet(isPresented: $showPassword) {
            SecurityPasswordView {
                // 对齐 AnonymousClass7：换令牌成功后 600ms 自动重试挂起的指令
                toast = "云控已就绪 · 30 天免密"
                flash()
                let cmd = pendingForPassword
                pendingForPassword = nil
                if let cmd {
                    Task {
                        try? await Task.sleep(nanoseconds: 600_000_000)
                        await run(cmd)
                    }
                }
            }
        }
    }

    /// 复刻 WatchMain.onTouchEvent：底部控制条内横向位移 >26 触发翻页
    private func swipeGesture(m: Metrics) -> some Gesture {
        DragGesture(minimumDistance: 26 * m.s, coordinateSpace: .local)
            .onEnded { v in
                guard v.startLocation.y > (380 + m.bottomDy) * m.s else { return }
                let dx = v.translation.width / m.s
                if dx < -26 && page == 0 { withAnimation { page = 1 } }
                else if dx > 26 && page == 1 { withAnimation { page = 0 } }
            }
    }

    // MARK: - 精确坐标工具

    private func textWidth(_ str: String, size: CGFloat, bold: Bool, m: Metrics) -> CGFloat {
        let font = UIFont.systemFont(ofSize: size * m.s, weight: bold ? .bold : .regular)
        return (str as NSString).size(withAttributes: [.font: font]).width
    }

    /// Android text(canvas, str, x, baseline, size, color, tf, align, spacing)
    private func ctext(_ str: String, x: CGFloat, baseline: CGFloat, size: CGFloat,
                       color: Color, bold: Bool = false, align: TAlign = .left,
                       dy: CGFloat = 0, m: Metrics) -> some View {
        let w = textWidth(str, size: size, bold: bold, m: m)
        let px: CGFloat
        switch align {
        case .left:   px = x * m.s + w / 2
        case .center: px = x * m.s
        case .right:  px = x * m.s - w / 2
        }
        return Text(str)
            .font(.system(size: size * m.s, weight: bold ? .bold : .regular))
            .foregroundColor(color)
            .position(x: px, y: (baseline + dy - 0.34 * size) * m.s)
    }

    /// Android glyph(canvas, name, cx, cy, size, color)：位图按高度 size 等比缩放，中心定位
    private func glyph(_ name: String, x: CGFloat, y: CGFloat, size: CGFloat,
                       color: Color, dy: CGFloat = 0, m: Metrics) -> some View {
        Image(name)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size * m.s, height: size * m.s)
            .foregroundColor(color)
            .position(x: x * m.s, y: (y + dy) * m.s)
    }

    // MARK: - drawBg

    private func background(m: Metrics) -> some View {
        ZStack(alignment: .topLeading) {
            (theme.dark ? theme.bgTop : Ink.bg)
                .frame(width: 480 * m.s, height: m.h * m.s)
            // glow(canvas, 118, 166, 250, 210, #2F7CF6 alpha 24)
            Ellipse()
                .fill(RadialGradient(
                    gradient: Gradient(colors: [Color(hex: "#2F7CF6").opacity(0.094),
                                                Color(hex: "#2F7CF6").opacity(0.052),
                                                Color.clear]),
                    center: .center, startRadius: 0, endRadius: 250 * m.s))
                .frame(width: 500 * m.s, height: 420 * m.s)
                .position(x: 118 * m.s, y: 166 * m.s)
            // glow(canvas, 392, 430, 240, 200, #57B5D0 alpha 20)
            Ellipse()
                .fill(RadialGradient(
                    gradient: Gradient(colors: [Color(hex: "#57B5D0").opacity(0.078),
                                                Color(hex: "#57B5D0").opacity(0.043),
                                                Color.clear]),
                    center: .center, startRadius: 0, endRadius: 240 * m.s))
                .frame(width: 480 * m.s, height: 400 * m.s)
                .position(x: 392 * m.s, y: 430 * m.s)
        }
        .frame(width: 480 * m.s, height: m.h * m.s)
    }

    // MARK: - hero(canvas, 0)

    private func heroCard(m: Metrics) -> some View {
        ZStack(alignment: .topLeading) {
            // r = (28, 74, 452, 214)，圆角 24，白 → #E7F0F6 线性渐变，描边 #E2E9EF 1.2
            RoundedRectangle(cornerRadius: 24 * m.s)
                .fill(LinearGradient(colors: [theme.dark ? theme.card : Ink.cardTop,
                                              theme.dark ? theme.card : Ink.cardBottom],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 24 * m.s)
                    .stroke(Ink.cardStroke, lineWidth: 1.2 * m.s))
                .frame(width: 424 * m.s, height: 140 * m.s)
                .position(x: 240 * m.s, y: 144 * m.s)
            // glow(240, r.bottom-6=208, 215, 42, #2F7CF6 alpha 30..56)
            Ellipse()
                .fill(RadialGradient(
                    gradient: Gradient(colors: [Ink.cardGlow.opacity(0.16), Color.clear]),
                    center: .center, startRadius: 0, endRadius: 215 * m.s))
                .frame(width: 430 * m.s, height: 84 * m.s)
                .position(x: 240 * m.s, y: 208 * m.s)
            // 车模落地阴影 glow(240, 209.3, 120.96, 12, #2A3A4A alpha 38)
            Ellipse()
                .fill(Color(hex: "#2A3A4A").opacity(0.15))
                .frame(width: 242 * m.s, height: 16 * m.s)
                .blur(radius: 5 * m.s)
                .position(x: 240 * m.s, y: 209.3 * m.s)
            // drawBitmap: 252 宽，高 = 400*252/760 = 132.63，translate(114, 146-66.3)
            Image("car_model")
                .resizable()
                .scaledToFit()
                .frame(width: 252 * m.s, height: 132.63 * m.s)
                .position(x: 240 * m.s, y: 146 * m.s)
        }
        .compositingGroup()
        .frame(width: 480 * m.s, height: m.h * m.s)
    }

    // MARK: - drawHeader

    private func header(m: Metrics) -> some View {
        // 蓝牙位改云控在线：已登录「云控在线」，未登录「云控不在线」（对应 refreshMain 的登录态）
        let online = api.account.isLoggedIn
        let statusText = online ? "云控在线" : "云控不在线"
        let tw = textWidth(statusText, size: 15, bold: true, m: m) / m.s
        // r = (46, 19, 71 + measure + 46, 61) → 宽随文字测量变化
        let pillW = 71 + tw
        // header 整体下移，避免大时钟与状态栏系统时间视觉重叠（安全区之上再留呼吸空间）
        let ht: CGFloat = 14
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 21 * m.s)
                .fill(online ? Ink.pillBlue : Color.white)
                .overlay(RoundedRectangle(cornerRadius: 21 * m.s)
                    .stroke(online ? Ink.pillBlue : Ink.pillEdge, lineWidth: 1 * m.s))
                .frame(width: pillW * m.s, height: 42 * m.s)
                .position(x: (46 + pillW / 2) * m.s, y: (40 + ht) * m.s)
            // 原蓝牙图标位 (77,40) 换成云图标
            Image(systemName: "cloud.fill")
                .resizable().scaledToFit()
                .frame(width: 30 * m.s, height: 24 * m.s)
                .foregroundColor(online ? .white : Ink.pillText)
                .position(x: 77 * m.s, y: (40 + ht) * m.s)
            ctext(statusText, x: 101, baseline: 45.4 + ht, size: 15,
                  color: online ? .white : Ink.pillText, bold: true, m: m)

            ctext(clockString(Date()), x: 240, baseline: 42 + ht, size: 33,
                  color: theme.dark ? theme.text : Ink.clock, bold: true, align: .center, m: m)
            ctext(dateString(Date()), x: 240, baseline: 65 + ht, size: 12.5,
                  color: Ink.date, align: .center, m: m)

            Button { showSettings = true } label: {
                Image("ic_settings")
                    .renderingMode(.template)
                    .resizable().scaledToFit()
                    .frame(width: 32 * m.s, height: 32 * m.s)
                    .foregroundColor(Ink.gear)
            }
            .buttonStyle(.plain)
            .frame(width: 48 * m.s, height: 48 * m.s)
            .position(x: 428 * m.s, y: (40 + ht) * m.s)
        }
        .frame(width: 480 * m.s, height: m.h * m.s)
    }

    // MARK: - drawPlateRegion

    private func plateRegion(m: Metrics) -> some View {
        let dy = m.midDy
        let f2 = dy + 24
        let maxScale = min(1.0, max(0.62, (f2 - 2) / 35))
        let f3 = f2 / 2 + 214
        let plate = plateText
        let region = locationText
        let pSize = 22 * maxScale
        let plateW = textWidth(plate, size: pSize, bold: true, m: m) / m.s + 28 * maxScale
        let regionW = textWidth(region, size: pSize, bold: true, m: m) / m.s

        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 7 * maxScale * m.s)
                .fill(Color.white)
                .overlay(RoundedRectangle(cornerRadius: 7 * maxScale * m.s)
                    .stroke(Ink.plateStroke, lineWidth: max(1, 1.1 * maxScale) * m.s))
                .frame(width: plateW * m.s, height: 35 * maxScale * m.s)
                .position(x: (72 + plateW / 2) * m.s, y: f3 * m.s)
            ctext(plate, x: 72 + 14 * maxScale, baseline: f3 + pSize * 0.36,
                  size: pSize, color: Ink.number, bold: true, m: m)

            // text(canvas, fitWidth, BTN_Y=408, ..., Align.RIGHT)
            ctext(region, x: 408, baseline: f3 + pSize * 0.36,
                  size: pSize, color: theme.dark ? theme.text : Ink.locText,
                  bold: true, align: .right, m: m)
            glyph("ic_location",
                  x: 408 - regionW - 8 * maxScale - 12 * maxScale,
                  y: f3, size: 24 * maxScale,
                  color: theme.dark ? theme.text.opacity(0.7) : Ink.locIcon, m: m)
        }
        .frame(width: 480 * m.s, height: m.h * m.s)
    }

    // MARK: - drawStats

    private func stats(m: Metrics) -> some View {
        let dy = m.midDy
        let range = rangeText
        let odo = odometerText
        let rangeW = textWidth(range, size: 58, bold: true, m: m) / m.s
        let odoW = textWidth(odo, size: 31, bold: true, m: m) / m.s
        let ratio = min(1, max(0, status?.rangeRatio ?? 0))
        let txt = theme.dark ? theme.text : Ink.number

        return ZStack(alignment: .topLeading) {
            ctext("续航", x: 40, baseline: 252, size: 17.5,
                  color: Ink.label, dy: dy, m: m)
            ctext(range, x: 38, baseline: 304, size: 58,
                  color: txt, bold: true, dy: dy, m: m)
            ctext("km", x: 38 + rangeW + 7, baseline: 300, size: 17,
                  color: Ink.label, bold: true, dy: dy, m: m)

            // 进度条 (40,317)-(225,326)
            RoundedRectangle(cornerRadius: 4.5 * m.s)
                .fill(Ink.barBg)
                .frame(width: 185 * m.s, height: 9 * m.s)
                .position(x: (40 + 92.5) * m.s, y: (321.5 + dy) * m.s)
            if ratio > 0.02 {
                let w = 185 * ratio
                RoundedRectangle(cornerRadius: 4.5 * m.s)
                    .fill(LinearGradient(colors: [Ink.barA, Ink.barB],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: w * m.s, height: 9 * m.s)
                    .position(x: (40 + w / 2) * m.s, y: (321.5 + dy) * m.s)
                Circle().fill(Color(hex: "#E23A2E").opacity(0.2))
                    .frame(width: 12 * m.s, height: 12 * m.s)
                    .position(x: (40 + w) * m.s, y: (321.5 + dy) * m.s)
                Circle().fill(Color(hex: "#E23A2E"))
                    .frame(width: 6.4 * m.s, height: 6.4 * m.s)
                    .position(x: (40 + w) * m.s, y: (321.5 + dy) * m.s)
            }

            ctext("里程", x: 40, baseline: 352, size: 17.5,
                  color: Ink.label, dy: dy, m: m)
            ctext(odo, x: 38, baseline: 386, size: 31,
                  color: txt, bold: true, dy: dy, m: m)
            ctext("km", x: 38 + odoW + 7, baseline: 382, size: 16,
                  color: Ink.label, bold: true, dy: dy, m: m)
        }
        .frame(width: 480 * m.s, height: m.h * m.s)
    }

    // MARK: - drawWire

    private func wire(m: Metrics) -> some View {
        let dy = m.midDy
        let width: CGFloat = 160 * (230.0 / 484.0)      // car_top.png 230×484
        let f: CGFloat = 350 - width / 2
        let tireX = [f - 70, 8 + f + width, f - 70, 8 + f + width]
        let tireY = [238 + 0.235 * 160, 238 + 0.235 * 160,
                     238 + 0.785 * 160, 238 + 0.785 * 160]
        return ZStack(alignment: .topLeading) {
            // drawBitmap(carTop, (f,238)-(f+width,398))，PorterDuff SRC_IN #5F6C78
            Image("car_top")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: width * m.s, height: 160 * m.s)
                .foregroundColor(theme.dark ? theme.text.opacity(0.55) : Ink.locIcon)
                .position(x: (f + width / 2) * m.s, y: (238 + 80 + dy) * m.s)

            ForEach(0..<4, id: \.self) { idx in
                let px = tireX[idx]
                let cy = tireY[idx]
                let left = idx == 0 || idx == 2
                // 引导线：左侧 (f4+62 → f-1)，右侧 (f4 → f+width+1)
                Path { p in
                    let x0 = left ? px + 62 : px
                    let x1 = left ? f - 1 : f + width + 1
                    p.move(to: CGPoint(x: x0 * m.s, y: (cy + dy) * m.s))
                    p.addLine(to: CGPoint(x: x1 * m.s, y: (cy + dy) * m.s))
                }
                .stroke(Ink.wireLine, lineWidth: 1.3 * m.s)

                // pill(f4, f2-15, 62, 30)：白底、圆角 15、描边 #D9DEE4
                RoundedRectangle(cornerRadius: 15 * m.s)
                    .fill(Color.white)
                    .overlay(RoundedRectangle(cornerRadius: 15 * m.s)
                        .stroke(Ink.pillStroke, lineWidth: 0.9 * m.s))
                    .frame(width: 62 * m.s, height: 30 * m.s)
                    .position(x: (px + 31) * m.s, y: (cy + dy) * m.s)

                ctext(tireString(idx), x: px + 31, baseline: cy + 21.3,
                      size: 17.5, color: Ink.tireText, bold: true,
                      align: .center, dy: dy, m: m)
            }
        }
        .frame(width: 480 * m.s, height: m.h * m.s)
    }

    // MARK: - drawButtons + drawFooter

    private func dock(m: Metrics) -> some View {
        let dy = m.bottomDy
        let items = page == 0 ? page0 : page1
        return ZStack(alignment: .topLeading) {
            // r = (56, 408, 424, 494)，圆角 43
            RoundedRectangle(cornerRadius: 43 * m.s)
                .fill(theme.dark ? theme.card : Color.white)
                .overlay(RoundedRectangle(cornerRadius: 43 * m.s)
                    .stroke(Ink.dockStroke, lineWidth: 1.2 * m.s))
                .frame(width: 368 * m.s, height: 86 * m.s)
                .position(x: 240 * m.s, y: (451 + dy) * m.s)

            ForEach(items.indices, id: \.self) { i in
                let item = items[i]
                let cx = 120 + CGFloat(i) * 80
                // 对齐 WatchMain.drawButtons：stop / ac&&acOn / lock&&locked 用 RED；
                // 并按需求扩展：其余按钮点击后也变红（lastAction）
                let ink = isOn(item) ? Ink.red : Ink.glyph
                Button { tap(item) } label: {
                    ZStack {
                        Image(item.image)
                            .renderingMode(.template)
                            .resizable().scaledToFit()
                            .frame(width: 56 * m.s, height: 56 * m.s)
                            .foregroundColor(ink)
                        if item.command != nil && pending == item.command {
                            ProgressView().scaleEffect(0.7)
                        }
                    }
                }
                .buttonStyle(.plain)
                // onTouchEvent 热区：x ∈ [cx-40, cx+40]，y ∈ [BTN_Y, BTN_Y+BTN_H]
                .frame(width: 80 * m.s, height: 86 * m.s)
                .position(x: cx * m.s, y: (451 + dy) * m.s)
            }
        }
        .frame(width: 480 * m.s, height: m.h * m.s)
    }

    private func footer(m: Metrics) -> some View {
        let dy = m.bottomDy
        let foot = api.lastError.isEmpty ? "云控版 · 车况以云端返回为准" : api.lastError
        let footColor = api.lastError.isEmpty ? (theme.dark ? theme.text.opacity(0.7) : Ink.footText) : Color.red
        return ZStack(alignment: .topLeading) {
            // drawFooter: foot 有内容 → 居中 12px；点击可进入完整指令面板
            Button { showMoreCommands = true } label: {
                Text(foot)
                    .font(.system(size: 12 * m.s))
                    .foregroundColor(footColor)
                    .lineLimit(1)
            }
            .buttonStyle(.plain)
            .position(x: 240 * m.s, y: (520 + dy - 0.34 * 12) * m.s)

            // 原版 foot 为空时才画「左滑」+ 圆点（y=516）；iOS 上移到 foot 上方一行
            ctext(page == 0 ? "左滑" : "右滑", x: 229, baseline: 502,
                  size: 11.5, color: Ink.swipeText, align: .right, dy: dy, m: m)
            ForEach(0..<2, id: \.self) { i in
                Circle()
                    .fill(i == page ? Ink.dotOn : Ink.dotOff)
                    .frame(width: 5.6 * m.s, height: 5.6 * m.s)
                    .position(x: (240 + CGFloat(i) * 11) * m.s, y: (498 + dy) * m.s)
            }
        }
        .frame(width: 480 * m.s, height: m.h * m.s)
    }

    // MARK: - 完整指令面板（保留 13 个云控指令）

    private var moreCommandsSheet: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 14)], spacing: 14) {
                    ForEach(Command.allCases) { cmd in
                        Button { Task { await run(cmd) } } label: {
                            VStack(spacing: 8) {
                                ZStack {
                                    Image(systemName: cmd.symbol).font(.title2)
                                    if pending == cmd { ProgressView().scaleEffect(0.7) }
                                }
                                Text(cmd.label).font(.caption)
                            }
                            .frame(maxWidth: .infinity, minHeight: 80)
                            .padding(8)
                            .background(cmd.isDestructive ? Color.orange.opacity(0.12) : Color.accentColor.opacity(0.1))
                            .cornerRadius(12)
                        }
                        .buttonStyle(.plain)
                        .disabled(pending != nil)
                    }
                }
                .padding()
            }
            .navigationTitle("云控指令")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { showMoreCommands = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: - 展示值与工具

    private var plateText: String { status?.plateNo ?? vehicle.plateNo ?? "未绑定车牌" }
    private var locationText: String { status?.location ?? vehicle.location ?? "位置未知" }
    private var rangeText: String {
        guard let r = status?.remainingRange else { return "--" }
        return String(format: "%.0f", r)
    }
    private var odometerText: String {
        guard let o = status?.odometer else { return "--" }
        return String(format: "%.0f", o)
    }
    private func tireString(_ i: Int) -> String {
        let v: Double?
        switch i {
        case 0: v = status?.tireFL
        case 1: v = status?.tireFR
        case 2: v = status?.tireRL
        default: v = status?.tireRR
        }
        return v.map { String(format: "%.2f", $0) } ?? "--"
    }
    private func clockString(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; return f.string(from: d)
    }
    private func dateString(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 EEEE"; return f.string(from: d)
    }

    // MARK: - 按钮状态（对齐 WatchMain.onTouchEvent + drawButtons）

    private func isOn(_ item: DockItem) -> Bool {
        if item.title == "熄火" { return true }                 // stop 恒 RED
        // 开启类指令下发中即时变红（乐观预览）；关闭类保持当前红并显示进度，
        // 真实关闭成功后由 applyState 把状态置回 false，颜色才恢复。
        if let c = item.command, pending == c,
           c == .engineOn || c == .acOn { return true }
        if item.title == "上锁" { return locked }               // 默认闭锁常亮
        if item.title == "空调" { return acOn }
        if item.title == "启动" { return engineOn }
        if let c = item.command, pending == c { return true }  // 其他指令下发中变红
        return lastAction == item.id                            // 其他点击了会变红
    }

    /// 对齐 WatchMain.onTouchEvent → onCommand：只在云端受理后才提交本地状态。
    /// 下发期间由 pending 让图标即时变红并显示进度；失败或被要求车控密码时不改状态，
    /// 因此「变红」与「恢复颜色」都对应真实下发的开启/关闭指令。
    private func tap(_ item: DockItem) {
        lastAction = item.id
        Task {
            if let cmd = item.command {
                await run(cmd)
            } else if item.isRefresh {
                await refresh()
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                if lastAction == item.id { lastAction = nil }
            }
        }
    }

    /// 云端返回 code=000000/0 后才把按钮状态切到目标值（applyState）。
    /// 避免「点开变红但没下发」「点关只恢复颜色却没下发关闭指令」的假状态。
    private func applyState(_ cmd: Command) {
        switch cmd {
        case .unlock:      locked = false
        case .lock:        locked = true
        case .engineOn:    engineOn = true
        case .engineOff:   engineOn = false
        case .acOn:        acOn = true
        case .acOff:       acOn = false
        default: break
        }
    }

    // MARK: - 网络动作

    private func refresh() async {
        // 未登录不请求车况：主控显示占位，状态胶囊显示「云控不在线」
        guard api.account.isLoggedIn, vehicle.vin.count >= 10 else {
            status = nil
            return
        }
        do { status = try await api.fetchStatus(vin: vehicle.vin) }
        catch { /* 错误在 APIClient.lastError 中展示 */ }
    }

    private func run(_ cmd: Command) async {
        pending = cmd
        do {
            let ok = try await api.send(cmd, to: vehicle.vin)
            if ok {
                applyState(cmd)                 // 真实受理后才变红 / 恢复颜色
                toast = "\(cmd.label) 指令已下发"
            } else {
                toast = "\(cmd.label) 下发失败"
            }
        } catch APIError.securityPasswordRequired {
            // 云端要车控密码：弹输入，换取令牌后自动重试（远程启动典型路径）
            // 此时不下发状态，重试成功后由 applyState 提交
            pendingForPassword = cmd
            showPassword = true
            toast = "需要车控密码验证"
        } catch {
            toast = error.localizedDescription
        }
        pending = nil
        flash()
        await refresh()
    }

    private func flash() {
        withAnimation { showToast = true }
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            withAnimation { showToast = false }
        }
    }
}
