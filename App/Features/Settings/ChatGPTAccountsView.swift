import SwiftUI
import ScritaCore

struct ChatGPTAccountsView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL
    @State private var removing: ChatGPTAccounts.Account?
    private var accounts: ChatGPTAccounts { store.chatGPT }

    var body: some View {
        @Bindable var login = accounts
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Text(login.active == nil ? "使用 ChatGPT 套餐" : login.active?.label ?? "ChatGPT")
                        .font(.title3.bold())
                    Text("在系统浏览器中登录。授权后，符合条件的请求将使用你在 ChatGPT 中的套餐或额度。Scrita 无法查看你的 ChatGPT 聊天记录。")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if login.busy {
                        AssistantActivity(label: login.authorizing ? "等待浏览器授权" : "正在更新账户", accent: .primary)
                        if login.authorizing { Button("取消登录") { login.cancelLogin() }.buttonStyle(.bordered) }
                    } else {
                        Button { login.login() } label: {
                            Text("Continue with ChatGPT")
                                .font(.body.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .foregroundStyle(scheme == .dark ? Color.black : Color.white)
                                .background(scheme == .dark ? Color.white : Color.black, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("chatgpt.login")
                        if !login.accounts.isEmpty {
                            Text("上方按钮用于添加新账户。已有账户请在下方选择。").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }.padding(.vertical, 6)
                if login.temporary {
                    Label("此安装无法读写钥匙串。新的登录状态仅在本次运行有效。", systemImage: "lock.trianglebadge.exclamationmark")
                        .font(.footnote).foregroundStyle(.orange)
                }
                if let notice = login.notice {
                    Text(notice).font(.subheadline).foregroundStyle(.secondary)
                }
                Link(destination: ChatGPTAuthorization.usage) {
                    Label(login.limited ? "已达限制，管理用量" : "管理 ChatGPT 用量", systemImage: "arrow.up.forward.app")
                }
            }
            if !login.accounts.isEmpty {
                Section("本机账户") {
                    ForEach(login.accounts) { account in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(verbatim: account.label).font(.headline)
                                Spacer()
                                if account.id == login.active?.id {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
                                        .accessibilityLabel("当前账户")
                                }
                            }
                            Text("连接 \(account.suffix) · " + (account.enabled ? "已授权套餐" : (account.connected ? "仅验证身份" : "未登录")))
                                .font(.caption).foregroundStyle(.secondary)
                            HStack {
                                if account.connected && account.id != login.active?.id {
                                    Button("切换") { login.choose(account.id) }
                                }
                                Button("重新登录") { login.login(accountID: account.id) }
                                Spacer()
                                if account.connected {
                                    Button("退出登录", role: .destructive) { login.logout(account.id) }
                                } else {
                                    Button("移除", role: .destructive) { removing = account }
                                }
                            }
                            .font(.subheadline)
                            .buttonStyle(.borderless)
                        }
                        .padding(.vertical, 4)
                    }
                    if login.active != nil {
                        Button("切换回 API 服务商") { login.useAPIKey() }
                    }
                }.disabled(login.busy)
            }

            if let account = login.active, account.enabled {
                Section {
                    Button { login.reload() } label: { Label("刷新模型列表", systemImage: "arrow.clockwise") }
                    ForEach(account.models) { model in
                        Button { login.selectModel(model.id) } label: {
                            HStack {
                                Text(model.label).foregroundStyle(.primary)
                                Spacer()
                                if model.id == account.selectedModel { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } header: { Text("使用 ChatGPT 套餐") } footer: {
                    Text("仅显示此账户返回的可选模型。工作室对话使用流式 Responses 接口。")
                }
                .disabled(login.busy)
            }
            Section {
                Link("登录和用量说明", destination: URL(string: "https://help.openai.com/en/articles/20001410-sign-in-with-chatgpt")!)
            } footer: {
                Text("由 OpenAI 完成授权。可用性取决于账户和工作区。退出时会尝试撤销续期凭据，并在本机保留账户标记以便重新登录。")
            }
        }
        .scrollContentBackground(.hidden)
        .background(ScritaTheme.canvasBackground(isDark: scheme == .dark))
        .navigationTitle("ChatGPT")
        .navigationBarTitleDisplayMode(.inline)
        .interactiveDismissDisabled(login.busy)
        .alert("正在使用 ChatGPT 套餐", isPresented: $login.welcome) {
            Button("知道了", role: .cancel) {}
            Button("管理用量") { openURL(ChatGPTAuthorization.usage) }
        } message: {
            Text("符合条件的模型请求会使用你的 ChatGPT 套餐或额度。可在 ChatGPT 设置中管理用量。")
        }
        .confirmationDialog("移除此账户的本机注册记录？", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), presenting: removing) { account in
            Button("移除", role: .destructive) { login.forget(account.id) }
        } message: { _ in
            Text("重新添加将创建新的连接。要删除远端注册，请前往 ChatGPT 设置。")
        }
    }
}
