// Tests the controller page in a headless, phone-size Edge with touch, against a running game.
//   node tools/web/test_page.mjs <address of the game> <folder for screenshots and log>
// The game must run in its test room: GMPHONE_SERVE=1 (tools/windows/run_task.ps1 -Serve, or GMPHONE_SERVE=1 bash
// tools/mac/run_mac.sh 300 0). It closes the game at the end. With http://127.0.0.1:8321 the page counts as secure and the
// tilt test runs; with http://192.168.x.x:8321 it checks that everything else works without HTTPS, as on a real phone.
import { spawn, spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";

const base = process.argv[2].replace(/\/$/, ""), out = process.argv[3];
const CODE = "TEST", sleep = (ms) => new Promise((r) => setTimeout(r, ms));
fs.mkdirSync(out, { recursive: true });
const lines = [];
const SLOW = 6;   // how much longer to wait on a busy machine; a quick one never notices
let pass = 0, fail = 0;
const t0 = Date.now();
const log = (t) => { t = ((Date.now() - t0) / 1000).toFixed(1).padStart(6) + " " + t; console.log(t); lines.push(t); };
const check = (name, ok, detail) => { ok ? pass++ : fail++; log((ok ? "PASS " : "FAIL ") + name + (detail === undefined ? "" : "  (" + JSON.stringify(detail) + ")")); return ok; };

// ---- the browser ----
const port = 9500 + Math.floor(Math.random() * 80), profile = path.resolve(out, "profile");
const edge = spawn("C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe", ["--headless=new", `--remote-debugging-port=${port}`, `--user-data-dir=${profile}`,
  "--no-first-run", "--mute-audio", "--disable-background-timer-throttling", "about:blank"], { stdio: "ignore" });
async function finish() {
  fs.writeFileSync(path.join(out, "log.txt"), lines.join("\n") + "\n");
  try {
    const v = await (await fetch(`http://127.0.0.1:${port}/json/version`, { signal: AbortSignal.timeout(3000) })).json(), b = new WebSocket(v.webSocketDebuggerUrl);
    await Promise.race([sleep(3000), new Promise((r) => { b.onopen = () => b.send('{"id":1,"method":"Browser.close"}'); b.onclose = r; b.onerror = r; })]);
  } catch { /* closed already */ }
  await sleep(800);
  // Edge can relaunch itself: the process that still listens on our own port is ours
  const left = (spawnSync("netstat", ["-ano", "-p", "tcp"], { encoding: "utf8" }).stdout || "").split("\n").map((l) => l.trim().split(/\s+/)).find((c) => c[1] === `127.0.0.1:${port}` && c[3] === "LISTENING");
  if (left) spawnSync("taskkill", ["/PID", left[4], "/T", "/F"]);
  edge.kill();
  for (let i = 0; i < 20; i++) { await sleep(500); try { fs.rmSync(profile, { recursive: true, force: true }); break; } catch { /* Edge is still closing */ } }
  process.exit(fail ? 1 : 0);
}
setTimeout(() => { check("the whole test in 15 minutes", false); finish(); }, 900000);

async function newPhone(width, height) {
  let made;
  for (let i = 0; i < 200 && !made; i++) { await sleep(200); try { made = await (await fetch(`http://127.0.0.1:${port}/json/new?about:blank`, { method: "PUT" })).json(); } catch { /* starting */ } }
  const ws = new WebSocket(made.webSocketDebuggerUrl), waiting = new Map();
  await new Promise((r) => { ws.onopen = r; });
  let n = 0;
  const p = { errors: [], width, height };
  ws.onmessage = (m) => {
    const d = JSON.parse(m.data);
    if (d.id) { waiting.get(d.id)?.(d); waiting.delete(d.id); }
    if (d.method === "Runtime.exceptionThrown") p.errors.push(d.params.exceptionDetails.exception?.description || d.params.exceptionDetails.text);
    if (d.method === "Log.entryAdded" && d.params.entry.level === "error") p.errors.push(d.params.entry.text + " " + (d.params.entry.url || ""));
  };
  p.cdp = (method, params = {}) => new Promise((r) => { const i = ++n; waiting.set(i, (d) => { if (d.error) log("INFO " + method + ": " + d.error.message); r(d.result || {}); }); ws.send(JSON.stringify({ id: i, method, params })); });
  p.js = async (expression) => {
    const r = await p.cdp("Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true, userGesture: true });
    if (r.exceptionDetails) throw new Error(expression + ": " + (r.exceptionDetails.exception?.description || r.exceptionDetails.text));
    return r.result?.value;
  };
  p.until = async (expression, ms = 6000) => { const t = Date.now(); while (Date.now() - t < ms * SLOW) { if (await p.js(expression).catch(() => false)) return true; await sleep(50); } return false; };
  p.shot = async (name) => { const r = await p.cdp("Page.captureScreenshot", { format: "png" }); if (r.data) fs.writeFileSync(path.join(out, name + ".png"), Buffer.from(r.data, "base64")); };
  p.size = (w, h) => {
    p.width = w; p.height = h;
    return p.cdp("Emulation.setDeviceMetricsOverride", { width: w, height: h, deviceScaleFactor: 2, mobile: true, screenOrientation: w > h ? { type: "landscapePrimary", angle: 90 } : { type: "portraitPrimary", angle: 0 } });
  };
  p.touch = (type, ...points) => p.cdp("Input.dispatchTouchEvent", { type, touchPoints: points.map(([x, y], id) => ({ x, y, id })) });
  /// A second finger, made in the page: DevTools can only lift all its fingers at once
  p.finger = (type, x, y) => p.js(`document.elementFromPoint(${x}, ${y}).dispatchEvent(new PointerEvent("${type}", { pointerId: 60, bubbles: true, cancelable: true, clientX: ${x}, clientY: ${y} }))`);
  p.center = (selector, fx = 0.5, fy = 0.5) => p.js(`(() => { const r = document.querySelector(${JSON.stringify(selector)}).getBoundingClientRect(); return [r.left + r.width * ${fx}, r.top + r.height * ${fy}]; })()`);
  p.tap = async (selector) => { const c = await p.center(selector); await p.touch("touchStart", c); await sleep(30); await p.touch("touchEnd"); };
  /// What the game reads from this phone
  p.game = async () => JSON.parse(await p.js(`new Promise((ok) => { const f = (d) => { PhoneController.off("message:state", f); ok(JSON.stringify(d)); }; PhoneController.on("message:state", f); PhoneController.send("do", "state"); setTimeout(() => ok("null"), ${3000 * SLOW}); })`));
  p.gameUntil = async (test, ms = 4000) => { const t = Date.now(); let g; while (Date.now() - t < ms * SLOW) { g = await p.game(); if (g && test(g)) return g; await sleep(60); } return null; };
  p.page = async (i) => { await p.js(`window.gotLayout = false; PhoneController.on("layout", () => { window.gotLayout = true; }); PhoneController.send("page", ${i})`); const ok = await p.until("window.gotLayout"); await sleep(120); return ok; };
  await p.cdp("Runtime.enable"); await p.cdp("Page.enable"); await p.cdp("Log.enable");
  await p.cdp("Emulation.setTouchEmulationEnabled", { enabled: true, maxTouchPoints: 5 });
  await p.cdp("Emulation.setUserAgentOverride", { userAgent: "Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/141.0.0.0 Mobile Safari/537.36" });
  await p.cdp("Page.addScriptToEvaluateOnNewDocument", { source: "window.buzzes = []; navigator.vibrate = (p) => { window.buzzes.push(p); return true; }; window.locks = []; if (navigator.wakeLock) { const ask = navigator.wakeLock.request.bind(navigator.wakeLock); navigator.wakeLock.request = async (k) => { const l = await ask(k); window.locks.push(l); return l; }; }" });
  await p.size(width, height);
  return p;
}
const controls = (g) => g.controls;

try {
  const a = await newPhone(390, 844);

  // ---- joining ----
  await a.cdp("Page.navigate", { url: base + "/" });
  let began = Date.now();
  check("the join screen", await a.until("!document.getElementById('join').hidden", 20000));
  log("INFO after " + (Date.now() - began) + " ms");
  check("without a code in the address it asks for one", await a.js("!document.getElementById('code-row').hidden"));
  await a.js("document.getElementById('code').value = 'nope'; document.getElementById('name').value = 'Zoë'; document.getElementById('join').requestSubmit()");
  check("a wrong code is explained", await a.until("document.getElementById('join-error').textContent.includes(\"isn't right\") && !document.getElementById('join').hidden"));
  await a.shot("join_wrong_code");
  await a.cdp("Page.navigate", { url: base + "/" + CODE.toLowerCase() });
  check("with the code in the address it only asks the name", await a.until("!document.getElementById('join').hidden && document.getElementById('code-row').hidden"));
  await a.js("document.getElementById('name').value = ''");
  await a.center("#name").then((c) => a.touch("touchStart", c));
  await a.touch("touchEnd");
  await a.cdp("Input.insertText", { text: "Zoë" });
  await a.shot("join");
  await a.tap("#join button");
  check("joined", await a.until("PhoneController.state === 'joined' && PhoneController.layout && !document.getElementById('stage').hidden"));
  const secure = await a.js("PhoneController.secure");
  log("INFO secure page: " + secure);
  let g = await a.game();
  check("the game knows the name", g.name === "Zoë", g.name);
  check("the game knows what the phone can do", g.can_vibrate === true && g.can_tilt === secure, [g.can_vibrate, g.can_tilt]);

  // ---- stick and buttons, upright (turned a quarter) and sideways ----
  await a.page(0);
  for (const [name, w, h] of [["upright", 390, 844], ["sideways", 844, 390], ["small", 320, 568], ["tablet", 1024, 768]]) {
    await a.size(w, h);
    await sleep(250);
    await a.shot("gamepad_" + name);
    const turned = h > w, [sx, sy] = await a.center(".stick"), [bx, by] = await a.center(".button:nth-of-type(2)");
    const outside = await a.js("[...document.querySelectorAll('.c')].filter((e) => { const r = e.getBoundingClientRect(); return r.left < -1 || r.top < -1 || r.right > innerWidth + 1 || r.bottom > innerHeight + 1; }).length");
    check(name + ": every control is on the screen", outside === 0, outside);
    const before = (await a.game()).controls.a.presses;
    await a.touch("touchStart", [sx, sy]);
    const right = turned ? [sx, sy + 200] : [sx + 200, sy];   // "right" as the player sees it
    await a.touch("touchMove", right);
    g = await a.gameUntil((q) => controls(q).move.x > 0.95);
    check(name + ": stick to the right", !!g && Math.abs(g.controls.move.y) < 0.15, g && g.controls.move);
    await a.finger("pointerdown", bx, by);
    g = await a.gameUntil((q) => controls(q).a.down);
    check(name + ": a second finger on A, the stick stays", !!g && g.controls.move.x > 0.95 && g.controls.a.presses === before + 1, g && g.controls);
    await a.finger("pointerup", bx, by);
    g = await a.gameUntil((q) => !controls(q).a.down);
    check(name + ": A let go", !!g);
    await a.touch("touchEnd");
    g = await a.gameUntil((q) => controls(q).move.x === 0);
    check(name + ": the stick comes back to the middle", !!g);
  }
  await a.size(390, 844);
  await sleep(200);
  const before = (await a.game()).controls.b.presses;   // the game may have been tested before
  for (let i = 0; i < 5; i++) { await a.js(`(() => { const e = document.querySelectorAll(".button")[1], r = e.getBoundingClientRect(), o = { pointerId: 50, bubbles: true, cancelable: true, clientX: r.left + 20, clientY: r.top + r.height / 2 }; e.dispatchEvent(new PointerEvent("pointerdown", o)); e.dispatchEvent(new PointerEvent("pointerup", o)); })()`); await sleep(60); }
  g = await a.gameUntil((q) => controls(q).b.presses >= before + 5);
  check("five taps shorter than a millisecond all arrive", !!g && g.controls.b.presses === before + 5, g ? g.controls.b.presses - before : await a.game());
  const [x1, y1] = await a.center(".button:nth-of-type(2)"), [x2, y2] = await a.center(".button:nth-of-type(3)");
  await a.touch("touchStart", [x1, y1]);
  await sleep(50);
  await a.touch("touchMove", [x2, y2]);
  g = await a.gameUntil((q) => controls(q).b.down);
  check("a thumb slides from A to B", !!g && !g.controls.a.down);
  await a.touch("touchEnd");

  // ---- d-pad ----
  await a.page(1);
  await a.size(844, 390);
  await sleep(200);
  await a.shot("dpad");
  await a.touch("touchStart", await a.center(".dpad", 0.9, 0.1));
  g = await a.gameUntil((q) => controls(q).dpad.down);
  check("d-pad up and right", !!g && g.controls.dpad.x === 1 && g.controls.dpad.y === -1, g && g.controls.dpad);
  await a.touch("touchMove", await a.center(".dpad", 0.1, 0.5));
  g = await a.gameUntil((q) => controls(q).dpad.x === -1);
  check("rolls to the left", !!g && g.controls.dpad.y === 0);
  await a.touch("touchEnd");
  check("d-pad let go", !!(await a.gameUntil((q) => controls(q).dpad.x === 0 && !controls(q).dpad.down)));

  // ---- the others ----
  await a.size(390, 844);
  await a.page(2); await a.shot("buzzer");
  await a.tap(".button");
  check("buzzer", !!(await a.gameUntil((q) => controls(q).buzz.presses === 1)));
  await a.page(3); await a.shot("choices");
  await a.tap(".button:nth-of-type(3)");
  g = await a.gameUntil((q) => controls(q).choice1.presses === 1);
  check("choices", !!g && g.controls.choice0.presses === 0);

  await a.page(4); await a.shot("text");
  await a.tap(".text");
  check("the writing box opens with the keyboard", await a.until("!document.getElementById('writer').hidden && document.activeElement.id === 'writer-text'"));
  await a.cdp("Input.insertText", { text: "Sopa de ñoquis" });
  await a.shot("text_writing");
  await a.tap("#writer-send");
  g = await a.gameUntil((q) => controls(q).text.text !== "");
  check("text", !!g && g.controls.text.text === "Sopa de ñoquis", g && g.controls.text.text);

  await a.page(5);
  const ink = async () => {
    const [cx, cy] = await a.center("canvas", 0.2, 0.2);
    await a.touch("touchStart", [cx, cy]);
    for (let i = 1; i <= 20; i++) { await a.touch("touchMove", [cx + i * 8, cy + 60 * Math.sin(i / 3) + i * 4]); await sleep(8); }
    await a.touch("touchEnd");
  };
  await ink();
  await a.tap(".ink:nth-of-type(2)");
  await a.js("window.keep = document.querySelector('canvas').getBoundingClientRect().width");
  const [dx, dy] = await a.center("canvas", 0.7, 0.7);
  await a.touch("touchStart", [dx, dy]); await a.touch("touchMove", [dx + 40, dy + 40]); await a.touch("touchEnd");
  await a.shot("drawing");
  check("drawing: two strokes", !!(await a.gameUntil((q) => controls(q).draw.strokes === 2)));
  await a.size(844, 390); await sleep(250); await a.shot("drawing_sideways"); await a.size(390, 844); await sleep(250);
  await a.tap(".draw .tools button:nth-last-of-type(3)");
  check("undo", !!(await a.gameUntil((q) => controls(q).draw.strokes === 1)));

  // ---- losing the game: a reload, a locked phone ----
  await a.cdp("Page.reload");
  await sleep(400);
  check("after a reload it is back in by itself", await a.until("window.PhoneController && PhoneController.state === 'joined' && document.querySelector('canvas')"));
  await sleep(200);
  g = await a.game();
  check("as the same player, with its drawing", g.name === "Zoë" && g.controls.draw.strokes === 1 && g.log.some((t) => t.includes("is back")), g.log);
  check("the drawing is on the paper again", await a.js("(() => { const c = document.querySelector('canvas'), d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data; let n = 0; for (let i = 0; i < d.length; i += 4) if (d[i] < 100) n++; return n > 200; })()"));
  await a.tap(".draw .tools button:last-of-type");
  check("done", !!(await a.gameUntil((q) => q.log.some((t) => t.includes("finished a drawing")))));
  // ---- cards, touchpad, own page ----
  await a.page(6); await sleep(150); await a.shot("cards_upright");
  await a.size(844, 390); await sleep(250); await a.shot("cards");
  await a.tap(".card[data-card=sun]"); await a.tap(".card[data-card=snow]"); await a.tap(".card[data-card=wind]");
  await sleep(200); await a.shot("cards_chosen");
  await a.tap(".play");
  check("cards: the one that is off cannot be chosen", !!(await a.gameUntil((q) => q.log.includes("Zoë played: sun, wind"))));
  await a.size(390, 844);
  await a.page(7); await a.shot("touchpad");
  if (await a.js("!!document.getElementById('tilt-start')")) { await a.tap("#tilt-start"); await sleep(300); }   // browsers ask for tilt after a tap
  await a.touch("touchStart", await a.center(".touchpad", 0.25, 0.75));
  g = await a.gameUntil((q) => controls(q).pad.down);
  check("touchpad", !!g && Math.abs(g.controls.pad.x - 0.25) < 0.02 && Math.abs(g.controls.pad.y - 0.75) < 0.02, g && g.controls.pad);
  await a.touch("touchEnd");
  await a.cdp("DeviceOrientation.setDeviceOrientationOverride", { alpha: 0, beta: 22.5, gamma: -45 });
  if (secure) {
    g = await a.gameUntil((q) => q.tilt_x < -0.9);
    check("the screen is kept awake", await a.until("window.locks.some((l) => !l.released)"), await a.js("window.locks.length"));
    check("tilt", !!g && Math.abs(g.tilt_y - 0.5) < 0.1, g && [g.tilt_x, g.tilt_y]);
  } else {
    await sleep(600);
    g = await a.game();
    check("no tilt on a plain HTTP page, as documented", g.tilt_x === 0 && g.tilt_y === 0);
    check("no wake lock on a plain HTTP page, as documented", await a.js("!navigator.wakeLock"));
  }
  await a.page(8); await sleep(400); await a.shot("own_page");
  const [wx, wy] = await a.js("(() => { const f = document.querySelector('iframe'), o = f.getBoundingClientRect(), r = f.contentDocument.getElementById('wheel').getBoundingClientRect(); return [o.left + r.left + r.width / 2, o.top + r.top + r.height / 2]; })()");
  await a.touch("touchStart", [wx, wy - 80]);
  for (let i = 1; i <= 10; i++) { const t = i * 9 * Math.PI / 180; await a.touch("touchMove", [wx + 80 * Math.sin(t), wy - 80 * Math.cos(t)]); await sleep(35); }
  g = await a.gameUntil((q) => q.wheel > 70);
  check("a page of the game's own", !!g, g ? g.wheel : (await a.game()).wheel);
  await a.touch("touchEnd");
  check("its wheel goes back", !!(await a.gameUntil((q) => q.wheel === 0)));

  // ---- what the game sends ----
  await a.page(0);
  await a.js("window.buzzes.length = 0; PhoneController.send('do', 'vibrate')");
  check("vibration", await a.until("JSON.stringify(window.buzzes) === '[[30,20,30]]'"));
  await a.js("PhoneController.send('do', 'toast')");
  check("a short message", await a.until("!document.getElementById('toast').hidden"));
  await a.js("PhoneController.send('do', 'color')");
  check("the player's colour", await a.until("document.documentElement.style.getPropertyValue('--mine') === '#8040c0'"));
  await a.js("PhoneController.send('do', 'off')");
  check("a button goes off", await a.until("document.querySelector('.button').classList.contains('off')"));
  await a.shot("button_off_and_message");
  await a.tap(".button");
  await sleep(200);
  const was = (await a.game()).controls.a.presses;
  await a.js("PhoneController.send('do', 'on')");
  check("and on, with another text", await a.until("document.querySelector('.button span').textContent === 'GO' && !document.querySelector('.button').classList.contains('off')"));
  await a.tap(".button");
  g = await a.gameUntil((q) => controls(q).a.presses > was);
  check("only then it can be pressed", !!g && g.controls.a.presses === was + 1);
  await a.js("PhoneController.send('do', 'sprite')");
  check("a sprite of the game on a button", await a.until("[...document.querySelectorAll('.c img')].length === 2 && [...document.querySelectorAll('.c img')].every((i) => i.complete && i.naturalWidth === 64)"));
  await a.shot("sprites");

  // ---- menu, leaving, two players ----
  await a.tap("#menu");
  await a.shot("menu");
  await a.tap("#opt-name");
  await a.js("document.getElementById('writer-text').value = 'Max'; document.getElementById('writer').requestSubmit()");
  check("a new name", !!(await a.gameUntil((q) => q.name === "Max")) && await a.until("document.getElementById('who').textContent === 'Max'"));
  const b = await newPhone(412, 915);
  await b.cdp("Page.navigate", { url: base + "/" + CODE + "?phone=2" });
  await b.until("!document.getElementById('join').hidden");
  await b.js("document.getElementById('name').value = 'Bea'; document.getElementById('join').requestSubmit()");
  check("a second player", await b.until("PhoneController.state === 'joined' && PhoneController.player.index === 1"));
  await b.js("PhoneController.send('do', 'kick')");
  check("taken out of the game", await b.until("document.getElementById('notice-title').textContent.includes('taken out')"));
  await b.shot("kicked");
  await a.cdp("Page.bringToFront");   // a tab in the background is slowed down and takes no touches
  await a.js("document.getElementById('menu').click(); document.getElementById('opt-leave').click()");
  check("leaving", await a.until("document.getElementById('notice-title').textContent.includes('You left')"));
  await a.cdp("Page.navigate", { url: base + "/" + CODE });
  check("joining again asks, with the old name", await a.until("!document.getElementById('join').hidden && document.getElementById('name').value === 'Max'"));
  await a.tap("#join button");
  await a.until("PhoneController.state === 'joined'");

  // ---- a locked phone: Edge freezes the page as Android does. Last, because Edge takes no screenshots of a page after that
  await a.cdp("Page.setWebLifecycleState", { state: "frozen" });
  await sleep(8000);
  await a.cdp("Page.setWebLifecycleState", { state: "active" });
  check("a phone locked for 8 seconds comes back", await a.until("PhoneController.state === 'joined' && document.getElementById('notice').hidden", 10000));
  g = await a.gameUntil((q) => q.log.slice(0, 3).some((t) => t === "Max: phone lost") && q.log.slice(0, 3).some((t) => t === "Max is back"));
  check("the game noticed and kept its place", !!g && g.name === "Max", g && g.log);
  await a.js("PhoneController.send('do', 'quit')");
  check("the end of the game", await a.until("document.getElementById('notice-title').textContent.includes('has ended')"));
  // closing a connection while the game refuses or ends is not an error of the page
  const errors = a.errors.concat(b.errors).filter((e) => !e.includes("Back-Forward Cache"));
  check("no errors in the browser", errors.length === 0, errors);
} catch (e) { check("the test runs to its end: " + (e.stack || e), false); }
log(`done pass=${pass} fail=${fail}`);
await finish();
