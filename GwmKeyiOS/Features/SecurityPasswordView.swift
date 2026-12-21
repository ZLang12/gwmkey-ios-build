import SwiftUI

/// 车控密码 · 换云控令牌 —— 逐项对齐 APK `WatchActivity.askSecurityPwd()`：
///   标题「车控密码」，6 位数字密码输入框，
///   说明「已有令牌 · 重新换取覆盖原令牌」/「只换一次，30 天内不再问」，
///   按钮「换取」/「取消」；成功后「云控已就绪 · 30 天免密」并自动重试挂起的指令
///   （对应 AnonymousClass7 → SecToken.request → autoRetried → cloudCmd）。
struct SecurityPasswordView: View {
    @EnvironmentObject var api: APIClient
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var busy = false
    @State private var message = ""
    /// 换取令牌成功后回调（主控页用于自动重发刚才被拒的远控指令）
    let onSuccess: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Spacer().frame(height: 12)
                Image(systemName: "lock.shield")
                    .font(.system(size: 44))
                    .foregroundColor(.accentColor)
                Text("车控密码")
                    .font(.title3.bold())
                Text("远程启动 / 云控指令需要校验 6 位车控密码，换取云控令牌后 30 天内不再询问。")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)

                SecureField("6 位车控密码", text: $password)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)

                Text(api.securityTokenReady
                     ? "已有令牌 · 重新换取覆盖原令牌"
                     : "只换一次，30 天内不再问")
                    .font(.caption)
                    .foregroundColor(.secondary)

                if !message.isEmpty {
                    Text(message).font(.footnote).foregroundColor(.red)
                        .multilineTextAlignment(.center).padding(.horizontal)
                }
                // 换取失败时展示每个加密变体的服务端完整返回，便于定位 551101
                if !api.tokenDiag.isEmpty {
                    ScrollView {
                        Text(api.tokenDiag)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 100)
                    .padding(.horizontal, 32)
                }

                Button {
                    Task { await exchange() }
                } label: {
                    HStack {
                        if busy { ProgressView().tint(.white) }
                        Text("换取").bold()
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.accentColor)
                    .foregroundColor(.white)
                    .cornerRadius(12)
                }
                .disabled(busy || password.isEmpty)
                .padding(.horizontal, 40)

                Spacer()
            }
            .navigationTitle("车控密码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func exchange() async {
        busy = true
        do {
            try await api.exchangeSecurityToken(password: password)
            busy = false
            dismiss()
            onSuccess()
        } catch {
            message = error.localizedDescription
            busy = false
        }
    }
}
