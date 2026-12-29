import SwiftUI
import WebKit
import ScritaCore

extension View {
    func previewInteractions(_ session: PreviewSession) -> some View {
        modifier(PreviewInteractions(session: session))
    }
}

private struct PreviewInteractions: ViewModifier {
    @Bindable var session: PreviewSession

    func body(content: Content) -> some View {
        content
            .sheet(item: $session.prompt, onDismiss: session.didDismiss) { prompt in
                if let request = prompt.system {
                    SystemApprovalView(request: request) { result in
                        guard session.prompt?.id == prompt.id else { return }
                        session.complete(index: result == nil ? -1 : 0, values: result.map { [$0] } ?? [])
                    }
                } else if let url = prompt.url {
                    PreviewBrowser(url: url, dataStore: session.websiteData) { accepted in
                        session.complete(index: accepted ? 0 : -1)
                    }
                } else {
                    ScriptForm(prompt: prompt) { index, values in
                        session.complete(index: index, values: values)
                    }
                }
            }
            .alert("运行提示", isPresented: Binding(
                get: { session.notice != nil },
                set: { if !$0 { session.notice = nil } }
            )) {
                Button("好", role: .cancel) {}
            } message: {
                Text(session.notice ?? "")
            }
    }
}

private struct ScriptForm: View {
    @Environment(\.colorScheme) private var colorScheme
    let prompt: PreviewPrompt
    let submit: (Int, [String]) -> Void
    @State private var values: [String]

    init(prompt: PreviewPrompt, submit: @escaping (Int, [String]) -> Void) {
        self.prompt = prompt
        self.submit = submit
        _values = State(initialValue: prompt.fields.map(\.value))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if !prompt.title.isEmpty { Text(verbatim: prompt.title).font(.title3.bold()) }
                    if !prompt.message.isEmpty { Text(verbatim: prompt.message).foregroundStyle(.secondary) }
                    ForEach(prompt.fields.indices, id: \.self) { index in
                        let field = prompt.fields[index]
                        Group {
                            if field.secure {
                                SecureField(field.placeholder, text: $values[index])
                            } else {
                                TextField(field.placeholder, text: $values[index])
                            }
                        }
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .accessibilityIdentifier("script.field.\(index)")
                    }
                } footer: {
                    if !prompt.fields.isEmpty {
                        Label("输入内容将交给当前脚本处理。仅向可信脚本提交凭据。", systemImage: "lock.shield")
                    }
                }
                Section {
                    ForEach(prompt.actions.indices, id: \.self) { index in
                        let action = prompt.actions[index]
                        Button(role: action.destructive ? .destructive : nil) {
                            submit(index, values)
                        } label: {
                            Text(verbatim: action.title).frame(maxWidth: .infinity)
                        }
                        .accessibilityIdentifier("script.action.\(index)")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(ScritaTheme.canvasBackground(isDark: colorScheme == .dark))
            .navigationTitle("脚本交互")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(prompt.cancel ?? "取消") { submit(-1, []) }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

private struct PreviewBrowser: View {
    @Environment(\.colorScheme) private var colorScheme
    let url: URL
    let dataStore: WKWebsiteDataStore
    let finish: (Bool) -> Void
    @State private var approved = false
    @State private var host = ""
    @State private var failure: String?
    @State private var loading = true

    var body: some View {
        NavigationStack {
            Group {
                if !approved {
                    ContentUnavailableView {
                        Label("打开脚本网页", systemImage: "globe")
                    } description: {
                        Text(verbatim: url.host ?? "").font(.headline)
                        Text("仅在本次预览中保留网页登录状态。网页 Cookie 不会交给脚本或 Request。")
                    } actions: {
                        Button("继续访问") { approved = true }.buttonStyle(.borderedProminent)
                    }
                } else if let failure {
                    ContentUnavailableView {
                        Label("无法打开网页", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(failure)
                    } actions: {
                        Button("重试") { host = ""; loading = true; self.failure = nil }
                    }
                } else {
                    ScriptWebPage(url: url, dataStore: dataStore, host: $host, failure: $failure, loading: $loading)
                        .overlay(alignment: .top) {
                            if loading { ProgressView().padding(10).background(.thinMaterial, in: Capsule()) }
                        }
                }
            }
            .background(ScritaTheme.canvasBackground(isDark: colorScheme == .dark))
            .navigationTitle(host.isEmpty ? (url.host ?? "网页") : host)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { finish(false) }
                }
                if approved {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { finish(failure == nil) }.disabled(loading && failure == nil)
                    }
                }
            }
        }
        .presentationDetents([.large])
    }
}

private struct ScriptWebPage: UIViewRepresentable {
    let url: URL
    let dataStore: WKWebsiteDataStore
    @Binding var host: String
    @Binding var failure: String?
    @Binding var loading: Bool

    func makeCoordinator() -> Coordinator { Coordinator(page: self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = dataStore
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.allowsBackForwardNavigationGestures = true
        view.load(URLRequest(url: url))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}

    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        view.navigationDelegate = nil
        view.stopLoading()
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        let page: ScriptWebPage
        init(page: ScriptWebPage) { self.page = page }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = action.request.url, PreviewLink.isWeb(url) else {
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            page.loading = true
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            page.loading = false
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            page.failure = "网页进程已停止，请重试。"
        }

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            page.host = webView.url?.host ?? ""
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            page.loading = false
            if (error as NSError).code != NSURLErrorCancelled { page.failure = "请检查网络、网址与证书。" }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            self.webView(webView, didFailProvisionalNavigation: navigation, withError: error)
        }
    }
}
