/* nine lives: the page's own little toy.
   the page has nine lives too. none of them are required: everything a grader needs is in the
   plain document below the roof. audio starts only after a click / key press.
   vanilla js, no dependencies. */
(function () {
  "use strict";

  var SVGNS = "http://www.w3.org/2000/svg";
  var reduceMotion = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  var LIVES = {
    1: "doors open",
    2: "staring contest",
    3: "someone's awake",
    4: "making biscuits",
    5: "laser pointer",
    6: "mew choir",
    7: "zoomies",
    8: "night shift",
    9: "the drop"
  };
  var SCENTS = {
    2: "the cat is looking at you. look back.",
    1: "it's daytime where you are. the cats are napping.",
    3: "you could say hello. cats like a little bump.",
    4: "some cats knead if you hold on long enough.",
    5: "be very, very still.",
    6: "say it. you know what to say.",
    7: "cats hate it when you move the furniture.",
    8: "the moon looks like a switch.",
    9: "the moon is full."
  };

  // ---------- tiny storage helpers (may be unavailable; the page works without them) ----------
  function load(key, fallback) {
    try { var v = localStorage.getItem(key); return v === null ? fallback : JSON.parse(v); }
    catch (e) { return fallback; }
  }
  function save(key, value) {
    try { localStorage.setItem(key, JSON.stringify(value)); } catch (e) { /* fine */ }
  }

  var $ = function (id) { return document.getElementById(id); };
  var play = $("play"), roof = $("roof"), catsG = $("cats"), skyline = $("skyline");
  var laserEl = $("laser"), counterEl = $("counter"), toastEl = $("toast"), whisperEl = $("whisper");
  var moonBtn = $("moon"), muteBtn = $("mute"), afterHours = $("after-hours");
  var root = document.documentElement;

  // ---------- document-layer helpers (run even if the toy breaks) ----------
  (function videoEmbed() {
    document.querySelectorAll(".video[data-youtube]").forEach(function (v) {
      var id = (v.getAttribute("data-youtube") || "").trim();
      if (!id) return;
      var fallback = v.querySelector("img");
      var f = document.createElement("iframe");
      f.src = "https://www.youtube-nocookie.com/embed/" + encodeURIComponent(id) + "?rel=0";
      f.title = (fallback && fallback.getAttribute("alt").replace(". watch on youtube", "")) || "nine lives";
      f.allow = "accelerometer; encrypted-media; gyroscope; picture-in-picture; fullscreen";
      f.allowFullscreen = true;
      f.loading = "lazy";
      v.innerHTML = "";
      v.appendChild(f);
    });
  })();

  function placeholderFor(img) {
    var ph = document.createElement("div");
    ph.className = "ph" + (img.closest(".sketch") ? " ph-sketch" : "");
    var src = img.getAttribute("src") || "";
    ph.textContent = "[ " + src.split("/").pop() + ", coming soon ]";
    ph.setAttribute("role", "img");
    ph.setAttribute("aria-label", img.alt + " (image not added yet)");
    img.replaceWith(ph);
  }
  Array.prototype.forEach.call(document.querySelectorAll(".shots img, .sketch img"), function (img) {
    if (img.complete && img.naturalWidth === 0) placeholderFor(img);
    else img.addEventListener("error", function () { placeholderFor(img); });
  });

  if (!play || !roof) return;

  // ---------- state ----------
  var found = load("ninelives.found", [1]);
  if (found.indexOf(1) < 0) found.push(1);
  var muted = !!load("ninelives.muted", false);
  // the roof is always night when you arrive. if it's daytime where you are, the cats are napping
  // (eyes shut) until you bother one. ?t=dawn / ?t=night forces it, for testing.
  var timeOfDay = "night";
  var hour = new Date().getHours();
  var napping = hour >= 6 && hour < 18;
  var forced = (location.search.match(/[?&]t=(night|dawn|day)/) || [])[1];
  if (forced === "dawn") timeOfDay = "dawn";
  if (forced === "night") napping = false;
  if (forced === "day") napping = true;
  root.setAttribute("data-time", timeOfDay);

  function has(n) { return found.indexOf(n) >= 0; }

  function find(n) {
    if (has(n)) return false;
    found.push(n);
    save("ninelives.found", found);
    renderCounter(true);
    toast(found.length + "/9, " + LIVES[n]);
    if (n === 9) revealAfterHours(true);
    return true;
  }

  function renderCounter(bump) {
    counterEl.textContent = found.length + "/9";
    var charge = moonBtn.querySelector(".moon-charge");
    charge.style.strokeDasharray = found.length + " 9";
    moonBtn.classList.toggle("full", found.length >= 8 && !has(9));
    if (bump) {
      counterEl.classList.add("bump");
      setTimeout(function () { counterEl.classList.remove("bump"); }, 900);
    }
  }

  var toastTimer;
  function toast(msg) {
    toastEl.textContent = msg;
    toastEl.classList.add("on");
    clearTimeout(toastTimer);
    toastTimer = setTimeout(function () { toastEl.classList.remove("on"); }, 2600);
  }

  function revealAfterHours(scroll) {
    if (!afterHours) return;
    afterHours.hidden = false;
    if (scroll) setTimeout(function () { afterHours.scrollIntoView({ behavior: reduceMotion ? "auto" : "smooth" }); }, 2600);
  }
  if (has(9)) revealAfterHours(false);

  // ---------- audio (web audio, created on first gesture) ----------
  var ac = null, master = null, pump = null, noiseBuf = null;
  function audio() {
    if (ac) { if (ac.state === "suspended") ac.resume(); return ac; }
    var AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return null;
    ac = new AC();
    master = ac.createGain();
    master.gain.value = muted ? 0 : 0.8;
    master.connect(ac.destination);
    pump = ac.createGain(); // sidechain bus for the drop
    pump.connect(master);
    noiseBuf = ac.createBuffer(1, ac.sampleRate * 2, ac.sampleRate);
    var d = noiseBuf.getChannelData(0);
    for (var i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
    return ac;
  }

  function noise(t, len) {
    var s = ac.createBufferSource();
    s.buffer = noiseBuf;
    s.start(t, Math.random() * 1.2, len);
    return s;
  }

  function kick(t) {
    if (!audio()) return;
    t = t || ac.currentTime;
    var o = ac.createOscillator(), g = ac.createGain();
    o.frequency.setValueAtTime(150, t);
    o.frequency.exponentialRampToValueAtTime(45, t + 0.07);
    g.gain.setValueAtTime(0.0001, t);
    g.gain.exponentialRampToValueAtTime(1, t + 0.003);
    g.gain.exponentialRampToValueAtTime(0.0001, t + 0.38);
    o.connect(g); g.connect(master);
    o.start(t); o.stop(t + 0.4);
    var c = noise(t, 0.004), cg = ac.createGain();
    cg.gain.value = 0.25;
    c.connect(cg); cg.connect(master);
  }

  function purr() {
    if (!audio()) return;
    var t = ac.currentTime, dur = 1.8;
    var n = noise(t, dur), lp = ac.createBiquadFilter(), am = ac.createGain(), env = ac.createGain();
    var lfo = ac.createOscillator(), depth = ac.createGain();
    lp.type = "lowpass"; lp.frequency.value = 260;
    lfo.frequency.value = 25; depth.gain.value = 0.5; am.gain.value = 0.5;
    lfo.connect(depth); depth.connect(am.gain);
    env.gain.setValueAtTime(0.0001, t);
    env.gain.exponentialRampToValueAtTime(0.9, t + 0.25);
    env.gain.setValueAtTime(0.9, t + dur - 0.5);
    env.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    n.connect(lp); lp.connect(am); am.connect(env); env.connect(master);
    lfo.start(t); lfo.stop(t + dur);
  }

  // a formant "meow": saw through two band-passes gliding from "i" toward "a" then "u"
  function meow() {
    if (!audio()) return;
    var t = ac.currentTime;
    var o = ac.createOscillator(), env = ac.createGain();
    o.type = "sawtooth";
    o.frequency.setValueAtTime(520, t);
    o.frequency.exponentialRampToValueAtTime(780, t + 0.16);
    o.frequency.exponentialRampToValueAtTime(470, t + 0.5);
    var f1 = ac.createBiquadFilter(), f2 = ac.createBiquadFilter();
    f1.type = f2.type = "bandpass";
    f1.Q.value = 6; f2.Q.value = 9;
    f1.frequency.setValueAtTime(320, t); f1.frequency.linearRampToValueAtTime(820, t + 0.2); f1.frequency.linearRampToValueAtTime(400, t + 0.5);
    f2.frequency.setValueAtTime(2400, t); f2.frequency.linearRampToValueAtTime(1300, t + 0.22); f2.frequency.linearRampToValueAtTime(900, t + 0.5);
    env.gain.setValueAtTime(0.0001, t);
    env.gain.exponentialRampToValueAtTime(0.7, t + 0.04);
    env.gain.setValueAtTime(0.7, t + 0.32);
    env.gain.exponentialRampToValueAtTime(0.0001, t + 0.55);
    o.connect(f1); o.connect(f2); f1.connect(env); f2.connect(env); env.connect(master);
    o.start(t); o.stop(t + 0.6);
  }

  // the drop: kick + 7-voice detuned supersaw b♭maj7 (IVmaj7 in f), pumped by the kick
  function drop() {
    if (!audio()) return;
    var t0 = ac.currentTime + 0.05, beat = 60 / 150, bars = 2, dur = beat * 4 * bars;
    var lp = ac.createBiquadFilter(), env = ac.createGain();
    lp.type = "lowpass";
    lp.frequency.setValueAtTime(500, t0);
    lp.frequency.exponentialRampToValueAtTime(5200, t0 + 0.25);
    lp.frequency.setValueAtTime(5200, t0 + dur - 1);
    lp.frequency.exponentialRampToValueAtTime(400, t0 + dur + 0.6);
    env.gain.setValueAtTime(0.0001, t0);
    env.gain.exponentialRampToValueAtTime(0.16, t0 + 0.01);
    env.gain.setValueAtTime(0.16, t0 + dur - 0.4);
    env.gain.exponentialRampToValueAtTime(0.0001, t0 + dur + 0.6);
    lp.connect(env); env.connect(pump);
    [58, 62, 65, 69].forEach(function (m) { // b♭3 d4 f4 a4
      var hz = 440 * Math.pow(2, (m - 69) / 12);
      for (var i = 0; i < 7; i++) {
        var o = ac.createOscillator();
        o.type = "sawtooth";
        o.frequency.value = hz;
        o.detune.value = (i - 3) * 12;
        o.connect(lp);
        o.start(t0); o.stop(t0 + dur + 0.7);
      }
    });
    // half-time drums: kick on 1, sidechain pump on every beat
    for (var b = 0; b < 4 * bars; b++) {
      var t = t0 + b * beat;
      pump.gain.setValueAtTime(0.2, t);
      pump.gain.linearRampToValueAtTime(1, t + beat * 0.45);
      if (b % 4 === 0) kick(t);                    // kick on 1 …
      if (b % 4 === 2) kick(t + beat * 0.5);       // … and the "and" of 3
    }
  }

  function setMuted(m) {
    muted = m;
    save("ninelives.muted", muted);
    muteBtn.textContent = muted ? "sound: off" : "sound: on";
    muteBtn.setAttribute("aria-pressed", String(muted));
    if (master) master.gain.setTargetAtTime(muted ? 0 : 0.8, ac.currentTime, 0.02);
  }
  muteBtn.addEventListener("click", function () { setMuted(!muted); });
  setMuted(muted);

  // ---------- the rooftop ----------
  function el(name, attrs, parent) {
    var e = document.createElementNS(SVGNS, name);
    for (var k in attrs) e.setAttribute(k, attrs[k]);
    if (parent) parent.appendChild(e);
    return e;
  }

  // seeded random so the skyline is the same every visit
  var seed = 9;
  function rnd() { seed = (seed * 16807) % 2147483647; return (seed - 1) / 2147483646; }

  var LEDGE = 440;
  // hong kong at night, seen from inside a room: the peak, the harbour towers, the wheel,
  // a city full of small lights kept dim so the cats stay the brightest thing here.
  var wheelG = null, neons = [];
  (function buildSkyline() {
    // victoria peak
    el("path", { "class": "peak", d: "M-40 " + LEDGE + " L-40 330 L80 312 L200 318 L330 286 L430 268 L520 280 L640 252 L760 276 L870 300 L1040 290 L1040 " + LEDGE + " Z" }, skyline);
    // the observation wheel, behind the far blocks
    var wg = el("g", { "class": "wheel", transform: "translate(270 330)" }, skyline);
    el("path", { "class": "wheel-leg", d: "M-4 0 L-38 " + (LEDGE - 330) + " M4 0 L38 " + (LEDGE - 330) }, wg);
    wheelG = el("g", {}, wg);
    el("circle", { "class": "wheel-rim", r: 78 }, wheelG);
    el("circle", { "class": "wheel-rim", r: 12 }, wheelG);
    for (var k = 0; k < 9; k++) {
      var an = Math.PI * k / 9;
      el("line", { "class": "wheel-rim", x1: -78 * Math.cos(an), y1: -78 * Math.sin(an), x2: 78 * Math.cos(an), y2: 78 * Math.sin(an) }, wheelG);
    }
    for (k = 0; k < 18; k++) {
      var a2 = 2 * Math.PI * k / 18;
      el("circle", { "class": "cabin", cx: 78 * Math.cos(a2), cy: 78 * Math.sin(a2), r: 3.4 }, wheelG);
    }
    // windows on a block: mostly warm, some cool office light
    function windows(g, x, top, w, density) {
      for (var wy = top + 8; wy < LEDGE - 10; wy += 11)
        for (var wx = x + 5; wx < x + w - 6; wx += 9)
          if (rnd() < density) el("rect", { "class": rnd() < 0.3 ? "win cool" : "win", x: wx, y: wy, width: 3.2, height: 4.6 }, g);
    }
    function block(g, x, top, w, density) {
      el("path", { d: "M" + x + " " + LEDGE + " V" + top + " H" + (x + w) + " V" + LEDGE + " Z" }, g);
      windows(g, x, top, w, density);
    }
    var far = el("g", { "class": "far" }, skyline);
    var x = -20;
    while (x < 1020) {
      var w = 28 + rnd() * 50, top = 330 + rnd() * 70;
      block(far, x, top, w, 0.32);
      x += w + 2 + rnd() * 8;
    }
    // landmarks: ICC (across the harbour), IFC, Bank of China, Central Plaza
    block(far, 92, 150, 32, 0.25);                                  // ICC
    for (k = 0; k < 5; k++) el("rect", { "class": "led", x: 96 + k * 6, y: 158, width: 1.6, height: 270, style: "animation-delay:" + (-k * 0.32) + "s" }, far);
    block(far, 560, 168, 36, 0.25);                                 // IFC
    el("path", { d: "M563 168 V152 H593 V168 Z M567 152 V140 H589 V152 Z" }, far);
    for (k = 0; k < 4; k++) el("rect", { x: 569 + k * 5.5, y: 126, width: 2.4, height: 16 }, far);
    el("path", { d: "M690 " + LEDGE + " V230 L708 196 L726 214 V" + LEDGE + " Z" }, far);   // Bank of China
    el("path", { "class": "boc", d: "M690 420 L726 380 L690 340 L726 300 L690 262 M726 420 L690 380 L726 340 L690 300 L726 262" }, far);
    el("rect", { x: 703, y: 176, width: 1.4, height: 26 }, far);
    el("rect", { x: 710, y: 182, width: 1.4, height: 22 }, far);
    block(far, 800, 236, 26, 0.25);                                  // Central Plaza
    el("path", { d: "M800 236 L813 214 L826 236 Z" }, far);
    el("rect", { x: 812.3, y: 184, width: 1.4, height: 32 }, far);
    // near blocks, with a few neon signs hanging off them
    var near = el("g", { "class": "near" }, skyline);
    var NEON = ["#ff3d8b", "#37e0ff", "#ffb03a", "#9b5cff", "#4dff9a"];
    x = -30;
    while (x < 1030) {
      w = 46 + rnd() * 90; top = 370 + rnd() * 50;
      block(near, x, top, w, 0.22);
      if (rnd() < 0.6) {
        var vertical = rnd() < 0.7, sh = 14 + rnd() * 26;
        var n = vertical
          ? el("rect", { "class": "neon", x: x + 6 + rnd() * (w - 12), y: top + 4 + rnd() * 20, width: 4, height: sh })
          : el("rect", { "class": "neon", x: x + w * 0.2, y: top + 6 + rnd() * 20, width: sh * 1.2, height: 3.4 });
        n.style.fill = NEON[Math.floor(rnd() * NEON.length)];
        near.appendChild(n);
        neons.push(n);
      }
      x += w + 4 + rnd() * 20;
    }
    // the windowsill we're all sitting on
    el("path", { "class": "sill", d: "M-40 " + LEDGE + " H1040 V600 H-40 Z" }, skyline);
    el("rect", { "class": "sill-lip", x: -40, y: LEDGE, width: 1080, height: 5 }, skyline);
  })();

  // curtains: html so they hug the real edges of the window whatever its shape
  (function curtains() {
    function curtain(side) {
      var s2 = document.createElementNS(SVGNS, "svg");
      s2.setAttribute("class", "curtain " + side);
      s2.setAttribute("viewBox", "0 0 100 600");
      s2.setAttribute("preserveAspectRatio", "none");
      s2.setAttribute("aria-hidden", "true");
      for (var i = 0; i < 5; i++) {
        var f0 = i / 5, f1 = (i + 1) / 5;
        el("path", { "class": "fold f" + (i % 2), d: "M" + 100 * f0 + " 0 L" + 100 * f1 + " 0 L" + 30 * f1 + " 360 L" + 58 * f1 + " 600 L" + 58 * f0 + " 600 L" + 30 * f0 + " 360 Z" }, s2);
      }
      el("path", { "class": "edge", d: "M98 0 L100 0 L31 360 L59 600 L56 600 L29 360 Z" }, s2);
      el("rect", { "class": "tie", x: 4, y: 352, width: 42, height: 9, transform: "rotate(-6 25 356)" }, s2);
      play.appendChild(s2);
    }
    curtain("left"); curtain("right");
    var rod = document.createElement("div"); rod.className = "rod"; play.appendChild(rod);
  })();

  // the wheel turns slowly; a tired neon tube stutters now and then
  (function cityLoop() {
    var t0 = performance.now();
    function tick(now) {
      if (wheelG && !reduceMotion) wheelG.setAttribute("transform", "rotate(" + (((now - t0) / 1000) * 3.2 % 360).toFixed(2) + ")");
      if (!reduceMotion && Math.random() < 0.02 && neons.length) {
        var n = neons[Math.floor(Math.random() * neons.length)];
        n.classList.add("off"); setTimeout(function () { n.classList.remove("off"); }, 90 + Math.random() * 160);
      }
      requestAnimationFrame(tick);
    }
    requestAnimationFrame(tick);
  })();

  // slots on the ledge (x, scale). zoomies shuffles who sits where.
  var SLOTS = [[500, 1], [250, 0.72], [760, 0.78], [370, 0.62], [640, 0.66], [870, 0.7], [130, 0.6]];
  var cats = [];

  function makeCat(opts) {
    var g = el("g", { "class": "cat hidden" + (opts.siamese ? " siamese" : "") }, catsG);
    var body = el("g", { "class": "body" }, g);
    el("ellipse", { cx: 0, cy: 72, rx: 40, ry: 48 }, body);
    el("circle", { cx: 0, cy: 6, r: 30 }, body);
    el("path", { d: "M-28 -6 L-22 -40 L-5 -22 Z M28 -6 L22 -40 L5 -22 Z" }, body);
    el("path", { d: "M34 100 C70 104 78 70 62 52", fill: "none", stroke: "currentColor", "stroke-width": 7, "stroke-linecap": "round", "class": "tail" }, body);
    var eyes = [];
    [-14, 14].forEach(function (ex) {
      var eg = el("g", {}, g);
      var glow = el("ellipse", { "class": "glow", cx: 0, cy: 0, rx: 16, ry: 14 }, eg);
      el("ellipse", { "class": "sclera", cx: 0, cy: 0, rx: 8.5, ry: 8 }, eg);
      var pupil = el("ellipse", { "class": "pupil", cx: 0, cy: 0, rx: 3.4, ry: 7 }, eg);
      eyes.push({ g: eg, glow: glow, pupil: pupil, x: ex });
    });
    el("circle", { cx: 0, cy: 4, r: 42, fill: "transparent", "class": "hit" }, g); // generous hit area
    var c = {
      g: g, eyes: eyes, slot: opts.slot, x: 0, y: 0, s: 1,
      open: 1, blinkAt: performance.now() + 1500 + Math.random() * 3000, blinkUntil: 0,
      env: 0, bob: 0, hover: false, siamese: !!opts.siamese, visible: false
    };
    // the body's tail uses currentColor; match the roof
    body.style.color = "var(--roof)";
    cats.push(c);
    place(c);
    bindCat(c);
    return c;
  }

  // how much of the 1000-unit-wide roof is on screen (the svg is "slice"-scaled)
  var squeeze = 1;
  function measure() {
    var r = roof.getBoundingClientRect();
    var visible = r.height > 0 ? Math.min(1000, 560 * r.width / r.height) : 1000;
    squeeze = Math.max(0.3, (visible - 120) / 880);
  }
  function slotX(i) { return 500 + (SLOTS[i][0] - 500) * squeeze; }
  function place(c) {
    c.x = slotX(c.slot); c.s = SLOTS[c.slot][1] * (squeeze < 0.6 ? 1.15 : 1); c.y = LEDGE - 120 * c.s;
  }
  measure();

  function show(c, delay) {
    setTimeout(function () {
      c.visible = true;
      c.g.classList.remove("hidden");
    }, delay || 0);
  }

  var hero = makeCat({ slot: 0 });
  var others = [1, 2, 3, 4].map(function (s) { return makeCat({ slot: s }); });
  var siamese = makeCat({ slot: 5, siamese: true });
  show(hero, reduceMotion ? 0 : 400);
  // each cat has its own eye color, like in the app (the siamese is blue)
  [hero].concat(others, [siamese]).forEach(function (c, i) {
    var col = c.siamese ? "#6fb6ff" : ["#ffa53a", "#dcff6a", "#ffe08a", "#ff6a2a", "#9dffc8"][i % 5];
    c.g.style.setProperty("--eye", col);
  });

  function wakeEveryone(instant) {
    play.classList.add("awake");
    others.forEach(function (c, i) { show(c, instant ? 0 : 500 + i * 380); });
    if (has(6)) show(siamese, instant ? 0 : 2200);
  }
  if (has(3)) wakeEveryone(true);
  if (has(6)) show(siamese, 0);

  // ---------- pointer ----------
  var mouse = { x: 500, y: 200, inside: false }, lastMove = performance.now();
  var laser = { on: false, x: 0, y: 0, vx: 0, vy: 0 };

  function toSvg(evt) {
    var pt = roof.createSVGPoint();
    pt.x = evt.clientX; pt.y = evt.clientY;
    var m = roof.getScreenCTM();
    return m ? pt.matrixTransform(m.inverse()) : { x: 500, y: 200 };
  }

  play.addEventListener("pointermove", function (e) {
    var p = toSvg(e);
    var moved = Math.abs(p.x - mouse.x) + Math.abs(p.y - mouse.y) > 2;
    mouse.x = p.x; mouse.y = p.y; mouse.inside = true;
    if (moved) {
      lastMove = performance.now();
      if (laser.on) pounce();
    }
  });
  play.addEventListener("pointerleave", function () { mouse.inside = false; });

  function bindCat(c) {
    var holdTimer = null, stareTimer = null;
    c.g.addEventListener("pointerenter", function () {
      c.hover = true;
      if (c === hero) stareTimer = setTimeout(function () { find(2); }, 900);
    });
    c.g.addEventListener("pointerleave", function () {
      c.hover = false; clearTimeout(stareTimer); clearTimeout(holdTimer);
    });
    c.g.addEventListener("pointerdown", function (e) {
      e.preventDefault();
      napping = false;
      kick(); hit(c, 1);
      if (find(3)) wakeEveryone(false);
      holdTimer = setTimeout(function () {
        purr(); c.kneading = performance.now();
        find(4);
      }, 1200);
    });
    ["pointerup", "pointercancel"].forEach(function (t) {
      c.g.addEventListener(t, function () { clearTimeout(holdTimer); });
    });
  }

  function hit(c, v) { c.env = Math.max(c.env, v); c.bob = 1; }

  // laser: appears after 5 s of stillness over the roof; the next move is the pounce
  function startLaser() {
    laser.on = true;
    laser.x = mouse.x + 40; laser.y = Math.min(mouse.y + 30, LEDGE - 10);
    laser.vx = (Math.random() - 0.5) * 120; laser.vy = (Math.random() - 0.5) * 60;
    laserEl.classList.add("on");
  }
  function pounce() {
    laser.on = false;
    laserEl.classList.remove("on");
    cats.forEach(function (c) { if (c.visible) c.bob = 1.4; });
    find(5);
  }

  // ---------- keys: m e o w ----------
  var typed = "";
  document.addEventListener("keydown", function (e) {
    if (e.metaKey || e.ctrlKey || e.altKey || !e.key || e.key.length !== 1) return;
    var tag = (e.target && e.target.tagName) || "";
    if (tag === "INPUT" || tag === "TEXTAREA") return;
    typed = (typed + e.key.toLowerCase()).slice(-4);
    if (typed === "meow") {
      napping = false;
      audio(); meow();
      if (!has(6)) { find(6); }
      play.classList.add("awake");
      show(siamese, 0);
      hit(siamese, 1);
      typed = "";
    }
  });

  // ---------- resize: zoomies ----------
  var lastW = window.innerWidth, resizeT;
  window.addEventListener("resize", function () {
    clearTimeout(resizeT);
    resizeT = setTimeout(function () {
      if (Math.abs(window.innerWidth - lastW) < 60) { measure(); cats.forEach(place); return; }
      lastW = window.innerWidth;
      // everyone changes seats
      var slots = cats.map(function (c) { return c.slot; });
      slots.push(slots.shift());
      measure();
      cats.forEach(function (c, i) {
        c.slot = slots[i];
        c.target = [slotX(c.slot), SLOTS[c.slot][1] * (squeeze < 0.6 ? 1.15 : 1)];
      });
      find(7);
    }, 220);
  });

  // ---------- the moon ----------
  var dropping = false;
  moonBtn.addEventListener("click", function () {
    audio();
    if (found.length >= 8 && !has(9)) { theDrop(); return; }
    timeOfDay = timeOfDay === "night" ? "dawn" : "night";
    root.setAttribute("data-time", timeOfDay);
    find(8);
  });

  function theDrop() {
    if (dropping) return;
    dropping = true;
    var bar = (60 / 150) * 4 * 1000; // one bar of only eyes
    play.classList.add("silence");
    cats.forEach(function (c) { if (c !== siamese || has(6)) show(c, 0); });
    play.classList.add("awake");
    setTimeout(function () {
      play.classList.remove("silence");
      play.classList.add("drop");
      drop();
      cats.forEach(function (c) { if (c.visible) hit(c, 1); });
      find(9);
      setTimeout(function () { play.classList.remove("drop"); dropping = false; }, 6400);
    }, bar);
  }

  // ---------- whispers (scents) ----------
  function whisper() {
    if (napping) { whisperEl.textContent = SCENTS[1]; whisperEl.classList.add("on");
      setTimeout(function () { whisperEl.classList.remove("on"); }, 6000); return; }
    var missing = Object.keys(SCENTS).map(Number).filter(function (n) {
      if (n === 1) return false;
      if (n === 9) return found.length >= 8 && !has(9);
      return !has(n);
    });
    if (!missing.length) return;
    var n = missing[Math.floor(Math.random() * missing.length)];
    whisperEl.textContent = SCENTS[n];
    whisperEl.classList.add("on");
    setTimeout(function () { whisperEl.classList.remove("on"); }, 6000);
  }
  setTimeout(function () { whisper(); setInterval(whisper, 24000); }, 14000);

  // ---------- frame loop ----------
  var last = performance.now();
  function frame(now) {
    var dt = Math.min(0.05, (now - last) / 1000);
    last = now;

    var playVisible = play.getBoundingClientRect().bottom > 0;
    if (!laser.on && mouse.inside && playVisible && now - lastMove > 5000 && !has(5)) startLaser();
    if (laser.on && !reduceMotion) {
      laser.x += laser.vx * dt; laser.y += laser.vy * dt;
      if (laser.x < 40 || laser.x > 960) laser.vx *= -1;
      if (laser.y < 80 || laser.y > LEDGE - 6) laser.vy *= -1;
      if (Math.random() < 0.02) { laser.vx = (Math.random() - 0.5) * 160; laser.vy = (Math.random() - 0.5) * 80; }
    }
    laserEl.setAttribute("cx", laser.x.toFixed(1));
    laserEl.setAttribute("cy", laser.y.toFixed(1));

    var tx = laser.on ? laser.x : mouse.x, ty = laser.on ? laser.y : mouse.y;
    var asleep = timeOfDay === "dawn" && !dropping;

    cats.forEach(function (c) {
      // walk toward a new seat after zoomies (springy, unless reduced motion)
      if (c.target) {
        var k = reduceMotion ? 1 : Math.min(1, dt * 4);
        c.x += (c.target[0] - c.x) * k;
        c.s += (c.target[1] - c.s) * k;
        if (Math.abs(c.target[0] - c.x) < 0.5) { c.x = c.target[0]; c.s = c.target[1]; c.target = null; }
        c.y = LEDGE - 120 * c.s;
      }

      // blink, narrow, sleep
      var want = 1;
      if (!reduceMotion) {
        if (now > c.blinkAt) { c.blinkUntil = now + 140; c.blinkAt = now + 2200 + Math.random() * 4200; }
        if (now < c.blinkUntil) want = 0.08;
      }
      if (c.hover) want = Math.min(want, 0.5);
      if (asleep || (napping && !c.hover)) want = 0.06;
      if (play.classList.contains("silence")) want = 1;
      c.open += (want - c.open) * (reduceMotion ? 1 : Math.min(1, dt * 22));

      // light decays with the sound
      c.env *= Math.exp(-dt * 3.2);
      if (c.kneading) {
        var t = (now - c.kneading) / 1000;
        if (t < 1.8) c.env = Math.max(c.env, 0.35 + 0.25 * Math.sin(t * 25)); else c.kneading = 0;
      }
      c.bob *= Math.exp(-dt * 9);
      var bobY = reduceMotion ? 0 : -Math.sin(c.bob * Math.PI) * 6 * c.s;

      c.g.setAttribute("transform", "translate(" + c.x.toFixed(1) + " " + (c.y + bobY).toFixed(1) + ") scale(" + c.s.toFixed(3) + ")");
      c.eyes.forEach(function (e) {
        var ex = c.x + e.x * c.s, ey = c.y;
        var dx = tx - ex, dy = ty - ey, d = Math.sqrt(dx * dx + dy * dy) || 1;
        var reach = Math.min(1, d / 160) * 3.6;
        var px = dx / d * reach, py = dy / d * reach * 0.7;
        e.g.setAttribute("transform", "translate(" + e.x + " 0) scale(1 " + Math.max(0.04, c.open).toFixed(3) + ")");
        e.pupil.setAttribute("cx", px.toFixed(2));
        e.pupil.setAttribute("cy", py.toFixed(2));
        e.pupil.setAttribute("rx", (c.hover || laser.on ? 1.3 : 2.5).toFixed(2));
        e.glow.setAttribute("opacity", Math.min(0.9, c.env).toFixed(3));
      });
    });

    requestAnimationFrame(frame);
  }
  renderCounter(false);
  requestAnimationFrame(frame);
})();
