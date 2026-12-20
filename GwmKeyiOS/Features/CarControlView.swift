import SwiftUI

/// 主控界面 —— 按安卓端「哈弗控车」主控页 1:1 复刻布局
/// 状态栏（云控状态 / 时钟 / 设置）→ 车辆大图卡片 → 续航·里程·胎压 → 底部四大控制键
/// 蓝牙数字钥匙相关能力不适用于 iOS 云控版，状态徽标语义替换为「云控在线」。
/// 所有展示字段走 CarStatus / Vehicle 的宽松解析：云端有则显真值，无则显占位。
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

    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [theme.bgTop, theme.bgBottom],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 18) {
                    headerBar
                    vehicleCard
                    statusBoard
                    controlDock
                    footnote
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .refreshable { await refresh() }

            if showToast {
                Text(toast)
                    .font(.footnote)
                    .padding(.horizontal, 20).padding(.vertical, 10)
                    .background(.black.opacity(0.8))
                    .foregroundColor(.white)
                    .cornerRadius(20)
                    .padding(.bottom, 40)
                    .transition(.opacity)
            }
        }
        .navigationTitle("")
        .navigationBarHidden(true)
        .task { await refresh() }
        .sheet(isPresented: $showMoreCommands) { moreCommandsSheet }
    }

    // MARK: - 顶部状态行

    private var headerBar: some View {
        HStack(alignment: .top) {
            HStack(spacing: 6) {
                Image(systemName: api.account.isLoggedIn ? "cloud.fill" : "cloud.slash.fill")
                    .font(.system(size: 13, weight: .semibold))
                Text(api.account.isLoggedIn ? "云控在线" : "未连接")
                    .font(.system(size: 13, weight: .medium))
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(.white.opacity(0.85))
            .cornerRadius(20)

            Spacer()

            TimelineView(.periodic(from: Date(), by: 30)) { ctx in
                VStack(spacing: 2) {
                    Text(clockString(ctx.date))
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text(dateString(ctx.date))
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            Button { showSettings = true } label: {
                Image("ic_settings")
                    .renderingMode(.template)
                    .resizable().scaledToFit().frame(width: 20, height: 20)
                    .foregroundColor(theme.text)
                    .padding(9)
                    .background(theme.card.opacity(0.9))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - 车辆大图卡片

    private var vehicleCard: some View {
        VStack(spacing: 0) {
            ZStack {
                theme.card
                Image(theme.hero)          // APK 皮肤素材：哈弗大狗 2022 款
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(maxWidth: .infinity, maxHeight: 168)
            }
            .frame(height: 168)
            .clipped()

            HStack {
                Text(plateText)
                    .font(.system(size: 15, weight: .bold))
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .background(.white)
                    .cornerRadius(7)
                    .shadow(color: .black.opacity(0.06), radius: 3, y: 1)
                Spacer()
                HStack(spacing: 4) {
                    Image("ic_location")
                        .renderingMode(.template)
                        .resizable().scaledToFit().frame(width: 14, height: 14)
                    Text(locationText).font(.system(size: 13, weight: .medium))
                }
                .foregroundColor(theme.text.opacity(0.7))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(.white.opacity(0.7))
        }
        .background(.white)
        .cornerRadius(18)
        .shadow(color: .black.opacity(0.05), radius: 10, y: 4)
    }

    // MARK: - 车况区：续航 / 里程 / 俯视车形 + 四角胎压

    private var statusBoard: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("续航").font(.system(size: 12)).foregroundColor(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(rangeText)
                            .font(.system(size: 42, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("km").font(.system(size: 14)).foregroundColor(.secondary)
                    }
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color(.systemGray5)).frame(height: 6)
                            Capsule().fill(Color(hex: "#F2604C"))
                                .frame(width: max(6, g.size.width * (status?.rangeRatio ?? 0)), height: 6)
                        }
                    }
                    .frame(height: 6)
                    .padding(.top, 4)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("里程").font(.system(size: 12)).foregroundColor(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(odometerText)
                            .font(.system(size: 27, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("km").font(.system(size: 12)).foregroundColor(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            tirePressureDiagram
        }
        .padding(.vertical, 6)
    }

    private var tirePressureDiagram: some View {
        ZStack {
            // 俯视车形：直接复用 APK 的 assets/car_top.png
            Image("car_top")
                .renderingMode(.template)
                .resizable().scaledToFit()
                .frame(width: 78, height: 148)
                .foregroundColor(theme.text.opacity(0.45))

            tireBubble(status?.tireFL, x: 4, y: 26)
            tireBubble(status?.tireFR, x: 196, y: 26)
            tireBubble(status?.tireRL, x: 4, y: 158)
            tireBubble(status?.tireRR, x: 196, y: 158)
        }
        .frame(width: 200, height: 184)
    }

    private func tireBubble(_ v: Double?, x: CGFloat, y: CGFloat) -> some View {
        Text(v.map { String(format: "%.2f", $0) } ?? "--")
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(.white)
            .cornerRadius(14)
            .shadow(color: .black.opacity(0.07), radius: 3, y: 1)
            .position(x: x + 22, y: y)
    }

    // MARK: - 底部四大控制键

    private var controlDock: some View {
        HStack(spacing: 0) {
            DockButton(image: "ic_unlock", ink: theme.text, title: "解锁", busy: pending == .unlock) {
                Task { await run(.unlock) }
            }
            DockButton(image: "ic_lock", ink: theme.text, title: "上锁", busy: pending == .lock) {
                Task { await run(.lock) }
            }
            DockButton(image: "ic_power", ink: theme.text, title: "启动", busy: pending == .engineOn) {
                Task { await run(.engineOn) }
            }
            DockButton(image: "ic_ac", ink: theme.text, title: "空调", busy: pending == .acOn) {
                Task { await run(.acOn) }
            }
        }
        .padding(.vertical, 12)
        .background(theme.card)
        .cornerRadius(34)
        .shadow(color: .black.opacity(0.07), radius: 12, y: 4)
        .padding(.top, 4)
    }

    private var footnote: some View {
        VStack(spacing: 6) {
            Button { showMoreCommands = true } label: {
                Text("更多云控指令 ›").font(.system(size: 12)).foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
            Text("云控版 · 哈弗大狗 2022 款素材 · 车况以云端返回为准")
                .font(.system(size: 10))
                .foregroundColor(Color(.tertiaryLabel))
            if !api.lastError.isEmpty {
                Text(api.lastError).font(.caption2).foregroundColor(.red)
            }
        }
    }

    // MARK: - 完整指令面板（保留原 13 个云控指令）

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
    private func clockString(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; return f.string(from: d)
    }
    private func dateString(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 EEEE"; return f.string(from: d)
    }

    // MARK: - 网络动作

    private func refresh() async {
        do { status = try await api.fetchStatus(vin: vehicle.vin) }
        catch { /* 错误在 APIClient.lastError 中展示 */ }
    }

    private func run(_ cmd: Command) async {
        pending = cmd
        do {
            let ok = try await api.send(cmd, to: vehicle.vin)
            toast = ok ? "\(cmd.label) 指令已下发" : "\(cmd.label) 下发失败"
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

// MARK: - 底部单个控制键
struct DockButton: View {
    let image: String
    let ink: Color
    let title: String
    let busy: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                ZStack {
                    Image(image)          // APK assets/icons 原版图标
                        .renderingMode(.template)
                        .resizable().scaledToFit().frame(width: 30, height: 30)
                        .foregroundColor(ink)
                    if busy { ProgressView().scaleEffect(0.8) }
                }
                Text(title).font(.system(size: 10)).foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
