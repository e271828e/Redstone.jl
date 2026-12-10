// Load the stand-in page on a server, and report what the framed inspector does.
const { chromium } = require("playwright-core");
const fs = require("fs");
const [base, label, out, touch] = process.argv.slice(2);

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1280, height: 900 } });
  const log = [];
  page.on("console", (m) => log.push(`console.${m.type()}: ${m.text()}`.slice(0, 300)));
  page.on("pageerror", (e) => log.push(`pageerror: ${e.message}`.slice(0, 300)));
  page.on("requestfailed", (r) => log.push(`failed: ${r.url()} ${r.failure()?.errorText}`));
  page.on("response", (r) => { if (/\.json|\/ws/.test(r.url())) log.push(`response: ${r.status()} ${r.url()}`); });
  page.on("websocket", (ws) => {
    log.push(`ws open attempt: ${ws.url()}`);
    ws.on("framesent", (f) => log.push(`ws sent (${ws.url()}): ${String(f.payload).slice(0, 120)}`));
    ws.on("framereceived", (f) => log.push(`ws received (${ws.url()}): ${String(f.payload).slice(0, 120)}`));
    ws.on("socketerror", (e) => log.push(`ws error (${ws.url()}): ${e}`));
    ws.on("close", () => log.push(`ws closed: ${ws.url()}`));
  });

  await page.goto(`${base}/tutorial/aircraft/`);
  const frame = page.frames().find((f) => f.url().includes("/inspector/"));
  await page.waitForTimeout(3000);
  const text = async () => (await frame.locator("body").innerText()).replace(/\s+/g, " ");
  const before = await text();
  log.push(`outer history length on load: ${await page.evaluate(() => history.length)}`);
  log.push(`frame url: ${frame.url()}`);
  log.push(`frame text (first 500): ${before.slice(0, 500)}`);
  await page.screenshot({ path: `${out}/${label}_1_loaded.png` });

  // The keyboard: click the canvas's blank corner inside the frame, then the rate key and the help key.
  const box = await page.locator("iframe").boundingBox();
  await page.mouse.click(box.x + box.width * 0.42, box.y + box.height * 0.3);
  await page.keyboard.press("c");
  await page.waitForTimeout(500);
  log.push(`after "c": status ${(await text()).match(/(tier|rate) colors/)?.[0]}`);
  await page.keyboard.press("?");
  await page.waitForTimeout(800);
  log.push(`after "?": frame url ${frame.url()}`);
  await page.screenshot({ path: `${out}/${label}_2_help.png` });
  await page.keyboard.press("Escape");
  await page.waitForTimeout(500);
  log.push(`after Escape: frame url ${frame.url()}; outer scrollY ${await page.evaluate(() => window.scrollY)}; outer history length ${await page.evaluate(() => history.length)}`);

  // The side panes collapsed, which is what a frame this narrow wants.
  for (const pane of ["tree", "detail"]) await frame.locator(`button.collapse[data-pane=${pane}]`).click();
  await frame.locator("button", { hasText: "Fit" }).first().click().catch(() => {});
  await page.waitForTimeout(500);
  await page.screenshot({ path: `${out}/${label}_3_collapsed.png` });
  log.push(`prefs kept in: ${await frame.evaluate(() => Object.keys(localStorage).join(", "))}`);

  // On the watcher's server, a saved file makes it send its reload message.
  if (touch) {
    const now = new Date();
    fs.utimesSync(touch, now, now);
    await page.waitForTimeout(3000);
    const f2 = page.frames().find((f) => f.url().includes("/inspector/"));
    log.push(`after a save: frame text (first 200): ${f2 ? (await f2.locator("body").innerText()).replace(/\s+/g, " ").slice(0, 200) : "no frame"}`);
    await page.screenshot({ path: `${out}/${label}_4_after_save.png` });
  }
  console.log(log.join("\n"));
  await browser.close();
})();
