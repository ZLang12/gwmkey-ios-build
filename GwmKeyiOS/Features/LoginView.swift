import SwiftUI

/// 短信登录页 —— 对应安卓端 page_login / LoginApi
struct LoginView: View {
    @EnvironmentObject var api: APIClient
    @State private var phone = ""
    @State private var code = ""
    @State private var codeSent = false
    @State private var busy = false
    @State private var message = ""
    /// 服务端按手机号限流：60 秒内只能生成一次验证码，冷却期内禁止重复点击
    @State private var cooldown = 0
    private let cooldownSeconds = 60

    var body: some View {
        VStack(spacing: 22) {
            Spacer().frame(height: 40)
            Image(systemName: "car.fill")
                .font(.system(size: 56))
                .foregroundColor(.accentColor)
            Text("哈弗腕控").font(.largeTitle.bold())
            Text("云控版 · iOS").font(.subheadline).foregroundColor(.secondary)

            VStack(spacing: 14) {
                TextField("手机号", text: $phone)
                    .keyboardType(.phonePad)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)

                HStack {
                    TextField("验证码", text: $code)
                        .keyboardType(.numberPad)
                        .textFieldStyle(.roundedBorder)
                    Button {
                        Task { await sendCode() }
                    } label: {
                        Text(cooldown > 0 ? "\(cooldown)s 后重发"
                             : (codeSent ? "重新获取" : "获取验证码"))
                            .font(.footnote)
                    }
                    .disabled(phone.count != 11 || busy || cooldown > 0)
                }

                if !message.isEmpty {
                    Text(message).font(.footnote)
                        .foregroundColor(message.contains("失败") || message.contains("频繁") ? .red : .secondary)
                }

                Button {
                    Task { await login() }
                } label: {
                    HStack {
                        if busy { ProgressView().tint(.white) }
                        Text("登录").bold()
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.accentColor)
                    .foregroundColor(.white)
                    .cornerRadius(12)
                }
                .disabled(phone.count != 11 || code.isEmpty || busy)
            }
            .padding(.horizontal, 32)

            Spacer()
            Text("签名/上架由使用者自行配置").font(.caption2).foregroundColor(.secondary)
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            if cooldown > 0 { cooldown -= 1 }
        }
    }

    private func sendCode() async {
        busy = true
        do {
            try await api.sendSms(phone: phone)
            codeSent = true
            cooldown = cooldownSeconds
            message = "验证码已发送，请注意查收短信（60 秒后可重发）"
        } catch {
            let text = error.localizedDescription
            // 服务端限流：把原始 code 换成可操作的提示，并进入冷却
            if text.contains("频繁") || text.contains("7000000") || text.contains("-6") {
                message = "操作太频繁，请 60 秒后再试（同一号码 60 秒只能发一次）"
                cooldown = cooldownSeconds
            } else {
                message = text
            }
        }
        busy = false
    }

    private func login() async {
        busy = true
        do {
            _ = try await api.smsLogin(phone: phone, code: code)
            message = "登录成功"
        } catch {
            message = error.localizedDescription
        }
        busy = false
    }
}
