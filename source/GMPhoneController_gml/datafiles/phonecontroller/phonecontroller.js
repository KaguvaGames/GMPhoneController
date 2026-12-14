// GMPhoneController, phone side: the connection to the game. No screens here: controller.js draws those.
// A page of your own can use it too: <script src="/phonecontroller.js"></script>, then window.PhoneController.
// Inside a layout's page ({ page: "quiz.html" }) this file hands over the connection the controller already has.
(function () {
  "use strict";
  try {
    if (window.parent !== window && window.parent.PhoneController) {
      // a page shown inside the controller: same connection, and its listeners go away with it
      const host = window.parent.PhoneController, mine = [];
      const proxy = Object.create(host);
      proxy.on = (event, fn) => { mine.push([event, fn]); host.on(event, fn); return proxy; };
      window.addEventListener("pagehide", () => mine.forEach(([e, f]) => host.off(e, f)));
      window.PhoneController = proxy;
      return;
    }
  } catch (e) { /* framed by another site: the game refuses its connection anyway */ }

  const PROTOCOL = 1;
  const CLOSE = { 4001: "code", 4002: "full", 4003: "forbidden", 4004: "closed", 4005: "wait", 4006: "version", 4007: "kicked",
                  4008: "flood", 4009: "replaced", 4010: "ended" };
  // ?phone=2 keeps a separate identity: several players in one browser, to try a game without several phones
  const extra = new URLSearchParams(location.search).get("phone");
  const KEY = "phonecontroller" + (extra ? "_" + extra.replace(/\W/g, "").slice(0, 8) : "");

  const store = {
    get() { try { return JSON.parse(localStorage.getItem(KEY)) || {}; } catch (e) { return {}; } },
    set(changes) { try { localStorage.setItem(KEY, JSON.stringify(Object.assign(store.get(), changes))); } catch (e) { /* private mode */ } }
  };
  function makeId() {
    const b = new Uint8Array(16);
    crypto.getRandomValues(b);
    return Array.from(b, (v) => v.toString(16).padStart(2, "0")).join("");
  }
  let id = store.get().id;
  if (!/^[0-9a-f]{32}$/.test(id || "")) { id = makeId(); store.set({ id }); }

  const listeners = {};
  let ws = null, wanted = false, retry = 0, retryTimer = 0, lastHeard = 0, rev = 0, hello = null;
  let queue = [], latest = {}, flushTimer = 0, lastFlush = 0;

  const PC = {
    info: null,          // what the game says about itself: { game, ask, code, session, ... }
    state: "idle",       // "idle", "connecting", "joined", "lost" (trying again by itself)
    player: null,        // { index, name, color }
    layout: null,
    secure: !!window.isSecureContext,

    on(event, fn) { (listeners[event] = listeners[event] || []).push(fn); return PC; },
    off(event, fn) { listeners[event] = (listeners[event] || []).filter((f) => f !== fn); return PC; },

    remembered: () => store.get(),

    /** Asks the game about itself. Rejects when the game does not answer. */
    async fetchInfo() {
      const stop = new AbortController(), t = setTimeout(() => stop.abort(), 5000);
      try {
        const r = await fetch("/info", { cache: "no-store", signal: stop.signal });
        if (!r.ok) throw new Error("status " + r.status);
        return (PC.info = await r.json());
      } finally { clearTimeout(t); }
    },

    /** Joins the game: { code, name }. After a lost connection it comes back to the same player by itself. */
    join(options) {
      hello = { code: String(options.code || "").toUpperCase(), name: String(options.name || "") };
      wanted = true; retry = 0;
      open();
    },

    /** Leaves for good: the player's place is free again. */
    leave() {
      wanted = false;
      raw({ t: "bye" });
      if (ws) ws.close(1000);
      store.set({ session: "" });
      setState("idle");
    },

    /** Your own message: the game's on_message gets it. data: anything JSON can hold. */
    send: (name, data) => raw({ t: "msg", n: String(name), d: data === undefined ? null : data }),

    // --- input: ids of the layout's controls ---
    button(control, down) { push(control, down ? "1" : "0", true); },
    stick(control, x, y) { push(control, unit(x) + "," + unit(y), false); },
    dpad(control, mask) { push(control, String(mask & 15), true); },   // 1 up, 2 down, 4 left, 8 right
    pad(control, x, y, down, first) { push(control, unit(x) + "," + unit(y) + "," + (down ? 1 : 0), !down || !!first); },
    text: (control, text) => raw({ t: "text", r: rev, id: control, s: String(text) }),
    cards: (control, ids, action) => raw({ t: "card", r: rev, id: control, c: ids, a: action || "" }),
    /** Part of a drawing: op "line" (stroke number, colour, width, points x,y,x,y... 0 to 2000), "undo", "clear" or "done". */
    draw: (control, op, data) => raw(Object.assign({ t: "draw", r: rev, id: control, o: op }, data)),
    rename(name) { store.set({ name }); if (hello) hello.name = name; raw({ t: "name", s: name }); },

    /** Vibrates this phone. Returns false when it cannot (every iPhone). */
    vibrate(pattern) { try { return !!(navigator.vibrate && navigator.vibrate(pattern)); } catch (e) { return false; } },

    /** Tilt sensors. Only on HTTPS pages (or localhost): browsers hide them from plain HTTP. Call it from a tap: iPhones ask. */
    async tiltStart() {
      if (!PC.secure || !("DeviceOrientationEvent" in window)) return false;
      try {
        if (DeviceOrientationEvent.requestPermission && (await DeviceOrientationEvent.requestPermission()) !== "granted") return false;
      } catch (e) { return false; }
      window.removeEventListener("deviceorientation", onTilt);
      window.addEventListener("deviceorientation", onTilt);
      return true;
    },
    tiltStop() { window.removeEventListener("deviceorientation", onTilt); }
  };
  window.PhoneController = PC;

  const unit = (v) => Math.round(Math.max(-1, Math.min(1, v)) * 1000);
  function emit(event, ...args) {
    for (const fn of (listeners[event] || []).slice()) { try { fn(...args); } catch (e) { console.error(e); } }
  }
  function setState(s) { if (PC.state !== s) { PC.state = s; emit("state", s); } }
  function raw(o) {
    if (!ws || ws.readyState !== 1) return false;
    ws.send(JSON.stringify(o));
    return true;
  }

  // ---- input: grouped into at most about 60 messages a second. Presses keep their order; sticks only send the newest ----
  function push(control, value, ordered) {
    if (ordered) { settle(control); queue.push(control + "=" + value); } else latest[control] = value;
    if (flushTimer) return;
    const wait = 16 - (performance.now() - lastFlush);
    if (wait <= 0) flush(); else flushTimer = setTimeout(flush, wait);
  }
  function settle(control) { if (control in latest) { queue.push(control + "=" + latest[control]); delete latest[control]; } }
  function flush() {
    flushTimer = 0;
    if (!ws || ws.readyState !== 1 || PC.state !== "joined") { queue = []; latest = {}; return; }
    // a slow network: let the old positions go out before adding new ones (presses always go)
    if (ws.bufferedAmount < 4096) for (const c of Object.keys(latest)) settle(c);
    else if (!queue.length) { flushTimer = setTimeout(flush, 30); return; }
    if (queue.length) { ws.send("i" + rev + ";" + queue.splice(0, 60).join(";")); lastFlush = performance.now(); }
    if (queue.length || Object.keys(latest).length) flushTimer = setTimeout(flush, 16);
  }

  function onTilt(e) {
    if (e.beta === null || e.gamma === null) return;
    // beta: front-back, gamma: left-right, in the phone's own portrait axes. Turn them to how the screen is held
    const a = ((screen.orientation && screen.orientation.angle) || window.orientation || 0) * Math.PI / 180;
    const x = e.gamma * Math.cos(a) + e.beta * Math.sin(a), y = e.beta * Math.cos(a) - e.gamma * Math.sin(a);
    const p = { x: Math.max(-1, Math.min(1, x / 45)), y: Math.max(-1, Math.min(1, y / 45)) };
    emit("tilt", p);
  }

  // ---- the connection ----
  function open() {
    clearTimeout(retryTimer);
    if (ws) { ws.onclose = ws.onmessage = ws.onopen = ws.onerror = null; try { ws.close(); } catch (e) { /* already closed */ } }
    if (PC.state !== "lost") setState("connecting");
    const s = ws = new WebSocket((location.protocol === "https:" ? "wss://" : "ws://") + location.host + "/ws");
    lastHeard = performance.now();
    s.onopen = () => {
      lastHeard = performance.now();
      raw({ t: "hello", v: PROTOCOL, id, code: hello.code, name: hello.name, f: {
        vibrate: !!navigator.vibrate && matchMedia("(pointer: coarse)").matches, tilt: PC.secure && "DeviceOrientationEvent" in window,
        secure: PC.secure, touch: navigator.maxTouchPoints > 0 } });
    };
    s.onmessage = (e) => { lastHeard = performance.now(); if (typeof e.data === "string") receive(e.data); };
    s.onclose = (e) => { if (s === ws) closed(CLOSE[e.code]); };
  }
  function closed(why) {
    ws = null;
    queue = []; latest = {};
    if (!wanted) return;
    if (why && why !== "flood") {
      wanted = false;
      if (why === "kicked" || why === "ended") store.set({ session: "" });
      setState("idle");
      emit("refused", why);
      return;
    }
    setState(PC.player ? "lost" : "connecting");
    const wait = [100, 400, 800, 1500, 2500][Math.min(retry++, 4)];
    emit("retry", retry);
    retryTimer = setTimeout(open, wait);
  }
  function receive(text) {
    if (text[0] === "k") { ws.send("p" + text.slice(1)); emit("alive"); return; }
    let m;
    try { m = JSON.parse(text); } catch (e) { return; }
    switch (m.t) {
      case "welcome":
        retry = 0;
        PC.player = { index: m.p, name: m.name, color: m.color };
        store.set({ session: m.s, name: m.name, code: hello.code });
        setState("joined");
        emit("player", PC.player);
        break;
      case "you": PC.player = { index: m.p, name: m.name, color: m.color }; store.set({ name: m.name }); emit("player", PC.player); break;
      case "layout": rev = m.r; queue = []; latest = {}; PC.layout = m.l; emit("layout", m.l); break;
      case "set": emit("control", m.id, m.c); break;
      case "strokes": emit("strokes", m.id, m.s); break;
      case "vib": PC.vibrate(m.p); emit("vibrate", m.p); break;
      case "toast": emit("toast", m.s, m.d); break;
      case "msg": emit("message", m.n, m.d); emit("message:" + m.n, m.d); break;
    }
  }

  // A locked phone freezes this page, and its connection dies without a word. On waking up, check at once
  function wake() {
    if (document.hidden || !wanted) return;
    if (!ws || ws.readyState > 1) { retry = 0; open(); return; }
    const before = lastHeard;
    setTimeout(() => { if (wanted && !document.hidden && lastHeard === before) { retry = 0; setState(PC.player ? "lost" : "connecting"); open(); } }, 1500);
  }
  document.addEventListener("visibilitychange", () => { if (!document.hidden) { wake(); return; }
    emit("hidden");   // the controls let go of everything
    clearTimeout(flushTimer);
    flush(); });
  window.addEventListener("pageshow", (e) => { if (e.persisted) wake(); });
  window.addEventListener("online", wake);
  setInterval(() => {
    if (!wanted || !ws || document.hidden) return;
    const quiet = performance.now() - lastHeard;
    if (quiet > 15000) { setState(PC.player ? "lost" : "connecting"); open(); }   // the game sends something every second
    else if (quiet > 4000 && PC.state === "joined") emit("quiet");
  }, 1000);

  // Keeps the screen on while playing. Browsers only allow it on HTTPS pages (or localhost)
  let lock = null;
  async function keepAwake() {
    if (!navigator.wakeLock || document.hidden || PC.state !== "joined" || lock) return;
    try { lock = await navigator.wakeLock.request("screen"); lock.addEventListener("release", () => { lock = null; }); } catch (e) { /* low battery */ }
  }
  PC.on("state", keepAwake);
  document.addEventListener("visibilitychange", keepAwake);
})();
