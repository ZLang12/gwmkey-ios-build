import SwiftUI

/// 根视图：打开即主控（对齐安卓端 WatchActivity 的 buildMainV2）。
/// 未登录时主控照常显示，状态胶囊为「云控不在线」；登录入口放在设置页
/// （对齐 WatchActivity.buildSettings 的「登录 / 退出」→ show(PAGE_LOGIN)）。
/// 登录后自动读取车辆列表 / 车况 / 车牌 / 定位。
struct RootView: View {
    @EnvironmentObject var api: APIClient
    @State private var vehicles: [Vehicle] = []
    @State private var selectedIndex = 0
    @State private var themeIndex = 0
    @State private var showSettings = false

    private var currentVehicle: Vehicle? {
        guard !vehicles.isEmpty else { return nil }
        return vehicles[min(max(selectedIndex, 0), vehicles.count - 1)]
    }

    /// 未登录 / 未读到车辆时用空 VIN 占位，主控显示 "--" 与「云控不在线」
    private var displayVehicle: Vehicle { currentVehicle ?? Vehicle.parse([:]) }

    var body: some View {
        NavigationStack {
            CarControlView(vehicle: displayVehicle, theme: Theme.all[themeIndex],
                           showSettings: $showSettings)
            .safeAreaInset(edge: .top) {
                if vehicles.count > 1 {
                    Menu {
                        ForEach(vehicles.indices, id: \.self) { i in
                            Button { selectedIndex = i } label: {
                                Text(vehicles[i].modelName ?? vehicles[i].plateNo ?? vehicles[i].vin)
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "car.2.fill").font(.caption)
                            Text(currentVehicle?.modelName ?? "切换车辆").font(.caption)
                            Image(systemName: "chevron.down").font(.caption2)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.white.opacity(0.9))
                        .cornerRadius(16)
                    }
                    .padding(.top, 4)
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(vehicle: currentVehicle, themeIndex: $themeIndex)
        }
        // 登录态变化即重新读取车辆 / 车况（CarControlView 自己也用 task(id:) 刷新车况）
        .task(id: api.account.isLoggedIn) { await load() }
        .task {
            LocationService.shared.requestIfNeeded { _ in }
        }
        .environment(\.colorScheme, Theme.all[themeIndex].dark ? .dark : .light)
        .tint(Theme.all[themeIndex].accent)
    }

    private func load() async {
        guard api.account.isLoggedIn else {
            vehicles = []
            return
        }
        do {
            let list = try await api.queryVehicles()
            vehicles = list
            if !list.isEmpty {
                let v = list[min(max(selectedIndex, 0), list.count - 1)]
                // 供 generate-token 的 vin 头、车牌兜底与诊断使用
                api.boundVin = v.vin
                api.boundPlate = v.plateNo ?? ""
            } else {
                api.lastError = "车辆列表为空，请确认账号已绑定车辆"
            }
        } catch {
            // 错误在 APIClient.lastError 中展示
        }
    }
}
