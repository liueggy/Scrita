// Runs the actual Swift-exported shim and templates with deterministic native callbacks.
const vm = require("node:vm");
const assert = require("node:assert/strict");
const input = JSON.parse(require("node:fs").readFileSync(0, "utf8"));
const results = [];
async function run(code, options = {}) {
  const {
    app = false,
    family = "medium",
    parameter = "",
    query = {},
    action = null,
    previous = {},
    respond,
    fetch,
  } = options;
  const context = vm.createContext({
    __scritaScriptName: "Demo",
    __scritaIsDark: true,
    __scritaInitialFiles: previous.files,
    __scritaInitialKV: previous.kv,
    __scritaLog() {},
    __scritaPresent: (raw) => JSON.stringify(respond ? respond(JSON.parse(raw)) : { index: -1, values: [] }),
    __scritaFetch: (raw) => JSON.stringify(fetch ? fetch(JSON.parse(raw)) : { error: "Offline" }),
    config: { widgetFamily: family, runsInApp: app, runsInWidget: !app },
    args: { widgetParameter: parameter, widgetAction: action, queryParameters: query },
  });
  vm.runInContext(input.bridge, context);
  await vm.runInContext("(async () => {\n" + code + "\n})()", context, { timeout: 3000 });
  const result = JSON.parse(context.__scritaCollectResult());
  assert.ok(result.widget);
  assert.ok(result.completed);
  results.push(result);
  return result;
}

