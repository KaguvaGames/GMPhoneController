// GMPhoneController, phone side: the join screen and the controls of the layouts. phonecontroller.js is the connection.
(function () {
  "use strict";
  const PC = window.PhoneController, $ = (id) => document.getElementById(id);
  // Every text of the page. The game can replace any of them (phonecontroller_start: strings)
  const S = {
    join: "Join", code: "Code on the big screen", name: "Your name", send: "Send", cancel: "Cancel", close: "Back to the game",
    leave: "Leave the game", rename: "Change my name", fullscreen: "Full screen", done: "Done", undo: "Undo", clear: "Clear", play: "Play",
    tap_to_write: "Tap to write", tilt_start: "Tap to use tilt", connecting: "Connecting…", quiet: "Waiting for the game…",
    lost: "Connection lost", lost_text: "Coming back by itself. Stay on the game's Wi-Fi.", retry: "Try again",
    no_game: "The game isn't answering", no_game_text: "Is this phone on the same Wi-Fi as the game? If the game was closed, scan the new code.",
    err_code: "That code isn't right. Look at the big screen.", err_full: "The game is full.", err_closed: "Nobody else can join right now.",
    err_wait: "Too many tries. Wait a minute.", err_version: "This page is from another version of the game. Reload it.",
    err_kicked: "You were taken out of the game.", err_ended: "The game has ended. Thanks for playing!",
    err_replaced: "The controller was opened somewhere else.", err_forbidden: "The game doesn't accept this connection.", left: "You left the game."
  };
  let urlCode = cleanCode(decodeURIComponent(location.pathname.slice(1)));
  function cleanCode(t) { return t.toUpperCase().replace(/[^A-Z0-9]/g, "").slice(0, 8); }

  // ------------------------------------------------------------------ screens
  function show(id) { for (const s of ["join", "notice"]) $(s).hidden = s !== id; }
  function closeSheets() { for (const s of ["writer", "options"]) $(s).hidden = true; if (document.activeElement) document.activeElement.blur(); }
  function notice(title, text, button, action, over) {
    $("notice").classList.toggle("over", !!over);
    $("spinner").hidden = !!button;
    $("notice-title").textContent = title;
    $("notice-text").textContent = text || "";
    $("notice-button").hidden = !button;
    $("notice-button").textContent = button || "";
    $("notice-button").onclick = action || null;
    show("notice");
  }
  function applyStrings(extra) {
    Object.assign(S, extra || {});
    document.querySelectorAll("[data-s]").forEach((e) => { e.textContent = S[e.dataset.s]; });
  }
  function askToJoin(error) {
    $("game").textContent = PC.info.game;
    $("code-row").hidden = !PC.info.code || (!!urlCode && error !== "code");
    $("code").value = error === "code" ? "" : urlCode;
    $("name-row").hidden = !PC.info.ask;
    $("name").maxLength = PC.info.name_length;
    if (!$("name").value) $("name").value = PC.remembered().name || "";
    $("join-error").textContent = error ? S["err_" + error] || "" : "";
    $("stage").hidden = true;
    show("join");
  }
  function join(code, name) { notice(S.connecting); PC.join({ code, name }); }

  async function start() {
    notice(S.connecting);
    try { await PC.fetchInfo(); } catch (e) { notice(S.no_game, S.no_game_text, S.retry, start); return; }
    const info = PC.info, me = PC.remembered();
    document.title = info.game;
    applyStrings(info.strings);
    if (info.background) document.documentElement.style.setProperty("--bg", info.background);
    if (info.accent) document.documentElement.style.setProperty("--accent", info.accent);
    // already playing this game (the page was reloaded, or the phone was locked): straight back in
    if (me.session && me.session === info.session) { urlCode = me.code || urlCode; join(urlCode, me.name || ""); return; }
    if (!info.ask && (!info.code || urlCode)) { join(urlCode, ""); return; }
    askToJoin();
  }
  $("join").addEventListener("submit", (e) => {
    e.preventDefault();
    if (!$("code-row").hidden) urlCode = cleanCode($("code").value);
    if (PC.info.code && !urlCode) { $("code").focus(); return; }
    if (PC.info.ask && !$("name").value.trim()) { $("name").focus(); return; }
    if (document.activeElement) document.activeElement.blur();
    join(urlCode, $("name").value.trim());
  });

  PC.on("state", (s) => {
    if (s === "joined") { $("stage").hidden = false; show(null); fit(); }
    if (s === "lost") { letGo(); notice(S.lost, S.lost_text, null, null, true); }
  });
  PC.on("quiet", () => notice(S.quiet, "", null, null, true));
  PC.on("alive", () => { if (PC.state === "joined" && !$("notice").hidden) show(null); });
  PC.on("retry", (n) => { if (n === 6) notice(S.no_game, S.no_game_text, S.retry, () => location.reload(), PC.player !== null); });
  PC.on("refused", (why) => {
    closeSheets();
    letGo();
    if (why === "code" || why === "full" || why === "closed" || why === "wait") { askToJoin(why); return; }
    $("stage").hidden = true;
    notice(S["err_" + why] || why, "", S.retry, () => location.reload());
  });
  PC.on("player", (p) => {
    $("who").textContent = p.name;
    document.documentElement.style.setProperty("--mine", p.color);
  });
  let toastTimer = 0;
  PC.on("toast", (text, seconds) => {
    $("toast").textContent = text;
    $("toast").hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { $("toast").hidden = true; }, seconds * 1000);
  });

  // ------------------------------------------------------------------ menu
  $("menu").onclick = () => {
    $("opt-full").hidden = !document.documentElement.requestFullscreen || !!document.fullscreenElement;
    $("opt-name").hidden = !PC.info.rename;
    $("options").hidden = false;
  };
  $("opt-close").onclick = closeSheets;
  $("opt-leave").onclick = () => {
    closeSheets();
    letGo();
    PC.leave();
    $("stage").hidden = true;
    notice(S.left, "", S.join, () => location.reload());
  };
  $("opt-full").onclick = () => { closeSheets(); document.documentElement.requestFullscreen().catch(() => {}); };
  $("opt-name").onclick = () => write(S.name, PC.player.name, PC.info.name_length, false, (t) => { if (t.trim()) PC.rename(t.trim()); });

  // ------------------------------------------------------------------ writing: always upright and at the top, clear of the keyboard
  let writerDone = null, writerLines = false;
  function write(prompt, value, max, lines, done) {
    closeSheets();
    writerDone = done;
    writerLines = lines;
    const t = $("writer-text");
    $("writer-prompt").textContent = prompt;
    t.rows = lines ? 4 : 1;
    t.maxLength = max;
    t.value = value || "";
    $("writer").hidden = false;
    t.focus();
  }
  $("writer-cancel").onclick = closeSheets;
  $("writer-text").addEventListener("keydown", (e) => { if (e.key === "Enter" && !writerLines) { e.preventDefault(); $("writer").requestSubmit(); } });
  $("writer").addEventListener("submit", (e) => {
    e.preventDefault();
    const text = writerLines ? $("writer-text").value : $("writer-text").value.replace(/\s+/g, " ");
    closeSheets();
    if (writerDone) writerDone(text);
  });

  // ------------------------------------------------------------------ layouts
  const surface = $("surface"), stage = $("stage");
  let controls = {}, turned = false, tiltId = null, tiltLast = null;

  PC.on("layout", (layout) => {
    letGo();
    closeSheets();
    surface.textContent = "";
    controls = {};
    tiltId = null;
    PC.tiltStop();
    $("title").textContent = layout.title || "";
    $("bar").hidden = layout.bar === false;
    surface.style.background = layout.background ? color(layout.background) : "";
    if (layout.page) {
      const f = document.createElement("iframe");
      f.src = "/files/" + layout.page;
      surface.append(f);
    }
    for (const def of layout.controls || []) {
      const el = document.createElement("div");
      el.className = "c " + def.type;
      const c = controls[def.id] = { def, el, id: def.id, type: def.type };
      surface.append(el);
      place(c);
      make[def.type](c);
    }
    fit();
    if (layout.tilt) startTilt(layout.tilt);
  });
  PC.on("control", (id, changes) => {
    const c = controls[id];
    if (!c) return;
    Object.assign(c.def, changes);
    if (!active(c)) drop(c);
    place(c);
    if (c.update) c.update(changes);
  });

  PC.on("strokes", (id, list) => {   // back after a lost connection: the drawing so far
    const c = controls[id];
    if (!c || c.type !== "draw") return;
    c.strokes = list.map((s) => Object.assign(s, { sent: s.p.length }));
    c.count = Math.max(...list.map((s) => s.k)) + 1;
    c.repaint();
  });

  const color = (v) => (v === "player" ? "var(--mine)" : v);
  const active = (c) => c.def.enabled !== false && c.def.visible !== false;
  const picture = (name) => "/files/" + name;
  function place(c) {
    const d = c.def, s = c.el.style;
    s.left = d.x + "%"; s.top = d.y + "%"; s.width = d.w + "%"; s.height = d.h + "%";
    if (d.color) s.setProperty("--c", color(d.color)); else s.removeProperty("--c");
    if (d.text_color) s.setProperty("--t", color(d.text_color)); else s.removeProperty("--t");
    c.el.hidden = d.visible === false;
    c.el.classList.toggle("off", d.enabled === false);
  }

  function fit() {
    const W = document.documentElement.clientWidth, H = document.documentElement.clientHeight;
    turned = !!PC.layout && PC.layout.orientation === "landscape" && H > W;
    stage.classList.toggle("turned", turned);
    stage.style.setProperty("--w", W + "px");
    stage.style.setProperty("--h", H + "px");
    for (const c of Object.values(controls)) { if (c.fit) c.fit(); sizeText(c); }
  }
  addEventListener("resize", fit);

  // Text as large as its control allows, unless the layout says a size (percent of the short side of the screen)
  const ruler = document.createElement("canvas").getContext("2d");
  function sizeText(c) {
    const span = c.el.querySelector(":scope > span");
    if (!span || !span.textContent) return;
    const w = c.el.clientWidth - 10, h = c.el.clientHeight - 4;
    if (w < 10 || h < 10) return;
    let size = c.def.size ? c.def.size * Math.min(surface.clientWidth, surface.clientHeight) / 100 : Math.min(h * 0.6, c.type === "label" ? 40 : 64);
    const tooBig = () => {
      const st = getComputedStyle(span);
      ruler.font = st.fontWeight + " " + size + "px " + st.fontFamily;
      return span.offsetHeight > h || span.scrollHeight > h || span.textContent.split(/\s+/).some((t) => ruler.measureText(t).width > w - 12);   // no word broken in two
    };
    c.el.style.setProperty("--s", size + "px");
    for (let i = 0; i < 16 && size > 10 && tooBig(); i++) c.el.style.setProperty("--s", (size *= 0.87) + "px");
  }

  // Where a touch is inside an element, 0 to 1 on each side (the stage may be turned a quarter)
  function inside(el, e) {
    const r = el.getBoundingClientRect();
    return turned ? { x: (e.clientY - r.top) / r.height, y: (r.right - e.clientX) / r.width }
      : { x: (e.clientX - r.left) / r.width, y: (e.clientY - r.top) / r.height };
  }

  const make = {
    button(c) {
      const span = document.createElement("span");
      c.el.append(span);
      c.el.setAttribute("role", "button");
      c.fingers = 0;
      c.fit = () => {   // a round button is a circle in the middle of its box
        if (c.def.shape !== "round") return;
        const W = surface.clientWidth, H = surface.clientHeight, w = c.def.w * W / 100, h = c.def.h * H / 100, d = Math.min(w, h), s = c.el.style;
        s.left = c.def.x * W / 100 + (w - d) / 2 + "px"; s.top = c.def.y * H / 100 + (h - d) / 2 + "px"; s.width = s.height = d + "px";
      };
      c.update = () => {
        span.textContent = c.def.text || "";
        c.el.setAttribute("aria-label", c.def.text || c.id);
        c.el.classList.toggle("round", c.def.shape === "round");
        let img = c.el.querySelector("img");
        if (c.def.image) {
          if (!img) { img = document.createElement("img"); img.alt = ""; c.el.prepend(img); }
          if (img.getAttribute("src") !== picture(c.def.image)) img.src = picture(c.def.image);
        } else if (img) img.remove();
        c.fit();
        sizeText(c);
      };
      c.update();
    },
    label(c) {
      const span = document.createElement("span");
      c.el.append(span);
      c.update = () => {
        span.textContent = c.def.text || "";
        c.el.classList.toggle("left", c.def.align === "left");
        c.el.classList.toggle("right", c.def.align === "right");
        sizeText(c);
      };
      c.update();
    },
    image(c) {
      const img = document.createElement("img");
      img.alt = "";
      c.el.append(img);
      c.update = () => { if (c.def.image && img.getAttribute("src") !== picture(c.def.image)) img.src = picture(c.def.image); };
      c.update();
    },
    stick(c) {
      const ring = document.createElement("i"), knob = document.createElement("i");
      ring.className = "ring";
      knob.className = "knob";
      c.el.append(ring, knob);
      c.radius = () => Math.min(c.el.clientWidth, c.el.clientHeight) * 0.34;
      c.paint = (x, y) => {
        const r = c.radius(), put = (e, px, py, size) => { e.style.left = px + "px"; e.style.top = py + "px"; e.style.width = e.style.height = size + "px"; };
        put(ring, c.ox, c.oy, r * 2);
        put(knob, c.ox + x * r, c.oy + y * r, r);
      };
      c.rest = () => { c.ox = c.el.clientWidth / 2; c.oy = c.el.clientHeight / 2; c.paint(0, 0); };
      c.fit = () => { if (!c.finger) c.rest(); };
      c.update = () => c.fit();
    },
    touchpad(c) {
      const spot = document.createElement("div");
      spot.className = "spot";
      spot.hidden = true;
      c.el.append(spot);
      c.paint = (p) => { spot.hidden = !p; if (p) { spot.style.left = p.x * 100 + "%"; spot.style.top = p.y * 100 + "%"; } };
    },
    dpad(c) {
      c.el.innerHTML = '<svg viewBox="0 0 100 100"><path d="M35 5h30v28L50 48 35 33z"/><path d="M35 95h30V67L50 52 35 67z"/><path d="M5 35v30h28l15-15-15-15z"/><path d="M95 35v30H67L52 50l15-15z"/></svg>';
      c.mask = 0;
      c.paint = () => c.el.querySelectorAll("path").forEach((p, i) => p.classList.toggle("on", !!(c.mask & (1 << i))));
    },
    text(c) {
      const small = document.createElement("small"), b = document.createElement("b");
      c.el.append(small, b);
      c.value = c.def.value || "";
      c.update = (changes) => {
        if (changes && "value" in changes) c.value = changes.value || "";
        small.textContent = c.def.prompt || "";
        b.textContent = c.value || S.tap_to_write;
        b.style.opacity = c.value ? 1 : 0.5;
      };
      c.el.onclick = () => active(c) && write(c.def.prompt || "", c.value, c.def.max || 40, !!c.def.lines, (t) => {
        c.value = c.def.keep === false ? "" : t;
        c.update();
        PC.text(c.id, t);
      });
      c.update();
    },
    draw(c) {
      const d = c.def, paper = document.createElement("div"), canvas = document.createElement("canvas"), tools = document.createElement("div"), g = canvas.getContext("2d");
      const inks = d.colors && d.colors.length ? d.colors : ["#1b1e28"];
      paper.className = "paper";
      tools.className = "tools";
      paper.append(canvas);
      c.el.append(paper, tools);
      c.canvas = canvas;
      c.strokes = [];
      c.count = 0;
      c.ink = inks[0];
      if (inks.length > 1) for (const col of inks) {
        const b = document.createElement("button");
        b.type = "button";
        b.className = "ink" + (col === c.ink ? " on" : "");
        b.style.background = color(col);
        b.setAttribute("aria-label", col);
        b.onclick = () => { c.ink = col; tools.querySelectorAll(".ink").forEach((o) => o.classList.toggle("on", o === b)); };
        tools.append(b);
      }
      const tool = (name, fn) => {
        const b = document.createElement("button");
        b.type = "button";
        b.textContent = S[name];
        b.onclick = () => { if (active(c)) fn(); };
        tools.append(b);
        return b;
      };
      tool("undo", () => { if (c.strokes.pop()) { c.repaint(); PC.draw(c.id, "undo"); } });
      tool("clear", () => { c.strokes = []; c.repaint(); PC.draw(c.id, "clear"); });
      if (d.done !== false) tool("done", () => PC.draw(c.id, "done")).className = "big";
      c.line = (s, from) => {
        const w = canvas.width / 2000, h = canvas.height / 2000, p = s.p, first = Math.max(0, from - 2);
        g.strokeStyle = s.c;
        g.lineWidth = s.w * canvas.width;
        g.lineCap = g.lineJoin = "round";
        g.beginPath();
        g.moveTo(p[first] * w, p[first + 1] * h);
        if (p.length === 2) g.lineTo(p[0] * w + 0.01, p[1] * h);   // a dot
        for (let i = first + 2; i < p.length; i += 2) g.lineTo(p[i] * w, p[i + 1] * h);
        g.stroke();
      };
      c.repaint = () => {
        g.fillStyle = d.paper || "#ffffff";
        g.fillRect(0, 0, canvas.width, canvas.height);
        for (const s of c.strokes) if (s.p.length) c.line(s, 0);
      };
      c.fit = () => {
        const a = d.aspect || 1, w = Math.min(paper.clientWidth, paper.clientHeight * a), k = window.devicePixelRatio || 1;
        if (w < 1) return;
        canvas.style.width = w + "px"; canvas.style.height = w / a + "px";
        canvas.width = Math.round(w * k); canvas.height = Math.round(w / a * k);
        c.repaint();
      };
      c.send = (s) => {   // what is new since the last message, in pieces that fit the game's message limit
        while (s.sent < s.p.length) {
          PC.draw(c.id, "line", { k: s.k, c: s.c, w: s.w, p: s.p.slice(s.sent, s.sent + 400) });
          s.sent = Math.min(s.p.length, s.sent + 400);
        }
      };
    },
    hand(c) {
      const box = document.createElement("div"), play = document.createElement("button");
      box.className = "cards";
      play.className = "big play";
      play.type = "button";
      c.el.append(box, play);
      c.chosen = [];
      play.onclick = () => { if (active(c) && c.chosen.length) { const ids = c.chosen; c.chosen = []; c.update(); PC.cards(c.id, ids, "play"); } };
      c.update = () => {
        const cards = c.def.cards || [];
        c.chosen = c.chosen.filter((id) => cards.some((k) => k.id === id && k.enabled !== false));
        box.textContent = "";
        for (const k of cards) {
          const e = document.createElement("div");
          e.className = "card" + (k.enabled === false ? " off" : "") + (c.chosen.includes(k.id) ? " on" : "");
          e.dataset.card = k.id;
          if (k.color) e.style.setProperty("--c", color(k.color));
          if (k.text_color) e.style.setProperty("--t", color(k.text_color));
          if (k.image) { const i = document.createElement("img"); i.src = picture(k.image); i.alt = ""; e.append(i); }
          if (k.text) { const b = document.createElement("b"); b.textContent = k.text; e.append(b); }
          if (k.note) { const s = document.createElement("small"); s.textContent = k.note; e.append(s); }
          box.append(e);
        }
        play.textContent = c.def.button || S.play;
        play.hidden = c.def.pick === 0;
        play.disabled = !c.chosen.length || !active(c);
        c.fit();
      };
      c.choose = (id) => {
        const k = (c.def.cards || []).find((q) => q.id === id), max = c.def.pick === undefined ? 1 : c.def.pick, at = c.chosen.indexOf(id);
        if (!k || k.enabled === false || !max) return;
        if (at >= 0) c.chosen.splice(at, 1); else { c.chosen.push(id); if (c.chosen.length > max) c.chosen.shift(); }
        // only mark them: building the cards again would make them blink
        box.querySelectorAll(".card").forEach((e) => e.classList.toggle("on", c.chosen.includes(e.dataset.card)));
        play.disabled = !c.chosen.length;
      };
      c.fit = () => {
        const n = box.children.length, W = box.clientWidth, H = box.clientHeight - 24;
        if (!n || W < 10 || H < 10) return;
        const w = Math.min(H / 1.45, W / Math.min(n, 2.2), 190), step = n > 1 ? Math.min(w + 8, (W - w) / (n - 1)) : 0;
        [...box.children].forEach((e, i) => {
          e.style.width = w + "px"; e.style.height = w * 1.45 + "px"; e.style.marginLeft = i ? step - w + "px" : "0"; e.style.fontSize = Math.max(11, w * 0.15) + "px";
        });
      };
      c.update();
    }
  };

  // ------------------------------------------------------------------ fingers
  const fingers = new Map();   // pointerId -> { id, c: the control it holds, ... }
  function controlAt(e) {
    const hit = document.elementFromPoint(e.clientX, e.clientY), el = hit && hit.closest(".c");
    let best = el && surface.contains(el) ? Object.values(controls).find((c) => c.el === el) : null;
    if (best && best.type !== "label" && best.type !== "image") return best;
    best = null;
    let near = 26;   // a near miss still counts: thumbs are not precise
    for (const c of Object.values(controls)) {
      if (c.type !== "button" || !active(c)) continue;
      const r = c.el.getBoundingClientRect();
      const d = Math.hypot(Math.max(r.left - e.clientX, 0, e.clientX - r.right), Math.max(r.top - e.clientY, 0, e.clientY - r.bottom));
      if (d < near) { near = d; best = c; }
    }
    return best;
  }
  function press(c) { if (++c.fingers === 1) { c.el.classList.add("down"); PC.button(c.id, true); PC.vibrate(8); } }
  function release(c) { if (c.fingers > 0 && --c.fingers === 0) { c.el.classList.remove("down"); PC.button(c.id, false); } }
  function drop(c) { for (const f of [...fingers.values()]) if (f.c === c) finish(f); }
  function letGo() { for (const f of [...fingers.values()]) finish(f); }
  function finish(f) {
    const c = f.c;
    fingers.delete(f.id);
    if (!c) return;
    c.finger = 0;
    switch (c.type) {
      case "button": release(c); break;
      case "stick": c.rest(); c.lx = c.ly = 0; PC.stick(c.id, 0, 0); break;
      case "dpad": c.mask = 0; c.paint(); PC.dpad(c.id, 0); break;
      case "touchpad": c.paint(null); PC.pad(c.id, f.x, f.y, false); break;
      case "draw": clearTimeout(c.timer); c.timer = 0; c.send(f.stroke); break;
    }
  }
  function moveStick(c, e) {
    const p = inside(c.el, e), r = c.radius();
    let x = (p.x * c.el.clientWidth - c.ox) / r, y = (p.y * c.el.clientHeight - c.oy) / r;
    const n = Math.hypot(x, y);
    if (n > 1) { x /= n; y /= n; }
    c.paint(x, y);
    if (n < 0.12) x = y = 0;
    x = Math.round(x * 100) / 100;
    y = Math.round(y * 100) / 100;
    if (x !== c.lx || y !== c.ly) { c.lx = x; c.ly = y; PC.stick(c.id, x, y); }
  }
  function moveDpad(c, e) {
    const p = inside(c.el, e), x = p.x * 2 - 1, y = p.y * 2 - 1;
    let m = 0;   // 1 up, 2 down, 4 left, 8 right; eight directions clockwise from the right
    if (Math.hypot(x, y) > 0.2) m = [8, 10, 2, 6, 4, 5, 1, 9][(Math.round(Math.atan2(y, x) / (Math.PI / 4)) + 8) % 8];
    if (m !== c.mask) { c.mask = m; c.paint(); PC.dpad(c.id, m); if (m) PC.vibrate(5); }
  }
  function movePad(f, e) {
    const p = inside(f.c.el, e), first = f.x === undefined;
    f.x = Math.max(0, Math.min(1, p.x));
    f.y = Math.max(0, Math.min(1, p.y));
    f.c.paint(f);
    PC.pad(f.c.id, f.x, f.y, true, first);
  }
  function moveDraw(f, e) {
    const c = f.c, s = f.stroke, from = s.p.length, all = e.getCoalescedEvents ? e.getCoalescedEvents() : [];
    for (const q of all.length ? all : [e]) {
      const p = inside(c.canvas, q), x = Math.round(Math.max(0, Math.min(1, p.x)) * 2000), y = Math.round(Math.max(0, Math.min(1, p.y)) * 2000), n = s.p.length;
      if (n && Math.hypot(x - s.p[n - 2], y - s.p[n - 1]) < 8) continue;
      s.p.push(x, y);
    }
    if (s.p.length === from) return;
    c.line(s, from);
    if (!c.timer) c.timer = setTimeout(() => { c.timer = 0; c.send(s); }, 50);
  }

  surface.addEventListener("pointerdown", (e) => {
    if (e.target.closest("button, iframe, .text")) return;
    e.preventDefault();
    const c = controlAt(e), f = { id: e.pointerId, c: null };
    fingers.set(e.pointerId, f);
    try { surface.setPointerCapture(e.pointerId); } catch (err) { /* already lifted */ }
    if (!c || c.type === "button") f.slide = true;
    if (!c || !active(c) || c.finger) return;
    switch (c.type) {
      case "button": f.c = c; press(c); break;
      case "stick":
        f.c = c; c.finger = 1;
        if (!c.def.fixed) {   // the stick comes to the thumb
          const p = inside(c.el, e), r = c.radius() * 0.6, w = c.el.clientWidth, h = c.el.clientHeight;
          c.ox = Math.max(r, Math.min(w - r, p.x * w));
          c.oy = Math.max(r, Math.min(h - r, p.y * h));
        }
        moveStick(c, e);
        break;
      case "dpad": f.c = c; c.finger = 1; moveDpad(c, e); break;
      case "touchpad": f.c = c; c.finger = 1; movePad(f, e); break;
      case "draw":
        if (e.target !== c.canvas) break;
        f.c = c; c.finger = 1;
        f.stroke = { k: c.count++, c: c.ink === "player" ? PC.player.color : c.ink, w: c.def.width || 0.015, p: [], sent: 0 };
        c.strokes.push(f.stroke);
        moveDraw(f, e);
        break;
      case "hand": { const k = e.target.closest(".card"); if (k) c.choose(k.dataset.card); break; }
    }
  });
  surface.addEventListener("pointermove", (e) => {
    const f = fingers.get(e.pointerId);
    if (!f) return;
    if (f.slide) {   // a thumb may slide from one button to the next
      const n = controlAt(e), b = n && n.type === "button" && active(n) ? n : null, was = f.c;
      if (b !== was) { f.c = b; if (was) release(was); if (b) press(b); }
      return;
    }
    if (!f.c) return;
    if (f.c.type === "stick") moveStick(f.c, e);
    if (f.c.type === "dpad") moveDpad(f.c, e);
    if (f.c.type === "touchpad") movePad(f, e);
    if (f.c.type === "draw") moveDraw(f, e);
  });
  for (const type of ["pointerup", "pointercancel"]) surface.addEventListener(type, (e) => {
    const f = fingers.get(e.pointerId);
    if (f) finish(f);
  });
  PC.on("hidden", letGo);
  addEventListener("blur", () => { if (!document.querySelector("#surface iframe")) letGo(); });
  // no zoom, no magnifier, no menu, no scrolling, and no "swipe back" from a stick near the edge
  for (const type of ["touchstart", "touchmove"]) surface.addEventListener(type, (e) => { if (!e.target.closest("button, .text")) e.preventDefault(); }, { passive: false });
  for (const type of ["contextmenu", "gesturestart", "dblclick", "dragstart"]) document.addEventListener(type, (e) => { if (!e.target.closest("input, textarea")) e.preventDefault(); });

  // ------------------------------------------------------------------ tilt (HTTPS pages only)
  function startTilt(id) {
    tiltId = id === true ? "tilt" : id;
    tiltLast = null;
    if (!PC.secure || !window.DeviceOrientationEvent) return;
    if (!DeviceOrientationEvent.requestPermission) { PC.tiltStart(); return; }
    const b = document.createElement("button");   // an iPhone only asks its owner after a tap
    b.type = "button";
    b.id = "tilt-start";
    b.className = "big";
    b.textContent = S.tilt_start;
    b.onclick = () => { b.remove(); PC.tiltStart(); };
    surface.append(b);
  }
  PC.on("tilt", (p) => {
    if (!tiltId || PC.state !== "joined") return;
    const q = Math.round(p.x * 100) + "," + Math.round(p.y * 100);
    if (q !== tiltLast) { tiltLast = q; PC.stick(tiltId, p.x, p.y); }
  });

  applyStrings();
  start();
})();
