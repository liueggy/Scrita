const { chromium } = require("playwright");
const assert = require("node:assert/strict");
(async () => {
  const browser = await chromium.launch({ executablePath: process.env.CHROMIUM_PATH || undefined });
  try {
    const page = await browser.newPage({ viewport: { width: 1366, height: 880 } });
    const errors = [];
    page.on("pageerror", (e) => errors.push(e.message));
    const path = require("node:path").resolve(__dirname, "../../build/preview/index.html");
    await page.route("http://scrita.test/**", (route) =>
      route.fulfill({ path, contentType: "text/html; charset=utf-8" }),
    );
    await page.goto("http://scrita.test/");
    page.setDefaultTimeout(5000);
    const click = (sel) => page.locator(sel).click(),
      select = (i) => page.locator("nav button").nth(i).click(),
      widget = () => page.locator("#widget").innerText();
    const text = async (needle) =>
      assert.ok((await widget()).includes(needle), needle + " not in " + (await widget()));
    await text("TOKYO");
    await click("#widget button");
    await text("SGP");
    await click("#run");
    await page.getByText("切换到 US-W").click();
    await text("US-W");
    await click("#forms");
    await click("#run");
    assert.equal(await page.locator("dialog").isVisible(), false);
    await click("#forms");
    await click("#reset");
    await text("TOKYO");
    await select(1);
    await click("#run");
    await page.locator("dialog input").fill("2030-06-20");
    await click("dialog .primary");
    await text("2030-06-20");
    await select(2);
    await page.locator("#widget").getByText("+1").click();
    await page.getByText("沙盒", { exact: true }).click();
    assert.match(await page.locator("pre").innerText(), /n.{1,3}:1/);
    await select(4);
    await click("#widget .ctl:first-child");
    await click("dialog .primary");
    await text("scrita-demo");
    await click("#widget .ctl:nth-child(2)");
    await text("资料已隐藏");

    await click("#widget .ctl:first-child");
    await text("未登录");
    await select(5);
    await page.locator("#widget").getByText("SLEEP").click();
    await text("1/3");
    await select(6);
    await click("#widget button");
    await select(7);
    await click("#run");
    await page.locator("dialog input").fill("example");
    await click("dialog .primary");
    await text("EXAMPLE");
    await select(8);
    await click("#widget button");
    await text("THRESHOLD 30%");
    await select(3);
    await click("#widget button");
    await text("USD/CNY");
    await page.route("https://open.er-api.com/**", (route) =>
      route.fulfill({ status: 200, json: { rates: { CNY: 7.12, JPY: 20.13 } } }),
    );
    await click("#net");
    await click("#refresh");
    await page.getByText("LIVE", { exact: true }).waitFor();
    console.log("Interactive flows passed");
    await click("#net");
    await page.goto("http://scrita.test/?demo=lock");
    await page.locator(".wave").waitFor();
    await page.locator(".choices").waitFor();
    assert.ok(await page.locator(".assistantTurn .primary").isDisabled());
    await click(".choices button:last-child");
    await click(".assistantTurn .primary");
    await page.locator("#stage.lock.inline").waitFor();
    await page.locator(".choices.multi").waitFor();
    await click(".choices button:first-child");
    await click(".choices button:nth-child(2)");
    await click(".assistantTurn .primary");
    await page.locator(".recap").waitFor();
    assert.equal(await page.locator("#actions").isChecked(), false);
    assert.equal(await page.locator("#forms").isChecked(), true);
    assert.equal(await page.locator("#stage.dark").count(), 0);
    await click(".assistantTurn .soft");
    await click("#actions");
    await click("#widget");
    await text("SGP");
    await click("#locks button:nth-child(2)");
    await page.locator("#widget").press("Enter");
    await text("US-W");
    await select(2);
    const meter = page.locator("#widget .gauge");
    assert.equal(await meter.getAttribute("aria-valuenow"), "0");
    await click("#widget");
    await text("1/8");
    assert.equal(await meter.getAttribute("aria-valuenow"), "13");
    await select(4);
    await page.locator("#sizes button").nth(1).click();
    await click("#widget .ctl:first-child");
    await click("dialog .primary");
    await text("scrita-demo");
    await page.locator("#sizes button").nth(3).click();
    await text("已连接");
    assert.doesNotMatch(await widget(), /scrita-demo|fixture-only/);
    await page.emulateMedia({ reducedMotion: "reduce" });
    await click("#showChat");
    await page.locator(".choices").waitFor();
    assert.equal(await page.locator(".wave").count(), 0);
    await click("#showSettings");
    console.log("Guided choices, lock actions, privacy and reduced motion passed");
    const issues = [];
    for (const width of [320, 390, 700, 768, 945, 1140, 1550]) {
      await page.setViewportSize({ width, height: 840 });
      for (let i = 0; i < 9; i++) {
        if (width > 700) await select(i);
        else await page.selectOption("#mobile", String(i));
        for (let j = 0; j < 6; j++) {
          await page.evaluate((j) => {
            const controls = document.querySelectorAll((j < 3 ? "#sizes" : "#locks") + " button");
            controls[j < 3 ? j : j - 3].click();
          }, j);
          await page.waitForFunction(() => !document.querySelector("#mode").innerText.includes("运行中"));
          const invalid = await page.evaluate((j) => {
            const $ = (s) => document.querySelector(s);
            const w = $("#widget"),
              stage = $("#stage");
            const box = w.getBoundingClientRect();
            const problems = [];
            if (document.documentElement.scrollWidth > innerWidth + 1)
              problems.push("horizontal page overflow");
            if (
              w.scrollWidth > w.clientWidth + 2 ||
              w.scrollHeight > w.clientHeight + 2 ||
              box.width > stage.clientWidth
            )
              problems.push("widget overflow");
            if ($("#mode").textContent === "运行失败") problems.push("script failed");
            if (j >= 3) {
              const clock = $("#clock").getBoundingClientRect();
              if (box.bottom > $("#locks").getBoundingClientRect().top) problems.push("picker overlap");
              if (j === 5 ? box.bottom > clock.top : box.top < clock.bottom) problems.push("clock overlap");
              for (const el of w.querySelectorAll(".txt"))
                if (el.scrollWidth > el.clientWidth + 1) problems.push("clipped text: " + el.textContent);
            }
            return problems;
          }, j);
          if (invalid.length) issues.push([width, i, j, invalid]);
        }
      }
    }
    assert.deepEqual(errors, []);
    assert.deepEqual(issues, []);
    console.log("378 responsive template and size combinations passed");
  } finally {
    await browser.close();
  }
})().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
