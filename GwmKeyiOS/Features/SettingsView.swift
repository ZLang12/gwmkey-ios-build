import SwiftUI
import UIKit

/// 设置页 —— 按安卓端「哈弗控车·手表设置」布局复刻
/// 真功能：登录 / 退出、车控密码换云控令牌、定位权限、云控自测、运行诊断、主题；
/// 蓝牙钥匙专有项（配对 / 无感连接 / 初始化钥匙 / 保活）明确标注不适用，不伪造实现。
struct SettingsView: View {
    @EnvironmentObject var api: APIClient
    @Environment(\.dismiss) private var dismiss
    let vehicle: Vehicle?
    @Binding var themeIndex: Int

    @State private var diagnosis: [String] = []
    @State private var selfTestResult = ""
    @State private var running = false
    @State private var showLogin = false
    @State private var showPassword = false
    @State private var showLogoutConfirm = false
    @State private var locationStatusText = LocationService.shared.statusText
    /// 与主控页共享：第二页按钮组（APK WatchMain 的两套 PAGE1）
    @AppStorage("secondPageMode") private var secondPageMode = 0

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(api.account.isLoggedIn ? "云控在线" : "云控不在线")
                            .font(.title3.bold())
                            .foregroundColor(api.account.isLoggedIn ? .green : .secondary)
                        Text(api.account.isLoggedIn
                             ? "已登录 \(api.account.phone.isEmpty ? "长城账号" : api.account.phone) · 车辆与车况已同步"
                             : "登录后自动读取车辆、VIN 与云控令牌")
                            .font(.footnote).foregroundColor(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                Section("账号与连接") {
                    // 对齐 WatchActivity.buildSettings：未登录 → 登录页；已登录 → 退出确认
                    row("登录 / 退出", value: api.account.isLoggedIn ? "已登录" : "登录 ›") {
                        if api.account.isLoggedIn { showLogoutConfirm = true }
                        else { showLogin = true }
                    }
                    disabledRow("蓝牙配对", value: "不适用", note: "需原厂蓝牙钥匙")
                    row("定位权限", value: locationStatusText) { handleLocation() }
                    Text("车况位置需系统定位授权；云端返回经纬度后做逆地理显示车辆位置。")
                        .font(.caption2).foregroundColor(.secondary)
                    disabledRow("无感连接", value: "不适用", note: "靠近自动连接，离开自动断开（蓝牙）")
                }

                Section("车控与钥匙") {
                    // 对齐 navRow("车控密码 · 换云控令牌") → askSecurityPwd()
                    row("车控密码 · 换云控令牌", value: tokenValue) { showPassword = true }
                    Text("6 位车控密码换取云控令牌，30 天免密；远程启动等指令需要令牌。")
                        .font(.caption2).foregroundColor(.secondary)
                    disabledRow("重新初始化钥匙", value: "不适用", note: "蓝牙钥匙重置")
                    Button {
                        Task { await cloudSelfTest() }
                    } label: {
                        HStack {
                            Text("云控自测（关空调）").foregroundColor(.primary)
                            Spacer()
                            if running { ProgressView().scaleEffect(0.7) }
                            else if !selfTestResult.isEmpty {
                                Text(selfTestResult).font(.footnote).foregroundColor(.secondary)
                            }
                        }
                    }
                }

                Section("主题") {
                    Picker("界面主题", selection: $themeIndex) {
                        ForEach(Theme.all.indices, id: \.self) { i in
                            Text(Theme.all[i].name).tag(i)
                        }
                    }
                    Picker("第二页按钮组", selection: $secondPageMode) {
                        Text("功能组 · 鸣笛/闪灯/关窗/同步").tag(0)
                        Text("云控组 · 启动/空调/开窗/同步").tag(1)
                    }
                    Text("底部控制条可左滑切换两页；两套按钮组对应 APK WatchMain 的 PAGE1 与 PAGE1_CLOUD。")
                        .font(.caption).foregroundColor(.secondary)
                }

                Section("手表与后台") {
                    disabledRow("保活设置", value: "不适用", note: "前台服务、开机自启与系统省电白名单（Android 专有）")
                }

                Section("诊断") {
                    Button {
                        Task { await runDiagnosis() }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("运行诊断").foregroundColor(.primary)
                                Text("网关 / 令牌 / 车况 / 定位")
                                    .font(.caption).foregroundColor(.secondary)
                            }
                            Spacer()
                            Text("查看 ›").font(.footnote).foregroundColor(.secondary)
                        }
                    }
                    ForEach(diagnosis, id: \.self) { line in
                        Text(line).font(.caption).foregroundColor(.secondary)
                    }
                }

                Section {
                    Text("哈弗控车 · iOS 云控版")
                        .font(.caption).foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("设置")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .confirmationDialog("退出登录？", isPresented: $showLogoutConfirm, titleVisibility: .visible) {
                Button("退出", role: .destructive) { api.logout() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("将清除账号缓存与云控令牌")
            }
            .sheet(isPresented: $showLogin) { LoginView() }
            .sheet(isPresented: $showPassword) { SecurityPasswordView {} }
            .onReceive(api.$account) { acc in
                if acc.isLoggedIn { showLogin = false }
            }
        }
    }

    // MARK: - 行组件

    private func row(_ title: String, value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundColor(.primary)
                Spacer()
                Text(value).font(.footnote).foregroundColor(.secondary)
                Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
            }
        }
    }

    private func disabledRow(_ title: String, value: String, note: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).foregroundColor(.secondary)
                Text(note).font(.caption2).foregroundColor(Color(.tertiaryLabel))
            }
            Spacer()
            Text(value).font(.footnote).foregroundColor(Color(.tertiaryLabel))
        }
    }

    private var tokenValue: String {
        if !api.securityTokenReady { return "未获取 ›" }
        return "已获取 · 30天免密 ›"
    }

    /// 对齐 WatchActivity：未授权先申请，已授权/已拒绝跳系统设置
    private func handleLocation() {
        LocationService.shared.requestIfNeeded { st in
            locationStatusText = LocationService.shared.statusText
            if st != .notDetermined { openSettings() }
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    // MARK: - 真实云控动作

    private func cloudSelfTest() async {
        guard let v = vehicle else { selfTestResult = "无车辆"; return }
        running = true
        do {
            let ok = try await api.send(.acOff, to: v.vin)
            selfTestResult = ok ? "指令已下发" : "下发失败"
        } catch APIError.securityPasswordRequired {
            selfTestResult = "需要车控密码"
            showPassword = true
        } catch {
            selfTestResult = error.localizedDescription
        }
        running = false
    }

    private func runDiagnosis() async {
        var lines: [String] = []
        lines.append("网关: \(Endpoints.gatewayBase)")
        lines.append("登录态: \(api.account.isLoggedIn ? "云控在线" : "云控不在线")")
        lines.append("云控令牌(securityToken): \(api.securityTokenReady ? "已获取 · 30天免密" : "缺失")")
        lines.append("访问令牌(accessToken): \(api.account.accessToken.isEmpty ? "缺失" : "已获取")")
        lines.append("定位权限: \(LocationService.shared.statusText)")
        lines.append("绑定 VIN: \(vehicle?.vin.isEmpty == false ? vehicle!.vin : "未绑定")")
        let plate: String = {
            if let p = vehicle?.plateNo, !p.isEmpty { return p }
            return api.boundPlate.isEmpty ? "未读取" : api.boundPlate
        }()
        lines.append("车牌: \(plate)")
        do {
            let vs = try await api.queryVehicles()
            lines.append("车辆列表: 成功（\(vs.count) 辆）")
        } catch {
            lines.append("车辆列表: 失败 · \(error.localizedDescription)")
        }
        if let v = vehicle, !v.vin.isEmpty {
            do {
                let st = try await api.fetchStatus(vin: v.vin)
                lines.append("车况接口: 成功")
                if let p = st.plateNo, !p.isEmpty {
                    lines.append("车况车牌: \(p)")
                }
            } catch {
                lines.append("车况接口: 失败 · \(error.localizedDescription)")
            }
        }
        lines.append("蓝牙: 不适用（iOS 云控版）")
        // 换取令牌逐步诊断：点过「换取」后这里会显示每个加密变体的服务端完整返回
        if !api.tokenDiag.isEmpty {
            lines.append("── 令牌换取诊断 ──")
            lines.append(contentsOf: api.tokenDiag.split(separator: "\n").map(String.init))
        }
        diagnosis = lines
    }
}
