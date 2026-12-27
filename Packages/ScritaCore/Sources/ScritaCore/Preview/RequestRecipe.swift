import Foundation

/// An API tester recipe only persists the endpoint (without query/fragment),
/// method and header name. Input values are supplied at run time.
public struct RequestRecipe: Sendable {
    public let endpoint: String
    public let method: String
    public let header: String
    public let needsQuery: Bool

    public init?(address: String, method: String, header: String) {
        guard var parts = URLComponents(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
              let url = parts.url, PreviewLink.isWeb(url),
              ["GET", "POST", "PUT", "PATCH", "DELETE"].contains(method) else { return nil }
        needsQuery = parts.query?.isEmpty == false
        parts.query = nil
        parts.fragment = nil
        guard let endpoint = parts.string else { return nil }
        self.endpoint = endpoint
        self.method = method
        self.header = header.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var code: String {
        func literal(_ value: String) -> String {
            guard let data = try? JSONEncoder().encode(value) else { return "\"\"" }
            return String(decoding: data, as: UTF8.self)
        }
        return """
        // Scrita · 手动运行，输入值仅用于本次请求
        const endpoint = \(literal(endpoint));
        const method = \(literal(method));
        const field = \(literal(header));
        const query = \(needsQuery);
        const body = ["POST", "PUT", "PATCH"].includes(method);
        const w = new ListWidget();
        w.backgroundColor = new Color("#151515");
        w.setPadding(16, 16, 16, 16);
        function line(s, size, color) {
          const t = w.addText(s);
          t.font = Font.semiboldMonospacedSystemFont(size);
          t.textColor = new Color(color);
          t.lineLimit = 2;
        }
        line(method + "  /  " + endpoint.split("/")[2], 12, "#AAAAAA");
        w.addSpacer();
        let status = "应用运行以测试接口", detail = "请先开启实时网络";
        if (config.runsInApp && config.scritaNetworkEnabled !== false) {
          const form = new Alert();
          form.title = method + " 请求";
          form.message = endpoint;
          if (query) form.addSecureTextField("查询参数，不含 ?");
          if (field) form.addSecureTextField(field + " 完整值");
          if (body) form.addSecureTextField("JSON 正文");
          if (method === "GET") form.addAction("发送");
          else form.addDestructiveAction("确认发送");
          form.addCancelAction("取消");
          if (await form.presentAlert() === 0) {
            let i = 0;
            const r = new Request(endpoint + (query ? "?" + form.textFieldValue(i++) : ""));
            r.method = method;
            r.timeoutInterval = 8;
            const headers = body ? { "Content-Type": "application/json" } : {};
            if (field) headers[field] = form.textFieldValue(i++);
            r.headers = headers;
            if (body) r.body = form.textFieldValue(i) || "{}";
            try {
              const result = await r.loadString();
              status = "HTTP " + r.response.statusCode;
              detail = result.length + " 个字符";
              try {
                const object = JSON.parse(result);
                if (Array.isArray(object)) detail = object.length + " 条记录";
                else if (object && typeof object === "object") detail = Object.keys(object).length + " 个字段";
              } catch (_) {}
            } catch (e) { status = "请求失败"; detail = e.message; }
          } else { status = "已取消"; detail = "未发送请求"; }
        }
        line(status, 19, "#FFFFFF");
        w.addSpacer(8);
        line(detail, 12, "#BBBBBB");
        if (config.runsInWidget) Script.setWidget(w);
        else await w.presentMedium();
        Script.complete();
        """
    }
}
