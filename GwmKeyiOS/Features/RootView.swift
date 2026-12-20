import SwiftUI

/// 根视图：登录门禁 → 直接进入主控界面（对齐安卓端打开即主控）
/// 设置页以 sheet 呈现；多车时在顶部提供切换入口。
struct RootView: View {
    @EnvironmentObject var api: APIClient
    @State private var vehicles: [Vehicle] = []
    @State private var selectedIndex = 0
    @State private var loading = false
    @State private var themeIndex = 0
    @State private var showSettings = false

    private var currentVehicle: Vehicle? {
        guard !vehicles.isEmpty else { return nil }
        return vehicles[min(max(selectedIndex, 0), vehicles.count - 1)]
    }

    var body: some View {
        Group {
            if !api.account.isLoggedIn {
                LoginView()
            } else {
                NavigationStack {
                    Group {
                        if let v = currentVehicle {
                            CarControlView(vehicle: v, theme: Theme.all[themeIndex],
                                           showSettings: $showSettings)
                        } else {
                            loadingView
                        }
                    }
                    .safeAreaInset(edge: .top) {
                        if vehicles.count > 1 {
                            Menu {
                                ForEach(vehicles.indices, id: \.self) { i in
                                    Button {
                                        selectedIndex = i
                                    } label: {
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
                .task { await load() }
            }
        }
        .environment(\.colorScheme, Theme.all[themeIndex].dark ? .dark : .light)
        .tint(Theme.all[themeIndex].accent)
    }

    private var loadingView: some View {
        VStack(spacing: 14) {
            ProgressView().scaleEffect(1.3)
            Text(loading ? "正在读取车辆…" : "尚未读取到车辆")
                .font(.footnote).foregroundColor(.secondary)
            Button("重新读取") { Task { await load() } }
                .font(.footnote)
            if !api.lastError.isEmpty {
                Text(api.lastError).font(.caption2).foregroundColor(.red)
                    .multilineTextAlignment(.center).padding(.horizontal)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: [Color(hex: "#EAF4FB"), .white],
                                   startPoint: .top, endPoint: .bottom))
    }

    private func load() async {
        loading = true
        do { vehicles = try await api.queryVehicles() }
        catch { /* 错误在 APIClient.lastError 中展示 */ }
        loading = false
    }
}
