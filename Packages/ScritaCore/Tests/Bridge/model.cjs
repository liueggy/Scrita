// Loopback fixture for the real URLSession client. Uses a throwaway port and no provider credentials.
const http = require("node:http");
const assert = require("node:assert/strict");
const counts = {};
const usage = { prompt_tokens: 30, completion_tokens: 8 };
const call = (id, name, args) => ({
  id,
  type: "function",
  function: { name, arguments: JSON.stringify(args) },
});
const stream = (res, events) => {
  res.writeHead(200, { "Content-Type": "text/event-stream; charset=utf-8" });
  for (const obj of events) res.write("data: " + JSON.stringify(obj) + "\n\n");
  res.end("data: [DONE]\n\n");
};
const server = http.createServer(async (req, res) => {
  const json = (body, status = 200) => {
    res.writeHead(status, { "Content-Type": "application/json" });
    res.end(JSON.stringify(body));
  };
  const reply = (message, finish_reason = "stop") => json({ choices: [{ message, finish_reason }], usage });
  try {
    assert.equal(req.url, "/v1/chat/completions");
    assert.equal(req.headers.authorization, "Bearer fixture-only");
    let raw = "";
    req.setEncoding("utf8");
    for await (const part of req) raw += part;
    const { model, messages, tools } = JSON.parse(raw);
    const n = (counts[model] = (counts[model] || 0) + 1);
    assert.doesNotMatch(raw, /HIDDEN_TOKEN/);
    if (model === "disabled") {
      assert.equal(n, 1);
      assert.equal(tools, undefined);
      return reply({ content: "无需工具" });
    }
    if (n === 1) {
      assert.deepEqual(
        tools.map((t) => t.function.name),
        ["scrita_read", "scrita_present"],
      );
      const resources = tools[0].function.parameters.properties.resource.enum;
      assert.equal(resources.includes("preview-report"), model === "read");
      assert.ok(resources.includes("session-login"));
      assert.ok(resources.includes("lock-screen"));
      if (model === "read") {
        const event = (calls) => ({ choices: [{ delta: { tool_calls: calls } }] });
        return stream(res, [
          event([
            {
              index: 0,
              id: "ticket_a",
              type: "function",
              function: { name: "scrita_read", arguments: '{"resource":"preview-' },
            },
            {
              index: 1,
              id: "ticket_b",
              type: "function",
              function: { name: "scrita_read", arguments: '{"resou' },
            },
          ]),
          event([
            { index: 1, function: { arguments: 'rce":"session-login"}' } },
            { index: 0, function: { arguments: 'report"}' } },
          ]),
          { choices: [{ delta: {}, finish_reason: "tool_calls" }] },
          { choices: [], usage },
        ]);
      }
      if (model === "present")
        return reply(
          {
            content: null,
            tool_calls: [
              call("q", "scrita_present", {
                title: "选择布局",
                choices: ["圆形", "矩形"],
                actions: ["inline", "unknown"],
              }),
            ],
          },
          "tool_calls",
        );
      if (model === "compat") return json({ error: { message: "unsupported tools" } }, 422);
      if (model === "private")
        return reply(
          { content: null, tool_calls: [call("t", "scrita_read", { resource: "preview-report" })] },
          "tool_calls",
        );
      if (model === "repeat")
        return reply(
          { content: null, tool_calls: [call("t", "scrita_read", { resource: "lock-screen" })] },
          "tool_calls",
        );
      if (model === "bad")
        return reply(
          { content: null, tool_calls: [call("t", "run_JS", { code: "unknown()" })] },
          "tool_calls",
        );
    }
    assert.equal(n, 2);
    assert.equal(tools, undefined);
    if (model === "compat") return reply({ content: "兼容回复" });
    if (model === "repeat")
      return reply(
        { content: null, tool_calls: [call("t2", "scrita_read", { resource: "request" })] },
        "tool_calls",
      );
    assert.equal(model, "read");
    assert.deepEqual(
      messages.map((m) => m.role),
      ["system", "user", "assistant", "tool", "tool"],
    );
    assert.equal(messages[2].tool_calls[1].id, "ticket_b");
    assert.equal(messages[3].tool_call_id, "ticket_a");
    assert.match(messages[3].content, /accessoryInline/);
    assert.match(messages[3].content, /401/);
    assert.equal(messages[4].tool_call_id, "ticket_b");
    assert.match(messages[4].content, /addSecureTextField/);
    const content =
      '先选后续方向。\n~~~scrita-ui\n{"title":"授权方式","choices":["令牌","网页"],"actions":["settings"]}\n~~~'.replaceAll(
        "~~~",
        String.fromCharCode(96).repeat(3),
      );
    return stream(res, [
      { choices: [{ delta: { content: content.slice(0, 6) } }] },
      { choices: [{ delta: { content: content.slice(6) }, finish_reason: "stop" }] },
      { choices: [], usage },
    ]);
  } catch (e) {
    console.error(e.message);
    json({ error: { message: "fixture assertion failed" } }, 500);
  }
});
server.listen(0, "127.0.0.1", () => console.log(server.address().port));
setTimeout(() => process.exit(2), 30000).unref();
