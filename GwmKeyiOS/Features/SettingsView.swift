import SwiftUI
import UIKit

/// 设置页 —— 按安卓端「哈弗控车·手表设置」布局复刻
/// 云控相关项（令牌 / 云控自测 / 运行诊断 / 主题）为真实功能；
/// 蓝牙钥匙专有项（配对 / 无感连接 / 初始化钥匙 / 保活）明确标注不适用，不伪造实现。
struct SettingsView: View {
    @EnvironmentObject var api: APIClient
    @Environment(\.dismiss) private var dismiss
    let vehicle: Vehicle?
    @Binding var themeIndex: Int

    @State private var diagnosis: [String] = []
    @State private var selfTestResult = ""
    @State private var running = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(api.account.isLoggedIn ? "已登录" : "未登录")
                            .font(.title3.bold())
                        Text("登录后自动读取车辆、VIN 与云控令牌")
                            .font(.footnote).foregroundColor(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                Section("账号与连接") {
                    row("登录 / 退出", value: api.account.isLoggedIn ? "已登录" : "未登录") {
                        if api.account.isLoggedIn { api.logout() }
                    }
                    disabledRow("蓝牙配对", value: "不适用", note: "需原厂蓝牙钥匙")
                    row("定位权限", value: "系统设置") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    disabledRow("无感连接", value: "不适用", note: "靠近自动连接，离开自动断开（蓝牙）")
                }

                Section("云控") {
                    row("车控密码 · 换云控令牌", value: tokenValue) {
                        api.logout()   // 重新登录即刷新令牌
                    }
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
                                Text("网关 / 令牌 / 车况 / 蓝牙")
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
        let t = api.account.accessToken
        if t.isEmpty { return "未获取" }
        return "已获取 · " + String(t.prefix(6)) + "…"
    }

    // MARK: - 真实云控动作

    private func cloudSelfTest() async {
        guard let v = vehicle else { selfTestResult = "无车辆"; return }
        running = true
        do {
            let ok = try await api.send(.acOff, to: v.vin)
            selfTestResult = ok ? "指令已下发" : "下发失败"
        } catch {
            selfTestResult = "失败"
        }
        running = false
    }

    private func runDiagnosis() async {
        var lines: [String] = []
        lines.append("网关: \(Endpoints.gatewayBase)")
        lines.append("登录态: \(api.account.isLoggedIn ? "已登录" : "未登录")")
        lines.append("云控令牌: \(api.account.accessToken.isEmpty ? "缺失" : "已获取")")
        do {
            let vs = try await api.queryVehicles()
            lines.append("车辆列表: 成功（\(vs.count) 辆）")
        } catch {
            lines.append("车辆列表: 失败 · \(error.localizedDescription)")
        }
        if let v = vehicle {
            do {
                _ = try await api.fetchStatus(vin: v.vin)
                lines.append("车况接口: 成功")
            } catch {
                lines.append("车况接口: 失败 · \(error.localizedDescription)")
            }
        }
        lines.append("蓝牙: 不适用（iOS 云控版）")
        diagnosis = lines
    }
}