async function test() {
  for (const tpl of input.templates) {
    for (const family of input.families) {
      for (const app of [true, false]) {
        const { widget } = await run(tpl.code, { family, app, parameter: tpl.parameter });
        if (!family.startsWith("accessory")) continue;
        const round = family === "accessoryCircular";
        const inline = family === "accessoryInline";
        const gauge = round && ["专注计数", "习惯打卡", "年度进度", "GitHub 热力", "电量"].includes(tpl.name);
        let lines = widget.children;
        if (gauge) {
          assert.equal(lines.length, 1);
          assert.equal(lines[0].type, "progress");
          const meter = lines[0].payload;
          assert.equal(meter.style, "circular");
          assert.ok(meter.value >= 0 && meter.value <= 100);
          assert.ok(meter.size.width + 2 * widget.padding.leading + meter.thickness <= 80);
          lines = meter.children;
        }
        assert.equal(lines.length, inline ? 1 : round ? 2 : 3, tpl.name + " · " + family);
        assert.equal(widget.addAccessoryWidgetBackground, round);
        assert.match(widget.url, /^scriptable:\/\/\/run/);
        for (const { type, payload } of lines) {
          assert.equal(type, "text");
          assert.equal(payload.lineLimit, 1);
          assert.ok(payload.text.length > 0);
          if (round || inline) assert.equal(payload.alignment, "center");
        }
      }
    }
  }
  for (const family of input.families) {
    const { widget } = await run(input.starter, { family, query: { action: "inc" } });
    if (family.startsWith("accessory")) {
      assert.match(widget.url, /action=inc$/);
      assert.match(widget.children[family === "accessoryInline" ? 0 : 1].payload.text, /1$/);
      if (family === "accessoryInline") assert.match(widget.children[0].payload.text, /… · 1/);
    }
  }
  const template = (name) => input.templates.find((t) => t.name === name).code;
  const inc = await run(template("专注计数"), {
    family: "accessoryCircular",
    app: true,
    query: { action: "inc" },
  });
  assert.equal(inc.widget.children[0].payload.value, 12.5);
  const server = template("服务器监控");
  const sgp = await run(server, {
    app: true,
    parameter: "node=tokyo",
    respond(form) {
      assert.equal(form.actions[1].title, "切换到 SGP");
      assert.equal(form.cancel, "取消");
      return { index: 1, values: [] };
    },
  });
  const persisted = await run(server, { parameter: "node=tokyo", previous: sgp });
  assert.match(JSON.stringify(persisted.widget), /NODE \/ SGP/);
  const changed = await run(server, { parameter: "node=tokyo", previous: persisted, query: { node: "usw" } });
  assert.match(JSON.stringify(changed.widget), /NODE \/ US-W/);
  const account = template("GitHub 账户");
  const auth = {
    app: true,
    respond(form) {
      assert.equal(form.fields[0].secure, true);
      return { index: 0, values: ["test-only"] };
    },
  };
  const login = await run(account, {
    ...auth,
    fetch(req) {
      assert.equal(req.url, "https://api.github.com/user");
      assert.equal(req.headers.Authorization, "Bearer test-only");
      return { statusCode: 200, body: JSON.stringify({ login: "octo", public_repos: 9, followers: 6 }) };
    },
  });
  assert.match(JSON.stringify(login.widget), /@octo/);
  assert.doesNotMatch(JSON.stringify([login.widget, login.files]), /test-only/);
  assert.deepEqual(Object.values(login.kv), ["test-only"]);
  for (const family of input.families.filter((x) => x.startsWith("accessory"))) {
    const lock = await run(account, { previous: login, family });
    assert.doesNotMatch(JSON.stringify(lock.widget), /octo|test-only/);
    assert.match(JSON.stringify(lock.widget), /已连接/);
  }
  const hidden = await run(account, { previous: login, action: { id: "visibility", isOn: false } });
  assert.doesNotMatch(JSON.stringify(hidden.widget), /octo/);
  assert.match(JSON.stringify(hidden.widget), /"isOn":false/);
  const logout = await run(account, { previous: hidden, action: { id: "logout" } });
  assert.deepEqual(logout.kv, {});
  assert.doesNotMatch(JSON.stringify(logout.files), /octo/);
  const denied = await run(account, { ...auth, fetch: () => ({ statusCode: 401, body: "{}" }) });
  assert.deepEqual(denied.kv, {});
  assert.match(JSON.stringify(denied.widget), /HTTP 401/);
  const offline = await run(account, auth);
  assert.deepEqual(offline.kv, {});
  assert.match(JSON.stringify(offline.widget), /OFFLINE/);
  const cancelled = await run(account, { app: true });
  assert.deepEqual(cancelled.kv, {});
  assert.match(JSON.stringify(cancelled.widget), /GUEST/);
  let submissions = 0;
  const send = (req) => {
    submissions++;
    assert.equal(req.url, "https://example.org/login?foo=bar");
    assert.equal(req.method, "POST");
    assert.equal(req.headers.Authorization, "Bearer example");
    assert.equal(req.headers["Content-Type"], "application/json");
    assert.equal(req.body, '{"name":"demo"}');
    return { statusCode: 201, body: '{"ok":true}' };
  };
  await run(input.recipe, { fetch: send });
  await run(input.recipe, { app: true, fetch: send });
  assert.equal(submissions, 0);
  const sent = await run(input.recipe, {
    app: true,
    fetch: send,
    respond(form) {
      assert.equal(form.fields.length, 3);
      assert.ok(form.fields.every((f) => f.secure));
      return { index: 0, values: ["foo=bar", "Bearer example", '{"name":"demo"}'] };
    },
  });
  assert.equal(submissions, 1);
  assert.match(JSON.stringify(sent.widget), /HTTP 201/);
  let dialogs = 0,
    requests = 0;
  const custom = await run(
    `
    const a = new Alert(); a.addTextField("Name", "guest"); a.addSecureTextField("Password");
    a.addDestructiveAction("Submit"); a.addCancelAction("Cancel");
    if (await a.present() !== 0) throw Error("form");
    const req = new Request("https://example.org/login");
    req.method = "post"; req.headers = {"Content-Type":"application/json"};
    req.body = JSON.stringify([a.textFieldValue(0), a.textFieldValue(1)]);
    const data = await req.loadJSON();
    if (req.response.headers["X-Test"] !== "ok") throw Error("headers");
    const w = new ListWidget(); w.addText(data.user).url = "https://example.org";
    const image = new Request("https://example.org/logo");
    image.headers = {Authorization: "Bearer example"}; image.timeoutInterval = 3;
    w.addImage(await image.loadImage()).url = "scriptable:///run/?id=1";
    const web = new WebView(); await web.loadURL("https://example.org"); await web.present();
    await Safari.openInApp("https://example.org/info");
    Script.setWidget(w); Script.complete();
  `,
    {
      respond(form) {
        dialogs++;
        if (dialogs > 1) {
          assert.match(form.url, /^https:/);
          return { index: 0, values: [] };
        }
        assert.equal(form.actions[0].destructive, true);
        assert.equal(form.fields[0].value, "guest");
        return { index: 0, values: ["demo", "secret"] };
      },
      fetch(req) {
        requests++;
        if (req.image) {
          assert.equal(req.timeout, 3);
          assert.equal(req.headers.Authorization, "Bearer example");
          return { statusCode: 200, body: "AQID" };
        }
        assert.equal(req.method, "POST");
        assert.deepEqual(JSON.parse(req.body), ["demo", "secret"]);
        return { statusCode: 200, headers: { "X-Test": "ok" }, body: '{"user":"demo"}' };
      },
    },
  );
  assert.equal(dialogs, 3);
  assert.equal(requests, 2);
  assert.equal(custom.widget.children[0].payload.text, "demo");
  assert.equal(custom.widget.children[1].payload.remoteDataBase64, "AQID");
  process.stdout.write(JSON.stringify(results));
}
test().catch((err) => {
  console.error(err);
  process.exitCode = 1;
});
