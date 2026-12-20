import SwiftUI

/// 短信登录页 —— 对应安卓端 page_login / LoginApi
struct LoginView: View {
    @EnvironmentObject var api: APIClient
    @State private var phone = ""
    @State private var code = ""
    @State private var codeSent = false
    @State private var busy = false
    @State private var message = ""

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
                        Text(codeSent ? "已发送" : "获取验证码")
                            .font(.footnote)
                    }
                    .disabled(phone.count != 11 || busy)
                }

                if !message.isEmpty {
                    Text(message).font(.footnote).foregroundColor(.red)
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
    }

    private func sendCode() async {
        busy = true
        do {
            try await api.sendSms(phone: phone)
            codeSent = true
            message = "验证码已发送"
        } catch {
            message = error.localizedDescription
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
