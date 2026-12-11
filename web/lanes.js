/* nine lives — lanes.
   the document is the floor under the sill: every section is a cat's lane.
   a lane's header is a pair of closed eyes and a plain label; click it and the eyes open,
   a small note sounds (the eyes glow only while it does), and the section fades in.
   separate from site.js on purpose: if the toy breaks, the document still works.
   no js at all → every lane is simply open (.no-js). */
(function () {
  "use strict";
  var root = document.documentElement;
  root.classList.remove("no-js");

  var EYES = ["#ffa53a", "#dcff6a", "#ffe08a", "#ff6a2a", "#9dffc8", "#6fb6ff", "#7dffe0", "#ffcf7a"];
  // F major pentatonic, two octaves: each lane has its own note, so opened lanes make a chord
  var NOTES = [65, 67, 69, 72, 74, 77, 79, 81, 84, 86, 89, 91, 93, 96, 98, 100];
  var reduce = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  var CLOSE_MS = reduce ? 0 : 600;

  var secs = Array.prototype.slice.call(document.querySelectorAll("main .sec"));
  var countEl = document.getElementById("lane-count");
  var allBtn = document.getElementById("open-all");
  var morning = document.getElementById("morning");

  // ---------- build the lanes ----------
  secs.forEach(function (sec, i) {
    var h2 = sec.querySelector("h2"), body = sec.querySelector(".body");
    if (!h2 || !body) return;
    sec.style.setProperty("--eye", sec.classList.contains("after-hours") ? "#ff4f9a" : EYES[i % EYES.length]);
    var nEl = h2.querySelector(".n");
    var n = nEl ? nEl.textContent.trim() : "";
    if (nEl) nEl.remove();
    var label = h2.textContent.trim();
    var id = sec.id || ("lane-" + i);
    var btn = document.createElement("button");
    btn.type = "button";
    btn.className = "lane";
    btn.setAttribute("aria-expanded", "false");
    btn.setAttribute("aria-controls", id + "-body");
    btn.innerHTML = '<span class="n"></span><span class="eyes" aria-hidden="true"><span class="eye"></span><span class="eye"></span></span><span class="label"></span><span class="hint" aria-hidden="true">open</span>';
    btn.querySelector(".n").textContent = n;
    btn.querySelector(".label").textContent = label;
    h2.textContent = "";
    h2.appendChild(btn);

    var reveal = document.createElement("div"); reveal.className = "reveal";
    var inner = document.createElement("div"); inner.className = "inner"; inner.id = id + "-body";
    body.parentNode.insertBefore(reveal, body);
    reveal.appendChild(inner); inner.appendChild(body);
    inner.setAttribute("hidden", "until-found");
    // find-in-page reaches closed lanes; the browser fires beforematch just before revealing
    inner.addEventListener("beforematch", function () { open(sec, { quiet: true }); });

    sec._lane = { btn: btn, inner: inner, note: NOTES[i % NOTES.length], timer: 0 };
    btn.addEventListener("click", function () { toggle(sec); });
  });

  // ---------- sound: one soft pluck per opening ----------
  var ctx = null;
  function muted() {
    var m = document.getElementById("mute");
    if (m && (m.getAttribute("aria-pressed") === "true" || /off/.test(m.textContent))) return true;
    try { return !!JSON.parse(localStorage.getItem("ninelives.muted")); } catch (e) { return false; }
  }
  function pluck(midi) {
    if (muted()) return;
    try {
      ctx = ctx || new (window.AudioContext || window.webkitAudioContext)();
      if (ctx.state === "suspended") ctx.resume();
      var t = ctx.currentTime, f = 440 * Math.pow(2, (midi - 69) / 12);
      var o = ctx.createOscillator(), o2 = ctx.createOscillator(), g = ctx.createGain();
      o.type = "triangle"; o.frequency.value = f;
      o2.type = "sine"; o2.frequency.value = f * 2.001;
      var g2 = ctx.createGain(); g2.gain.value = 0.25;
      o.connect(g); o2.connect(g2); g2.connect(g); g.connect(ctx.destination);
      g.gain.setValueAtTime(0.0001, t);
      g.gain.exponentialRampToValueAtTime(0.07, t + 0.008);
      g.gain.exponentialRampToValueAtTime(0.0001, t + 0.6);
      o.start(t); o2.start(t); o.stop(t + 0.65); o2.stop(t + 0.65);
    } catch (e) { /* no audio is fine */ }
  }

  // ---------- open / close ----------
  function open(sec, opts) {
    var L = sec._lane; if (!L || sec.classList.contains("open")) return;
    opts = opts || {};
    clearTimeout(L.timer);
    L.inner.removeAttribute("hidden");
    void L.inner.offsetHeight;                 // let the closed state paint first, so it fades
    sec.classList.add("open");
    L.btn.setAttribute("aria-expanded", "true");
    L.btn.querySelector(".hint").textContent = "close";
    if (!opts.quiet) {
      pluck(L.note);
      sec.classList.add("singing");
      setTimeout(function () { sec.classList.remove("singing"); }, 600);
    }
    update();
  }
  function close(sec) {
    var L = sec._lane; if (!L || !sec.classList.contains("open")) return;
    sec.classList.remove("open", "singing");
    L.btn.setAttribute("aria-expanded", "false");
    L.btn.querySelector(".hint").textContent = "open";
    L.timer = setTimeout(function () { L.inner.setAttribute("hidden", "until-found"); }, CLOSE_MS);
    update();
  }
  function toggle(sec) { sec.classList.contains("open") ? close(sec) : open(sec); }

  function visible() { return secs.filter(function (s) { return s._lane && !s.hidden; }); }
  function update() {
    var v = visible(), o = v.filter(function (s) { return s.classList.contains("open"); }).length;
    if (countEl) countEl.innerHTML = "<b>" + o + "</b>/" + v.length + " lanes open";
    var all = o === v.length;
    if (allBtn) { allBtn.textContent = all ? "close everything" : "open everything"; allBtn.setAttribute("aria-pressed", String(all)); }
    if (morning && morning.hidden !== !all) morning.hidden = !all;
  }

  // open everything (for graders, and for printing) — a quick arpeggio up the floor
  if (allBtn) allBtn.addEventListener("click", function () {
    var v = visible(), all = v.every(function (s) { return s.classList.contains("open"); });
    v.forEach(function (s, i) {
      if (all) close(s);
      else if (reduce) open(s, { quiet: true });
      else setTimeout(function () { open(s, { quiet: i % 3 !== 0 }); }, i * 45);
    });
  });
  window.addEventListener("beforeprint", function () { visible().forEach(function (s) { open(s, { quiet: true }); }); });

  // ---------- links: any in-page anchor opens its lane, then scrolls to it ----------
  function laneFor(id) {
    var t = id && document.getElementById(id);
    return t ? (t.classList.contains("sec") ? t : t.closest && t.closest(".sec")) : null;
  }
  function go(id, smooth) {
    var sec = laneFor(id); if (!sec || !sec._lane) return false;
    open(sec, { quiet: !smooth });
    var target = document.getElementById(id);
    setTimeout(function () { target.scrollIntoView({ behavior: smooth && !reduce ? "smooth" : "auto", block: "start" }); }, 30);
    return true;
  }
  document.addEventListener("click", function (e) {
    var a = e.target.closest && e.target.closest('a[href^="#"]');
    if (!a) return;
    var id = decodeURIComponent(a.getAttribute("href").slice(1));
    if (go(id, true)) { e.preventDefault(); history.replaceState(null, "", "#" + id); }
  });
  window.addEventListener("hashchange", function () { go(location.hash.slice(1), true); });

  // testing hook + deep links: ?open=video,how-to-run or ?open=all, or a #hash
  var q = (location.search.match(/[?&]open=([^&]+)/) || [])[1];
  if (q) root.classList.add("instant");   // deep links land already open, no fade
  if (q) decodeURIComponent(q).split(",").forEach(function (id) {
    if (id === "all") visible().forEach(function (s) { open(s, { quiet: true }); }); else open(laneFor(id) || {}, { quiet: true });
  });
  if (location.hash) go(location.hash.slice(1), false);

  // the toy reveals after-hours at 9/9; make it count once it appears
  var mo = new MutationObserver(update);
  secs.forEach(function (s) { mo.observe(s, { attributes: true, attributeFilter: ["hidden"] }); });
  update();
  if (q) setTimeout(function () { root.classList.remove("instant"); }, 50);

  // ---------- eyes: pupils follow the mouse, open lanes blink now and then ----------
  document.addEventListener("pointermove", function (e) {
    var x = (e.clientX / Math.max(1, window.innerWidth) - 0.5) * 4;
    root.style.setProperty("--look", x.toFixed(2) + "px");
  }, { passive: true });
  if (!reduce) setInterval(function () {
    var o = secs.filter(function (s) { return s.classList.contains("open"); });
    if (!o.length || Math.random() < 0.4) return;
    var s = o[Math.floor(Math.random() * o.length)];
    s.classList.add("blink");
    setTimeout(function () { s.classList.remove("blink"); }, 120);
  }, 1400);

  // ---------- a paw print where you click (in the document) ----------
  var PAW = '<svg viewBox="0 0 24 24" aria-hidden="true"><ellipse cx="12" cy="16" rx="5" ry="4"/><circle cx="5" cy="10" r="2"/><circle cx="9.5" cy="6.5" r="2"/><circle cx="14.5" cy="6.5" r="2"/><circle cx="19" cy="10" r="2"/></svg>';
  if (!reduce) document.querySelector("main").addEventListener("pointerdown", function (e) {
    if (e.button !== 0) return;
    var sec = e.target.closest && e.target.closest(".sec");
    var p = document.createElement("span");
    p.className = "pawprint";
    p.innerHTML = PAW;
    p.style.left = e.clientX + "px"; p.style.top = e.clientY + "px";
    p.style.setProperty("--rot", (Math.random() * 50 - 25).toFixed(0) + "deg");
    if (sec) p.style.setProperty("--paw", getComputedStyle(sec).getPropertyValue("--eye"));
    document.body.appendChild(p);
    setTimeout(function () { p.remove(); }, 1200);
  });
})();
