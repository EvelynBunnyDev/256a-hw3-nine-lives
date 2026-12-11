/* nine lives: lanes.
   the document is the floor under the sill: every section is a cat's lane.
   a lane's header is a pair of closed eyes and a plain label; click it and the eyes open,
   a small note sounds (the eyes glow only while it does), and the section fades in.
   separate from site.js on purpose: if the toy breaks, the document still works.
   no js at all → every lane is simply open (.no-js). */

/* one IIFE so nothing leaks into the global scope next to site.js.
   it rewrites each section's markup into a lane, then wires up sound, links,
   deep links, the "open everything" button and the little eye animations. */
(function () {
  "use strict";
  var root = document.documentElement;
  // index.html ships with class="no-js", and style.css keeps every lane open under it.
  // only once this script is actually running is it safe to let lanes close.
  root.classList.remove("no-js");

  // eye colors cycle per lane; the first five match the cats' eyes in site.js
  var EYES = ["#ffa53a", "#dcff6a", "#ffe08a", "#ff6a2a", "#9dffc8", "#6fb6ff", "#7dffe0", "#ffcf7a"];
  // midi notes, F major pentatonic climbing from F4 (65): each lane has its own note, so opened
  // lanes stack into a chord. the 16th note (100, an E) only plays for after-hours, the hidden lane.
  var NOTES = [65, 67, 69, 72, 74, 77, 79, 81, 84, 86, 89, 91, 93, 96, 98, 100];
  var reduce = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  // a bit longer than the .55s collapse in style.css, so the lane finishes folding before it is hidden
  var CLOSE_MS = reduce ? 0 : 600;

  var secs = Array.prototype.slice.call(document.querySelectorAll("main .sec"));
  var countEl = document.getElementById("lane-count");
  var allBtn = document.getElementById("open-all");
  var morning = document.getElementById("morning");

  // ---------- build the lanes ----------
  /* turns each <section class="sec"> into a lane: the h2 becomes a toggle button with eyes,
     and .body gets wrapped in .reveal > .inner. the two wrappers exist for the css height trick:
     .reveal animates grid-template-rows 0fr to 1fr, which can tween to "auto" height. */
  secs.forEach(function (sec, i) {
    var h2 = sec.querySelector("h2"), body = sec.querySelector(".body");
    if (!h2 || !body) return;
    sec.style.setProperty("--eye", sec.classList.contains("after-hours") ? "#ff4f9a" : EYES[i % EYES.length]);
    // pull the section number out of the heading so it can sit in its own column in the button
    var nEl = h2.querySelector(".n");
    var n = nEl ? nEl.textContent.trim() : "";
    if (nEl) nEl.remove();
    var label = h2.textContent.trim();
    var id = sec.id || ("lane-" + i);
    // a real <button> inside the h2 keeps the heading in the outline and gives keyboard + screen
    // reader support for free; aria-expanded / aria-controls announce it as a disclosure
    var btn = document.createElement("button");
    btn.type = "button";
    btn.className = "lane";
    btn.setAttribute("aria-expanded", "false");
    btn.setAttribute("aria-controls", id + "-body");
    // the eyes and the open/close hint are decoration; the label is what gets read out
    btn.innerHTML = '<span class="n"></span><span class="eyes" aria-hidden="true"><span class="eye"></span><span class="eye"></span></span><span class="label"></span><span class="hint" aria-hidden="true">open</span>';
    // text goes in via textContent, never the html string, so heading text can't inject markup
    btn.querySelector(".n").textContent = n;
    btn.querySelector(".label").textContent = label;
    h2.textContent = "";
    h2.appendChild(btn);

    var reveal = document.createElement("div"); reveal.className = "reveal";
    var inner = document.createElement("div"); inner.className = "inner"; inner.id = id + "-body";
    body.parentNode.insertBefore(reveal, body);
    reveal.appendChild(inner); inner.appendChild(body);
    // hidden="until-found" hides the content but leaves it in find-in-page and #fragment
    // navigation. plain hidden or display:none would make closed lanes unsearchable.
    // browsers without support treat it as ordinary hidden, and clicking still opens the lane.
    inner.setAttribute("hidden", "until-found");
    // find-in-page reaches closed lanes; the browser fires beforematch just before revealing.
    // it removes the attribute itself, so open() only has to sync the lane's class, aria and count.
    // quiet: a search hit shouldn't make a sound.
    inner.addEventListener("beforematch", function () { open(sec, { quiet: true }); });

    // per-lane state hangs off the element itself; timer is the pending re-hide from close()
    sec._lane = { btn: btn, inner: inner, note: NOTES[i % NOTES.length], timer: 0 };
    btn.addEventListener("click", function () { toggle(sec); });
  });

  // ---------- sound: one soft pluck per opening ----------
  var ctx = null;
  /* true if the page is muted. reads the toy's mute button first, since site.js keeps it current,
     then falls back to the same localStorage key in case site.js never ran. */
  function muted() {
    var m = document.getElementById("mute");
    if (m && (m.getAttribute("aria-pressed") === "true" || /off/.test(m.textContent))) return true;
    // localStorage can throw (storage disabled, some private modes) and JSON.parse can throw on junk
    try { return !!JSON.parse(localStorage.getItem("ninelives.muted")); } catch (e) { return false; }
  }
  /* plays one short bell-ish note for the given midi number.
     the AudioContext is made lazily here, because pluck only runs from a click: browsers start
     audio created before a user gesture suspended, and won't let it play. */
  function pluck(midi) {
    if (muted()) return;
    try {
      ctx = ctx || new (window.AudioContext || window.webkitAudioContext)();
      if (ctx.state === "suspended") ctx.resume();
      // midi to hz: A4 (69) is 440, and each semitone is a factor of 2^(1/12)
      var t = ctx.currentTime, f = 440 * Math.pow(2, (midi - 69) / 12);
      var o = ctx.createOscillator(), o2 = ctx.createOscillator(), g = ctx.createGain();
      o.type = "triangle"; o.frequency.value = f;
      // a quiet sine an octave up, a hair sharp (2.001) so it beats slowly against the triangle
      o2.type = "sine"; o2.frequency.value = f * 2.001;
      var g2 = ctx.createGain(); g2.gain.value = 0.25;
      o.connect(g); o2.connect(g2); g2.connect(g); g.connect(ctx.destination);
      // pluck envelope: 8 ms attack, then a 0.6 s exponential decay. exponential ramps can't
      // start from or reach 0, hence 0.0001 (about -80 dB, inaudible). 0.07 keeps it soft.
      g.gain.setValueAtTime(0.0001, t);
      g.gain.exponentialRampToValueAtTime(0.07, t + 0.008);
      g.gain.exponentialRampToValueAtTime(0.0001, t + 0.6);
      // stop a little after the envelope is already silent, so the cut never clicks
      o.start(t); o2.start(t); o.stop(t + 0.65); o2.stop(t + 0.65);
    } catch (e) { /* no audio is fine */ }
  }

  // ---------- open / close ----------
  /* opens a lane. opts.quiet skips the pluck and the eye glow, for opens the reader didn't
     click for directly (find-in-page, deep links, printing). safe to call on an open lane. */
  function open(sec, opts) {
    var L = sec._lane; if (!L || sec.classList.contains("open")) return;
    opts = opts || {};
    // cancel a close that is still waiting to re-hide this lane
    clearTimeout(L.timer);
    L.inner.removeAttribute("hidden");
    // reading offsetHeight forces a layout with the closed styles; without it the browser
    // would batch the unhide and the .open class together and skip the transition
    void L.inner.offsetHeight;                 // let the closed state paint first, so it fades
    sec.classList.add("open");
    L.btn.setAttribute("aria-expanded", "true");
    L.btn.querySelector(".hint").textContent = "close";
    if (!opts.quiet) {
      pluck(L.note);
      // .singing makes the eyes glow; 600 ms matches the length of the pluck
      sec.classList.add("singing");
      setTimeout(function () { sec.classList.remove("singing"); }, 600);
    }
    update();
  }
  /* closes a lane: the css collapse starts right away, and hidden="until-found" goes back on
     only after CLOSE_MS, once the animation is done (hiding at once would cut it off). */
  function close(sec) {
    var L = sec._lane; if (!L || !sec.classList.contains("open")) return;
    sec.classList.remove("open", "singing");
    L.btn.setAttribute("aria-expanded", "false");
    L.btn.querySelector(".hint").textContent = "open";
    L.timer = setTimeout(function () { L.inner.setAttribute("hidden", "until-found"); }, CLOSE_MS);
    update();
  }
  /* click handler body for a lane button */
  function toggle(sec) { sec.classList.contains("open") ? close(sec) : open(sec); }

  /* lanes that count right now. after-hours stays [hidden] until the toy's 9/9,
     so it is left out of "x/y open" and "open everything" until then. */
  function visible() { return secs.filter(function (s) { return s._lane && !s.hidden; }); }
  /* refreshes everything that depends on how many lanes are open: the counter (aria-live, so
     screen readers hear the new count), the open-all button and the "good morning" line. */
  function update() {
    var v = visible(), o = v.filter(function (s) { return s.classList.contains("open"); }).length;
    // innerHTML is safe here: o and v.length are numbers
    if (countEl) countEl.innerHTML = "<b>" + o + "</b>/" + v.length + " lanes open";
    var all = o === v.length;
    // aria-pressed tells assistive tech the button is a toggle, and which way it is set
    if (allBtn) { allBtn.textContent = all ? "close everything" : "open everything"; allBtn.setAttribute("aria-pressed", String(all)); }
    // only touch the dom when the value actually changes
    if (morning && morning.hidden !== !all) morning.hidden = !all;
  }

  // open everything (for graders, and for printing): a quick arpeggio up the floor
  /* if every lane is open, closes them all at once. otherwise opens them 45 ms apart, top to
     bottom, and only every third lane sounds, so it is an arpeggio and not a wall of notes.
     reduced motion opens everything at once, silently. */
  if (allBtn) allBtn.addEventListener("click", function () {
    var v = visible(), all = v.every(function (s) { return s.classList.contains("open"); });
    v.forEach(function (s, i) {
      if (all) close(s);
      else if (reduce) open(s, { quiet: true });
      else setTimeout(function () { open(s, { quiet: i % 3 !== 0 }); }, i * 45);
    });
  });
  // the print css forces .reveal open, but content still under hidden="until-found" stays
  // invisible, so the attribute has to come off before printing
  window.addEventListener("beforeprint", function () { visible().forEach(function (s) { open(s, { quiet: true }); }); });

  // ---------- links: any in-page anchor opens its lane, then scrolls to it ----------
  /* finds the lane holding the element with this id: the section itself, or its nearest
     .sec ancestor for links into the middle of a section. null if there is none. */
  function laneFor(id) {
    var t = id && document.getElementById(id);
    return t ? (t.classList.contains("sec") ? t : t.closest && t.closest(".sec")) : null;
  }
  /* opens the lane for id and scrolls to it. smooth means the reader clicked something, so it
     also plucks; page-load hashes jump straight there, silently. returns false if id isn't in a
     lane, so the caller can let the browser handle the link normally. */
  function go(id, smooth) {
    var sec = laneFor(id); if (!sec || !sec._lane) return false;
    open(sec, { quiet: !smooth });
    var target = document.getElementById(id);
    // wait a tick so the lane is unhidden and laid out, otherwise the scroll aims at old positions
    setTimeout(function () { target.scrollIntoView({ behavior: smooth && !reduce ? "smooth" : "auto", block: "start" }); }, 30);
    return true;
  }
  // one delegated listener covers every in-page link, including the nav and the toy's "plain version" link
  document.addEventListener("click", function (e) {
    var a = e.target.closest && e.target.closest('a[href^="#"]');
    if (!a) return;
    var id = decodeURIComponent(a.getAttribute("href").slice(1));
    // replaceState updates the url without firing hashchange or making the browser jump on its own
    if (go(id, true)) { e.preventDefault(); history.replaceState(null, "", "#" + id); }
  });
  // back/forward and hand-typed hashes
  window.addEventListener("hashchange", function () { go(location.hash.slice(1), true); });

  // testing hook + deep links: ?open=video,how-to-run or ?open=all, or a #hash
  var q = (location.search.match(/[?&]open=([^&]+)/) || [])[1];
  if (q) root.classList.add("instant");   // deep links land already open, no fade
  // an unknown id gives laneFor null; {} has no _lane, so open() quietly does nothing
  if (q) decodeURIComponent(q).split(",").forEach(function (id) {
    if (id === "all") visible().forEach(function (s) { open(s, { quiet: true }); }); else open(laneFor(id) || {}, { quiet: true });
  });
  if (location.hash) go(location.hash.slice(1), false);

  // the toy reveals after-hours at 9/9; make it count once it appears
  // (site.js only flips the hidden attribute, so watching that attribute is enough)
  var mo = new MutationObserver(update);
  secs.forEach(function (s) { mo.observe(s, { attributes: true, attributeFilter: ["hidden"] }); });
  update();
  // drop .instant after the deep-linked lanes have rendered open, so later clicks animate again
  if (q) setTimeout(function () { root.classList.remove("instant"); }, 50);

  // ---------- eyes: pupils follow the mouse, open lanes blink now and then ----------
  // maps the pointer's x across the window to a -2px..+2px shift in --look, which style.css
  // applies to every pupil. one css variable on the root is far cheaper than touching each eye.
  // passive: the handler never calls preventDefault, so the browser need not wait on it.
  document.addEventListener("pointermove", function (e) {
    var x = (e.clientX / Math.max(1, window.innerWidth) - 0.5) * 4;
    root.style.setProperty("--look", x.toFixed(2) + "px");
  }, { passive: true });
  // every 1.4 s, a 60% chance that one random open lane blinks for 120 ms.
  // the randomness keeps it from reading as a metronome. off entirely under reduced motion.
  if (!reduce) setInterval(function () {
    var o = secs.filter(function (s) { return s.classList.contains("open"); });
    if (!o.length || Math.random() < 0.4) return;
    var s = o[Math.floor(Math.random() * o.length)];
    s.classList.add("blink");
    setTimeout(function () { s.classList.remove("blink"); }, 120);
  }, 1400);

  // ---------- a paw print where you click (in the document) ----------
  // a paw in a 24x24 box: one pad and four toes
  var PAW = '<svg viewBox="0 0 24 24" aria-hidden="true"><ellipse cx="12" cy="16" rx="5" ry="4"/><circle cx="5" cy="10" r="2"/><circle cx="9.5" cy="6.5" r="2"/><circle cx="14.5" cy="6.5" r="2"/><circle cx="19" cy="10" r="2"/></svg>';
  /* stamps a paw print at the click, tinted with that lane's eye color. the print is
     position: fixed, so viewport clientX/clientY are the right coordinates. pointer-events: none
     in the css means it never blocks the next click. skipped under reduced motion. */
  if (!reduce) document.querySelector("main").addEventListener("pointerdown", function (e) {
    // primary button only, so right-click menus and middle-click don't leave prints
    if (e.button !== 0) return;
    var sec = e.target.closest && e.target.closest(".sec");
    var p = document.createElement("span");
    p.className = "pawprint";
    p.innerHTML = PAW;
    p.style.left = e.clientX + "px"; p.style.top = e.clientY + "px";
    // a random tilt within plus or minus 25 degrees, so a row of clicks looks like walking
    p.style.setProperty("--rot", (Math.random() * 50 - 25).toFixed(0) + "deg");
    if (sec) p.style.setProperty("--paw", getComputedStyle(sec).getPropertyValue("--eye"));
    document.body.appendChild(p);
    // the css fade is 1.1 s; remove the node just after so prints don't pile up in the dom
    setTimeout(function () { p.remove(); }, 1200);
  });
})();
