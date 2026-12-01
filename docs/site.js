/* Glowline Landing Page & 1:1 Interactive macOS Simulator Engine */
(function () {
  "use strict";

  const params = new URLSearchParams(window.location.search);
  const isRecordMode = params.get("record") === "1";
  if (isRecordMode) {
    document.body.classList.add("record-mode");
  }

  /* =========================================================
     STATE
     ========================================================= */
  const state = {
    effect: "comets",
    burstOverlay: null, // { startT, color }
    theme: "cyberpunk",
    appearance: "dark",
    notch: false,
    activePopover: null,

    stepsRange: "Week",
    waterMl: 1200,
    waterGoalMl: 2000,
    waterHistory: [],
    waterTab: "log",

    buildStatus: "passing", // "passing" | "running"

    focusSeconds: 18 * 60 + 42,
    focusRunning: true,
    focusModeLabel: "Focus",

    vpnOn: true,
    vpnChanges: [
      { label: "Off -> On", time: "09:14" },
      { label: "On -> Off", time: "08:52" },
      { label: "Off -> On", time: "Yesterday" }
    ],
    vpnDaySegments: [
      { on: true, pct: 34 },
      { on: false, pct: 10 },
      { on: true, pct: 28 },
      { on: false, pct: 6 },
      { on: true, pct: 22 }
    ],

    cpuCurrent: 34,
    cpuSeries: [24, 28, 31, 29, 36, 44, 38, 32, 27, 30, 35, 34],

    // Manual virtual clock override for frame-exact recording
    manualTimeSec: null
  };

  const STEPS_DATA = {
    Day: {
      goal: 1200,
      max: 1650,
      subtitle: "Today by hour",
      best: "1,520 / hr",
      prev: "+18%",
      streak: "6 days",
      bars: [
        { label: "8a", val: 640 },
        { label: "10a", val: 1280 },
        { label: "12p", val: 1520 },
        { label: "2p", val: 980 },
        { label: "4p", val: 1410 },
        { label: "6p", val: 1360 },
        { label: "8p", val: 1230 }
      ]
    },
    Week: {
      goal: 8000,
      max: 12200,
      subtitle: "This Week",
      best: "11,240",
      prev: "+14%",
      streak: "6 days",
      bars: [
        { label: "Mon", val: 9820 },
        { label: "Tue", val: 8190 },
        { label: "Wed", val: 9140 },
        { label: "Thu", val: 8850 },
        { label: "Fri", val: 11240 },
        { label: "Sat", val: 7420 },
        { label: "Sun", val: 8420 }
      ]
    },
    Month: {
      goal: 8000,
      max: 12000,
      subtitle: "Last 4 Weeks",
      best: "10,640",
      prev: "+9%",
      streak: "12 days",
      bars: [
        { label: "W1", val: 8420 },
        { label: "W2", val: 7680 },
        { label: "W3", val: 9540 },
        { label: "W4", val: 10640 }
      ]
    },
    Year: {
      goal: 8000,
      max: 11800,
      subtitle: "Monthly Average",
      best: "10,410",
      prev: "+11%",
      streak: "19 days",
      bars: [
        { label: "Jan", val: 7100 },
        { label: "Mar", val: 8400 },
        { label: "May", val: 9600 },
        { label: "Jul", val: 10410 },
        { label: "Sep", val: 8920 },
        { label: "Nov", val: 9180 }
      ]
    },
    All: {
      goal: 8000,
      max: 11200,
      subtitle: "All Time Avg",
      best: "9,860",
      prev: "+16%",
      streak: "24 days",
      bars: [
        { label: "2023", val: 7450 },
        { label: "2024", val: 8620 },
        { label: "2025", val: 9410 },
        { label: "2026", val: 9860 }
      ]
    }
  };

  const WATER_WEEK = [
    { label: "Mon", val: 2100 },
    { label: "Tue", val: 1850 },
    { label: "Wed", val: 2250 },
    { label: "Thu", val: 2000 },
    { label: "Fri", val: 2400 },
    { label: "Sat", val: 1750 },
    { label: "Today", val: 1200 }
  ];

  const VPN_WEEK_BANDS = [
    { day: "Mon", segs: [[true, 62], [false, 12], [true, 26]] },
    { day: "Tue", segs: [[true, 45], [false, 8], [true, 47]] },
    { day: "Wed", segs: [[false, 15], [true, 85]] },
    { day: "Thu", segs: [[true, 76], [false, 10], [true, 14]] },
    { day: "Fri", segs: [[true, 38], [false, 18], [true, 44]] },
    { day: "Sat", segs: [[false, 35], [true, 65]] },
    { day: "Sun", segs: [[true, 84], [false, 16]] }
  ];

  /* =========================================================
     DOM REFERENCES
     ========================================================= */
  const desktopEl = document.getElementById("mac-desktop");
  const stripCanvas = document.getElementById("sim-strip-canvas");
  const popoverEl = document.getElementById("mac-popover");
  const popoverBody = document.getElementById("mac-popover-body");
  const popoverCaret = document.getElementById("mac-popover-caret");
  const promptEl = document.getElementById("desktop-prompt");
  const toastEl = document.getElementById("sim-toast");
  const clockEl = document.getElementById("sim-clock");
  const notchToggleBtn = document.getElementById("notch-toggle");
  const cursorEl = document.getElementById("sim-cursor");
  const cursorRingEl = document.getElementById("sim-cursor-ring");

  const pillEls = {
    steps: document.getElementById("pill-steps"),
    water: document.getElementById("pill-water"),
    build: document.getElementById("pill-build"),
    focus: document.getElementById("pill-focus"),
    vpn: document.getElementById("pill-vpn"),
    cpu: document.getElementById("pill-cpu")
  };

  let toastTimer = null;
  function showToast(msg) {
    if (!toastEl || isRecordMode) return;
    toastEl.textContent = msg;
    toastEl.classList.add("show");
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => toastEl.classList.remove("show"), 2600);
  }

  /* =========================================================
     CLOCK & LIVE METRIC TIMERS
     ========================================================= */
  function updateClock() {
    if (!clockEl) return;
    if (isRecordMode) {
      clockEl.textContent = "Tue 9:41 AM";
      return;
    }
    const now = new Date();
    const days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
    let h = now.getHours();
    const m = String(now.getMinutes()).padStart(2, "0");
    const ampm = h >= 12 ? "PM" : "AM";
    h = h % 12 || 12;
    clockEl.textContent = `${days[now.getDay()]} ${h}:${m} ${ampm}`;
  }
  updateClock();
  setInterval(updateClock, 15000);

  function formatMmSs(sec) {
    const s = Math.max(0, Math.floor(sec));
    const mm = String(Math.floor(s / 60)).padStart(2, "0");
    const ss = String(s % 60).padStart(2, "0");
    return `${mm}:${ss}`;
  }

  function updateFocusPill() {
    const textEl = document.getElementById("pill-focus-text");
    if (textEl) {
      textEl.textContent = `${formatMmSs(state.focusSeconds)} ${state.focusModeLabel.toUpperCase()}`;
    }
    const bigClock = document.getElementById("pop-focus-clock");
    if (bigClock) {
      bigClock.textContent = formatMmSs(state.focusSeconds);
    }
  }

  function updateWaterPill(animate) {
    const liters = (state.waterMl / 1000).toFixed(state.waterMl % 100 === 0 ? 1 : 2);
    const pct = Math.min(100, Math.round((state.waterMl / state.waterGoalMl) * 100));
    const textEl = document.getElementById("pill-water-text");
    const pill = pillEls.water;
    if (textEl) textEl.textContent = `${liters} L WATER`;
    if (pill) {
      pill.style.setProperty("--pill-progress", `${pct}%`);
      if (state.waterMl >= state.waterGoalMl) {
        pill.classList.remove("kind-cyan");
        pill.classList.add("kind-emerald");
      } else {
        pill.classList.remove("kind-emerald");
        pill.classList.add("kind-cyan");
      }
      if (animate) {
        pill.classList.remove("celebrate");
        void pill.offsetWidth;
        pill.classList.add("celebrate");
      }
    }
    WATER_WEEK[WATER_WEEK.length - 1].val = state.waterMl;
  }

  function updateVpnPill() {
    const textEl = document.getElementById("pill-vpn-text");
    const pill = pillEls.vpn;
    if (textEl) textEl.textContent = state.vpnOn ? "VPN ON" : "VPN OFF";
    if (pill) {
      pill.classList.toggle("kind-cyan", state.vpnOn);
      pill.classList.toggle("kind-muted", !state.vpnOn);
    }
  }

  function updateBuildPill() {
    const textEl = document.getElementById("pill-build-text");
    const pill = pillEls.build;
    const st = state.buildStatus;
    const passing = st === "passing";
    const agentNeeds = st === "agent-needs";
    const agentWorking = st === "agent-working";
    if (textEl) {
      textEl.textContent = agentNeeds
        ? "CLAUDE · NEEDS YOU"
        : agentWorking
        ? "CLAUDE · WORKING"
        : passing
        ? "BUILD PASSING"
        : "BUILD RUNNING";
    }
    if (pill) {
      pill.classList.toggle("kind-emerald", passing);
      pill.classList.toggle("kind-amber", agentNeeds);
      pill.classList.toggle("kind-cyan", !passing && !agentNeeds);
    }
  }

  function updateCpuPill() {
    const textEl = document.getElementById("pill-cpu-text");
    if (textEl) textEl.textContent = `${state.cpuCurrent}% CPU`;
  }

  if (!isRecordMode) {
    setInterval(() => {
      if (state.focusRunning && state.focusSeconds > 0) {
        state.focusSeconds -= 1;
        updateFocusPill();
      }
    }, 1000);

    setInterval(() => {
      const delta = Math.round((Math.random() - 0.48) * 5);
      state.cpuCurrent = Math.max(18, Math.min(62, state.cpuCurrent + delta));
      state.cpuSeries.push(state.cpuCurrent);
      if (state.cpuSeries.length > 12) state.cpuSeries.shift();
      updateCpuPill();
      if (state.activePopover === "cpu") {
        renderPopover("cpu");
      }
    }, 2600);
  }

  /* =========================================================
     60FPS STRIP ANIMATION ENGINE (MAIN + MINI GALLERY)
     ========================================================= */
  function drawStripEffect(ctx, width, height, effect, tSec, opts) {
    const dpr = opts && opts.dpr ? opts.dpr : 1;
    const isLight = opts && opts.isLight;
    const lineH = (opts && opts.lineH ? opts.lineH : 2.5) * dpr;
    const glowH = (opts && opts.glowH ? opts.glowH : 26) * dpr;

    ctx.clearRect(0, 0, width, height);
    ctx.save();

    const drawGlowLine = (grad, alpha) => {
      // Soft downward bloom over menu bar
      ctx.save();
      ctx.globalAlpha = (isLight ? 0.52 : 0.85) * alpha;
      ctx.fillStyle = grad;
      ctx.filter = `blur(${Math.round(8 * dpr)}px)`;
      ctx.fillRect(0, 0, width, lineH * 3.2);
      ctx.restore();

      // Secondary atmospheric wash
      ctx.save();
      const washMask = ctx.createLinearGradient(0, 0, 0, glowH);
      washMask.addColorStop(0, `rgba(255,255,255,${(isLight ? 0.22 : 0.34) * alpha})`);
      washMask.addColorStop(1, "rgba(255,255,255,0)");
      ctx.globalAlpha = (isLight ? 0.34 : 0.54) * alpha;
      ctx.fillStyle = grad;
      ctx.fillRect(0, 0, width, glowH * 0.55);
      ctx.globalCompositeOperation = "destination-in";
      ctx.fillStyle = washMask;
      ctx.fillRect(0, 0, width, glowH);
      ctx.restore();

      // Crisp 2px-3px core top-edge light strip
      ctx.save();
      ctx.globalAlpha = alpha;
      ctx.fillStyle = grad;
      ctx.fillRect(0, 0, width, lineH);
      ctx.restore();
    };

    if (effect === "comets") {
      // Base subtle ambient rail
      const baseGrad = ctx.createLinearGradient(0, 0, width, 0);
      baseGrad.addColorStop(0, "rgba(0, 229, 255, 0.22)");
      baseGrad.addColorStop(0.5, "rgba(168, 85, 247, 0.25)");
      baseGrad.addColorStop(1, "rgba(34, 229, 139, 0.22)");
      ctx.fillStyle = baseGrad;
      ctx.fillRect(0, 0, width, lineH);

      // Comet 1 (left -> right, cyan)
      const p1 = (tSec * 0.38) % 1.3 - 0.15;
      const x1 = p1 * width;
      const len1 = width * 0.26;
      const g1 = ctx.createLinearGradient(x1 - len1, 0, x1 + 14 * dpr, 0);
      g1.addColorStop(0, "rgba(0, 229, 255, 0)");
      g1.addColorStop(0.65, "rgba(0, 229, 255, 0.85)");
      g1.addColorStop(0.95, "#ffffff");
      g1.addColorStop(1, "rgba(0, 229, 255, 0)");
      drawGlowLine(g1, 1);

      // Comet 2 (right -> left, magenta/violet)
      const p2 = 1.15 - ((tSec * 0.31 + 0.45) % 1.3);
      const x2 = p2 * width;
      const len2 = width * 0.24;
      const g2 = ctx.createLinearGradient(x2 + len2, 0, x2 - 14 * dpr, 0);
      g2.addColorStop(0, "rgba(255, 43, 194, 0)");
      g2.addColorStop(0.65, "rgba(255, 43, 194, 0.85)");
      g2.addColorStop(0.95, "#ffe4fa");
      g2.addColorStop(1, "rgba(168, 85, 247, 0)");
      drawGlowLine(g2, 0.95);
    } else if (effect === "aurora") {
      const shift = Math.sin(tSec * 0.7) * 0.18;
      const shift2 = Math.cos(tSec * 0.55) * 0.16;
      const grad = ctx.createLinearGradient(0, 0, width, 0);
      grad.addColorStop(0, "#00e5ff");
      grad.addColorStop(Math.max(0.12, Math.min(0.42, 0.28 + shift)), "#22e58b");
      grad.addColorStop(Math.max(0.44, Math.min(0.76, 0.56 + shift2)), "#a855f7");
      grad.addColorStop(0.82, "#ff2bc2");
      grad.addColorStop(1, "#00e5ff");
      drawGlowLine(grad, 0.92 + 0.08 * Math.sin(tSec * 1.4));
    } else if (effect === "rainbow") {
      const grad = ctx.createLinearGradient(0, 0, width, 0);
      const stops = 7;
      for (let i = 0; i <= stops; i++) {
        const hue = ((i / stops) * 360 - tSec * 95) % 360;
        const h = hue < 0 ? hue + 360 : hue;
        grad.addColorStop(i / stops, `hsl(${h}, 95%, 60%)`);
      }
      drawGlowLine(grad, 0.96);
    } else if (effect === "chase") {
      const segs = 18;
      const segW = width / segs;
      const offset = (tSec * 2.8) % 2;
      for (let i = -2; i < segs + 2; i++) {
        const x = (i + offset) * segW;
        const even = Math.abs(i) % 2 === 0;
        const color = even ? "#fbbf24" : "#ff5a36";
        ctx.fillStyle = color;
        ctx.globalAlpha = 0.95;
        ctx.fillRect(x, 0, segW * 0.56, lineH);
        ctx.globalAlpha = 0.24;
        ctx.fillRect(x, lineH, segW * 0.56, lineH * 2.8);
      }
    } else if (effect === "breath") {
      const wave = 0.35 + 0.65 * (0.5 + 0.5 * Math.sin(tSec * 1.8));
      const grad = ctx.createLinearGradient(0, 0, width, 0);
      grad.addColorStop(0, "#ff4d6d");
      grad.addColorStop(0.5, "#ff7b54");
      grad.addColorStop(1, "#ff4d6d");
      drawGlowLine(grad, wave);
    } else if (effect === "heartbeat") {
      const base = ctx.createLinearGradient(0, 0, width, 0);
      base.addColorStop(0, "rgba(255, 77, 109, 0.18)");
      base.addColorStop(0.5, "rgba(255, 43, 194, 0.28)");
      base.addColorStop(1, "rgba(255, 77, 109, 0.18)");
      ctx.fillStyle = base;
      ctx.fillRect(0, 0, width, lineH);

      const cycle = tSec % 1.4;
      const blips = [
        { pos: (cycle / 1.4) * width, amp: 1 },
        { pos: (((cycle - 0.16 + 1.4) % 1.4) / 1.4) * width, amp: 0.7 }
      ];
      blips.forEach((b) => {
        const r = width * 0.08;
        const g = ctx.createLinearGradient(b.pos - r, 0, b.pos + r, 0);
        g.addColorStop(0, "rgba(255, 43, 194, 0)");
        g.addColorStop(0.5, `rgba(255, 92, 160, ${b.amp})`);
        g.addColorStop(1, "rgba(255, 43, 194, 0)");
        drawGlowLine(g, b.amp);
      });
    } else if (effect === "burst") {
      const localT = (tSec % 2.1) / 2.1;
      const ease = 1 - Math.pow(1 - localT, 3);
      const half = ease * width * 0.58;
      const alpha = Math.max(0, 1 - localT * 0.92);
      const cx = width * 0.5;
      const g = ctx.createLinearGradient(cx - half, 0, cx + half, 0);
      g.addColorStop(0, "rgba(34, 229, 139, 0)");
      g.addColorStop(0.18, "rgba(34, 229, 139, 0.95)");
      g.addColorStop(0.5, "#d6ffec");
      g.addColorStop(0.82, "rgba(0, 229, 255, 0.95)");
      g.addColorStop(1, "rgba(0, 229, 255, 0)");
      drawGlowLine(g, alpha);
    } else if (effect === "segments") {
      const segColors = ["#22e58b", "#26d9ff", "#22e58b", "#b373ff", "#26d9ff", "#7fa4ff"];
      const pad = width * 0.04;
      const usable = width - pad * 2;
      const gap = 8 * dpr;
      const segW = (usable - gap * (segColors.length - 1)) / segColors.length;
      segColors.forEach((col, i) => {
        const x = pad + i * (segW + gap);
        const pulse = 0.82 + 0.18 * Math.sin(tSec * 2.2 + i * 0.9);
        ctx.fillStyle = col;
        ctx.globalAlpha = pulse;
        ctx.fillRect(x, 0, segW, lineH);
        ctx.globalAlpha = pulse * 0.25;
        ctx.fillRect(x, lineH, segW, lineH * 3);
      });
    } else if (effect === "meteors") {
      const base = ctx.createLinearGradient(0, 0, width, 0);
      base.addColorStop(0, "rgba(0, 229, 255, 0.14)");
      base.addColorStop(1, "rgba(168, 85, 247, 0.14)");
      ctx.fillStyle = base;
      ctx.fillRect(0, 0, width, lineH);

      const specs = [
        { speed: 0.55, offset: 0.0, len: 0.11, color: "#00e5ff" },
        { speed: 0.72, offset: 0.31, len: 0.08, color: "#22e58b" },
        { speed: 0.46, offset: 0.62, len: 0.14, color: "#c084fc" },
        { speed: 0.85, offset: 0.82, len: 0.07, color: "#ffffff" },
        { speed: 0.61, offset: 0.15, len: 0.10, color: "#ff2bc2" }
      ];
      specs.forEach((m) => {
        const p = ((tSec * m.speed + m.offset) % 1.25) - 0.12;
        const head = p * width;
        const tail = head - m.len * width;
        const g = ctx.createLinearGradient(tail, 0, head, 0);
        g.addColorStop(0, "rgba(255,255,255,0)");
        g.addColorStop(0.75, m.color);
        g.addColorStop(1, "#ffffff");
        drawGlowLine(g, 0.92);
      });
    }

    // One-shot Emerald Goal Burst overlay (e.g., when hitting 2.0 L water goal!)
    if (opts && opts.burstOverlay) {
      const elapsed = tSec - opts.burstOverlay.startT;
      const dur = 1.6;
      if (elapsed >= 0 && elapsed < dur) {
        const p = elapsed / dur;
        const ease = 1 - Math.pow(1 - p, 3);
        const half = ease * width * 0.65;
        const alpha = Math.max(0, 1 - p * 0.95);
        const cx = width * 0.5;
        const g = ctx.createLinearGradient(cx - half, 0, cx + half, 0);
        g.addColorStop(0, "rgba(34, 229, 139, 0)");
        g.addColorStop(0.2, "rgba(34, 229, 139, 1)");
        g.addColorStop(0.5, "#e6fff4");
        g.addColorStop(0.8, "rgba(34, 229, 139, 1)");
        g.addColorStop(1, "rgba(34, 229, 139, 0)");
        drawGlowLine(g, alpha);
      } else if (elapsed >= dur) {
        state.burstOverlay = null;
      }
    }

    ctx.restore();
  }

  function resizeCanvas(canvas) {
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const rect = canvas.getBoundingClientRect();
    const w = Math.max(1, Math.round(rect.width * dpr));
    const h = Math.max(1, Math.round(rect.height * dpr));
    if (canvas.width !== w || canvas.height !== h) {
      canvas.width = w;
      canvas.height = h;
    }
    return dpr;
  }

  const miniCanvases = Array.from(document.querySelectorAll("canvas[data-mini-effect]"));

  function renderAllStrips(tSec) {
    if (stripCanvas) {
      const dpr = resizeCanvas(stripCanvas);
      const ctx = stripCanvas.getContext("2d");
      drawStripEffect(ctx, stripCanvas.width, stripCanvas.height, state.effect, tSec, {
        dpr,
        isLight: state.appearance === "light",
        lineH: 3.2,
        glowH: 34,
        burstOverlay: state.burstOverlay
      });
    }

    if (!isRecordMode) {
      miniCanvases.forEach((c) => {
        const dpr = resizeCanvas(c);
        const ctx = c.getContext("2d");
        drawStripEffect(ctx, c.width, c.height, c.dataset.miniEffect, tSec, {
          dpr,
          isLight: false,
          lineH: 2.5,
          glowH: 18
        });
      });
    }
  }

  const startMs = performance.now();
  function animLoop(nowMs) {
    const tSec = state.manualTimeSec !== null ? state.manualTimeSec : (nowMs - startMs) / 1000;
    renderAllStrips(tSec);
    requestAnimationFrame(animLoop);
  }
  requestAnimationFrame(animLoop);

  function triggerEmeraldBurst() {
    const tSec = state.manualTimeSec !== null ? state.manualTimeSec : (performance.now() - startMs) / 1000;
    state.burstOverlay = { startT: tSec };
  }

  /* =========================================================
     NATIVE MACOS POPOVERS
     ========================================================= */
  function positionPopoverToPill(pillKey) {
    const pill = pillEls[pillKey];
    if (!pill || !popoverEl || !desktopEl) return;
    const deskRect = desktopEl.getBoundingClientRect();
    const pillRect = pill.getBoundingClientRect();
    const popWidth = Math.min(344, deskRect.width - 28);
    const pillCenterX = pillRect.left - deskRect.left + pillRect.width / 2;
    const left = Math.max(14, Math.min(deskRect.width - popWidth - 14, pillCenterX - popWidth / 2));
    popoverEl.style.left = `${left}px`;
    const caretX = Math.max(22, Math.min(popWidth - 22, pillCenterX - left));
    popoverCaret.style.left = `${caretX}px`;
  }

  function openPopover(pillKey) {
    if (state.activePopover === pillKey) {
      closePopover();
      return;
    }
    const wasClosed = !state.activePopover;
    state.activePopover = pillKey;
    Object.keys(pillEls).forEach((k) => {
      if (pillEls[k]) pillEls[k].classList.toggle("is-active", k === pillKey);
    });
    renderPopover(pillKey);
    if (wasClosed) {
      popoverEl.style.transition = "none";
      positionPopoverToPill(pillKey);
      void popoverEl.offsetWidth;
      popoverEl.style.transition = "";
    } else {
      positionPopoverToPill(pillKey);
    }
    popoverEl.classList.add("is-open");
    if (promptEl) promptEl.classList.add("is-hidden");
  }

  function closePopover() {
    state.activePopover = null;
    Object.keys(pillEls).forEach((k) => {
      if (pillEls[k]) pillEls[k].classList.remove("is-active");
    });
    popoverEl.classList.remove("is-open");
    if (promptEl) promptEl.classList.remove("is-hidden");
  }

  function renderPopover(pillKey) {
    if (pillKey === "steps") {
      renderStepsPopover();
    } else if (pillKey === "water") {
      renderWaterPopover();
    } else if (pillKey === "vpn") {
      renderVpnPopover();
    } else if (pillKey === "cpu") {
      renderCpuPopover();
    } else if (pillKey === "focus") {
      renderFocusPopover();
    } else if (pillKey === "build") {
      renderBuildPopover();
    }
  }

  /* 1. STEPS POPOVER */
  function renderStepsPopover() {
    const range = state.stepsRange;
    const d = STEPS_DATA[range];
    const goalBottomPct = Math.round((d.goal / d.max) * 100);
    const ranges = ["Day", "Week", "Month", "Year", "All"];

    popoverBody.innerHTML = `
      <div class="pop-header">
        <div class="pop-title-group">
          <span class="pop-title">Steps</span>
          <span class="pop-subtitle">&middot; ${d.subtitle}</span>
        </div>
        <span class="pop-badge">Goal Met</span>
      </div>
      <div class="mac-segmented" role="tablist">
        ${ranges.map((r) => `<button type="button" class="mac-seg-btn ${r === range ? "is-active" : ""}" data-steps-range="${r}">${r}</button>`).join("")}
      </div>
      <div class="chart-box">
        <div class="chart-goal-line" style="bottom: calc(24px + ${goalBottomPct * 0.72}%);">
          <span class="chart-goal-label">Goal ${d.goal.toLocaleString()}</span>
        </div>
        ${d.bars.map((b) => {
          const hPct = Math.max(8, Math.round((b.val / d.max) * 100));
          const hit = b.val >= d.goal;
          return `
            <div class="chart-col">
              <span class="chart-tooltip">${b.label}: ${b.val.toLocaleString()}</span>
              <div class="chart-bar-track">
                <div class="chart-bar-fill ${hit ? "hit-goal" : ""}" style="height:${hPct}%"></div>
              </div>
              <span class="chart-bar-label">${b.label}</span>
            </div>`;
        }).join("")}
      </div>
      <div class="pop-tiles">
        <div class="pop-tile">
          <div class="pop-tile-label">Best day</div>
          <div class="pop-tile-val">${d.best}</div>
        </div>
        <div class="pop-tile">
          <div class="pop-tile-label">Previous</div>
          <div class="pop-tile-val positive">${d.prev}</div>
        </div>
        <div class="pop-tile">
          <div class="pop-tile-label">Goal streak</div>
          <div class="pop-tile-val">${d.streak}</div>
        </div>
      </div>
    `;

    popoverBody.querySelectorAll("[data-steps-range]").forEach((btn) => {
      btn.addEventListener("click", (e) => {
        e.stopPropagation();
        state.stepsRange = btn.dataset.stepsRange;
        renderStepsPopover();
      });
    });
  }

  /* 2. WATER QUICK-LOG POPOVER */
  function logWater(ml) {
    const prevMl = state.waterMl;
    state.waterHistory.push(ml);
    state.waterMl += ml;
    updateWaterPill(true);

    if (prevMl < state.waterGoalMl && state.waterMl >= state.waterGoalMl) {
      triggerEmeraldBurst();
      showToast("Hydration goal reached (2.0 L)! Emerald Burst fired.");
    } else {
      showToast(`Logged +${ml >= 1000 ? (ml / 1000) + " L" : ml + " ml"} water`);
    }

    if (state.activePopover === "water") {
      renderWaterPopover();
    }
  }

  function undoWater() {
    if (!state.waterHistory.length) return;
    const last = state.waterHistory.pop();
    state.waterMl = Math.max(0, state.waterMl - last);
    updateWaterPill(false);
    renderWaterPopover();
  }

  function renderWaterPopover() {
    const liters = (state.waterMl / 1000).toFixed(2);
    const goalLiters = (state.waterGoalMl / 1000).toFixed(1);
    const pct = Math.min(100, Math.round((state.waterMl / state.waterGoalMl) * 100));
    const goalHit = state.waterMl >= state.waterGoalMl;

    if (state.waterTab === "history") {
      const maxVal = Math.max(2600, state.waterMl + 200);
      const goalBottomPct = Math.round((state.waterGoalMl / maxVal) * 100);
      popoverBody.innerHTML = `
        <div class="pop-header">
          <div class="pop-title-group">
            <span class="pop-title">Water</span>
            <span class="pop-subtitle">&middot; Last 7 Days</span>
          </div>
          <button type="button" class="pop-action-btn accent" id="water-tab-log">Quick Log</button>
        </div>
        <div class="chart-box">
          <div class="chart-goal-line" style="bottom: calc(24px + ${goalBottomPct * 0.72}%);">
            <span class="chart-goal-label">Goal ${goalLiters} L</span>
          </div>
          ${WATER_WEEK.map((b) => {
            const hPct = Math.max(8, Math.round((b.val / maxVal) * 100));
            const hit = b.val >= state.waterGoalMl;
            return `
              <div class="chart-col">
                <span class="chart-tooltip">${b.label}: ${(b.val / 1000).toFixed(2)} L</span>
                <div class="chart-bar-track">
                  <div class="chart-bar-fill ${hit ? "hit-goal" : "is-water"}" style="height:${hPct}%"></div>
                </div>
                <span class="chart-bar-label">${b.label}</span>
              </div>`;
          }).join("")}
        </div>
        <div class="pop-tiles two-col">
          <div class="pop-tile">
            <div class="pop-tile-label">Today</div>
            <div class="pop-tile-val ${goalHit ? "positive" : ""}">${liters} L</div>
          </div>
          <div class="pop-tile">
            <div class="pop-tile-label">Daily goal</div>
            <div class="pop-tile-val">${goalLiters} L (${pct}%)</div>
          </div>
        </div>
      `;
      document.getElementById("water-tab-log").addEventListener("click", (e) => {
        e.stopPropagation();
        state.waterTab = "log";
        renderWaterPopover();
      });
      return;
    }

    const presets = [
      { name: "Sip", amount: "100 ml", ml: 100 },
      { name: "Cup", amount: "250 ml", ml: 250 },
      { name: "Glass", amount: "350 ml", ml: 350 },
      { name: "0.5 L Bottle", amount: "500 ml", ml: 500 },
      { name: "1 L Bottle", amount: "1,000 ml", ml: 1000 },
      { name: "1.5 L Bottle", amount: "1,500 ml", ml: 1500 }
    ];

    popoverBody.innerHTML = `
      <div class="pop-header">
        <div class="pop-title-group">
          <span class="pop-title">Water</span>
          <span class="pop-subtitle">&middot; Quick Log</span>
        </div>
        <span class="pop-badge ${goalHit ? "" : "cyan"}">${goalHit ? "Goal Reached" : pct + "% of goal"}</span>
      </div>
      <div class="water-progress-wrap">
        <div class="water-progress-meta">
          <span>${liters} L logged</span>
          <span>Goal ${goalLiters} L</span>
        </div>
        <div class="water-progress-track">
          <div class="water-progress-fill" style="width:${pct}%"></div>
        </div>
      </div>
      <div class="water-presets-grid">
        ${presets.map((p) => `
          <button type="button" class="water-btn" data-water-ml="${p.ml}">
            <span class="water-btn-name">${p.name}</span>
            <span class="water-btn-amount">+${p.amount}</span>
          </button>
        `).join("")}
      </div>
      <div class="pop-footer-row">
        <button type="button" class="pop-action-btn" id="water-undo-btn" ${state.waterHistory.length ? "" : "disabled"}>Undo</button>
        <button type="button" class="pop-action-btn accent" id="water-tab-hist">History Chart</button>
      </div>
    `;

    popoverBody.querySelectorAll("[data-water-ml]").forEach((btn) => {
      btn.addEventListener("click", (e) => {
        e.stopPropagation();
        logWater(Number(btn.dataset.waterMl));
      });
    });

    document.getElementById("water-undo-btn").addEventListener("click", (e) => {
      e.stopPropagation();
      undoWater();
    });

    document.getElementById("water-tab-hist").addEventListener("click", (e) => {
      e.stopPropagation();
      state.waterTab = "history";
      renderWaterPopover();
    });
  }

  /* 3. VPN STATE TIMELINE POPOVER */
  function toggleVpn() {
    const prev = state.vpnOn;
    state.vpnOn = !state.vpnOn;
    const transition = prev ? "On -> Off" : "Off -> On";
    state.vpnChanges.unshift({ label: transition, time: "Just now" });
    if (state.vpnChanges.length > 4) state.vpnChanges.pop();
    const lastSeg = state.vpnDaySegments[state.vpnDaySegments.length - 1];
    if (lastSeg.pct > 8) {
      lastSeg.pct -= 8;
      state.vpnDaySegments.push({ on: state.vpnOn, pct: 8 });
    } else {
      lastSeg.on = state.vpnOn;
    }
    updateVpnPill();
    showToast(`VPN switched ${state.vpnOn ? "On" : "Off"}`);
    if (state.activePopover === "vpn") {
      renderVpnPopover();
    }
  }

  function renderVpnPopover() {
    const onShare = state.vpnDaySegments.reduce((acc, s) => acc + (s.on ? s.pct : 0), 0);
    const heatLevels = [0.85, 0.72, 0.9, 0.65, 0.88, 0.42, 0.95, 0.8, 0.76, 0.92, 0.54, 0.86, 0.9, 0.7, 0.62, 0.88, 0.94, 0.81, 0.68, 0.9, 0.75, 0.84, 0.92, 0.6, 0.88, 0.95];

    popoverBody.innerHTML = `
      <div class="pop-header">
        <div class="pop-title-group">
          <span class="pop-title">VPN</span>
          <span class="pop-subtitle">&middot; State Timeline</span>
        </div>
        <span class="pop-badge ${state.vpnOn ? "cyan" : "muted"}">${state.vpnOn ? "Connected" : "Off"}</span>
      </div>

      <div class="timeline-label">
        <span>Last 24 hours</span>
        <span>${onShare}% On</span>
      </div>
      <div class="state-band">
        ${state.vpnDaySegments.map((s) => `<div class="${s.on ? "state-seg-on" : "state-seg-off"}" style="width:${s.pct}%"></div>`).join("")}
      </div>
      <div class="timeline-ticks">
        <span>00:00</span><span>06:00</span><span>12:00</span><span>18:00</span><span>Now</span>
      </div>

      <div class="timeline-label"><span>Last 7 days</span></div>
      <div class="week-bands">
        ${VPN_WEEK_BANDS.map((row) => `
          <div class="week-band-row">
            <span class="week-day-tag">${row.day}</span>
            <div class="week-mini-band">
              ${row.segs.map(([on, w]) => `<div class="${on ? "state-seg-on" : "state-seg-off"}" style="width:${w}%"></div>`).join("")}
            </div>
          </div>
        `).join("")}
      </div>

      <div class="timeline-label"><span>Year heat strip</span><span>26 wks</span></div>
      <div class="year-heat-strip">
        ${heatLevels.map((lv) => `<span class="heat-cell" style="background:rgba(38,217,255,${lv.toFixed(2)})"></span>`).join("")}
      </div>

      <div class="pop-tiles two-col" style="margin-top:8px;">
        <div class="pop-tile">
          <div class="pop-tile-label">On share</div>
          <div class="pop-tile-val">${onShare}%</div>
        </div>
        <div class="pop-tile">
          <div class="pop-tile-label">Changes (24h)</div>
          <div class="pop-tile-val">${state.vpnChanges.length + 1}</div>
        </div>
      </div>

      <div class="changes-list">
        ${state.vpnChanges.slice(0, 2).map((c) => `
          <div class="change-row">
            <span>${c.label}</span>
            <span style="opacity:0.62">${c.time}</span>
          </div>
        `).join("")}
      </div>

      <div class="pop-footer-row">
        <span style="font-size:11px;opacity:0.6">Simulate tunnel event</span>
        <button type="button" class="pop-action-btn accent" id="vpn-toggle-btn">Switch VPN ${state.vpnOn ? "Off" : "On"}</button>
      </div>
    `;

    document.getElementById("vpn-toggle-btn").addEventListener("click", (e) => {
      e.stopPropagation();
      toggleVpn();
    });
  }

  /* 4. CPU GAUGE POPOVER */
  function renderCpuPopover() {
    const vals = state.cpuSeries;
    const minV = Math.min(12, ...vals);
    const maxV = Math.max(78, ...vals);
    const avgV = Math.round(vals.reduce((a, b) => a + b, 0) / vals.length);

    const w = 308;
    const h = 104;
    const pts = vals.map((v, i) => {
      const x = (i / (vals.length - 1)) * w;
      const y = h - 10 - (v / 100) * (h - 20);
      return [x, y];
    });
    const linePath = pts.map((p, i) => `${i === 0 ? "M" : "L"}${p[0].toFixed(1)},${p[1].toFixed(1)}`).join(" ");
    const areaPath = `${linePath} L${w},${h} L0,${h} Z`;
    const bandUpper = pts.map((p, i) => `${i === 0 ? "M" : "L"}${p[0].toFixed(1)},${Math.max(6, p[1] - 14).toFixed(1)}`).join(" ");
    const bandLower = pts.slice().reverse().map((p) => `L${p[0].toFixed(1)},${Math.min(h - 4, p[1] + 12).toFixed(1)}`).join(" ");

    popoverBody.innerHTML = `
      <div class="pop-header">
        <div class="pop-title-group">
          <span class="pop-title">CPU Usage</span>
          <span class="pop-subtitle">&middot; Gauge (1m samples)</span>
        </div>
        <span class="pop-badge cyan">${state.cpuCurrent}%</span>
      </div>
      <svg class="cpu-chart-svg" viewBox="0 0 ${w} ${h}" preserveAspectRatio="none">
        <defs>
          <linearGradient id="cpuArea" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stop-color="#5ba4ff" stop-opacity="0.34"/>
            <stop offset="100%" stop-color="#5ba4ff" stop-opacity="0.02"/>
          </linearGradient>
        </defs>
        <line x1="0" y1="${h * 0.25}" x2="${w}" y2="${h * 0.25}" stroke="rgba(255,255,255,0.08)" stroke-dasharray="3 4"/>
        <line x1="0" y1="${h * 0.5}" x2="${w}" y2="${h * 0.5}" stroke="rgba(255,255,255,0.08)" stroke-dasharray="3 4"/>
        <line x1="0" y1="${h * 0.75}" x2="${w}" y2="${h * 0.75}" stroke="rgba(255,255,255,0.08)" stroke-dasharray="3 4"/>
        <path d="${bandUpper} ${bandLower} Z" fill="rgba(143, 180, 232, 0.14)"/>
        <path d="${areaPath}" fill="url(#cpuArea)"/>
        <path d="${linePath}" fill="none" stroke="#6db0ff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>
        <circle cx="${pts[pts.length - 1][0]}" cy="${pts[pts.length - 1][1]}" r="4" fill="#26d9ff"/>
      </svg>
      <div class="pop-tiles" style="grid-template-columns:repeat(4,1fr);">
        <div class="pop-tile">
          <div class="pop-tile-label">Current</div>
          <div class="pop-tile-val">${state.cpuCurrent}%</div>
        </div>
        <div class="pop-tile">
          <div class="pop-tile-label">Min</div>
          <div class="pop-tile-val">${minV}%</div>
        </div>
        <div class="pop-tile">
          <div class="pop-tile-label">Avg</div>
          <div class="pop-tile-val">${avgV}%</div>
        </div>
        <div class="pop-tile">
          <div class="pop-tile-label">Max</div>
          <div class="pop-tile-val">${maxV}%</div>
        </div>
      </div>
    `;
  }

  /* 5. FOCUS TIMER POPOVER */
  function renderFocusPopover() {
    popoverBody.innerHTML = `
      <div class="pop-header">
        <div class="pop-title-group">
          <span class="pop-title">Focus Timer</span>
          <span class="pop-subtitle">&middot; ${state.focusModeLabel}</span>
        </div>
        <span class="pop-badge ${state.focusRunning ? "" : "muted"}">${state.focusRunning ? "Running" : "Paused"}</span>
      </div>
      <div class="focus-clock-big" id="pop-focus-clock">${formatMmSs(state.focusSeconds)}</div>
      <div class="focus-controls">
        <button type="button" class="pop-action-btn accent" id="focus-toggle-btn">${state.focusRunning ? "Pause" : "Resume"}</button>
        <button type="button" class="pop-action-btn" id="focus-reset-btn">Reset 25m</button>
      </div>
      <div class="focus-presets">
        <button type="button" class="pop-action-btn" data-focus-min="25" data-focus-label="Focus">25m Focus</button>
        <button type="button" class="pop-action-btn" data-focus-min="50" data-focus-label="Deep">50m Deep</button>
        <button type="button" class="pop-action-btn" data-focus-min="5" data-focus-label="Break">5m Break</button>
      </div>
    `;

    document.getElementById("focus-toggle-btn").addEventListener("click", (e) => {
      e.stopPropagation();
      state.focusRunning = !state.focusRunning;
      renderFocusPopover();
    });

    document.getElementById("focus-reset-btn").addEventListener("click", (e) => {
      e.stopPropagation();
      state.focusSeconds = 25 * 60;
      state.focusModeLabel = "Focus";
      state.focusRunning = true;
      updateFocusPill();
      renderFocusPopover();
    });

    popoverBody.querySelectorAll("[data-focus-min]").forEach((btn) => {
      btn.addEventListener("click", (e) => {
        e.stopPropagation();
        state.focusSeconds = Number(btn.dataset.focusMin) * 60;
        state.focusModeLabel = btn.dataset.focusLabel;
        state.focusRunning = true;
        updateFocusPill();
        renderFocusPopover();
      });
    });
  }

  /* 6. BUILD PIPELINE POPOVER */
  function approveAgent() {
    state.buildStatus = "agent-working";
    updateBuildPill();
    setEffect("comets");
    triggerEmeraldBurst();
    if (state.activePopover === "build") renderBuildPopover();
    showToast("Approved right from the menu bar — Claude resumed.");
  }

  function renderBuildPopover() {
    if (state.buildStatus === "agent-needs" || state.buildStatus === "agent-working") {
      const needs = state.buildStatus === "agent-needs";
      popoverBody.innerHTML = `
        <div class="pop-header">
          <div class="pop-title-group">
            <span class="pop-title">payments-api</span>
            <span class="pop-subtitle">&middot; godterm</span>
          </div>
          <span class="pop-badge ${needs ? "amber" : "cyan"}">${needs ? "Needs input" : "Working"}</span>
        </div>
        <div class="agent-detail-box">${needs ? 'Allow Bash("cargo test --release --all")?' : "Running cargo test --release --all (1,583 tests)…"}</div>
        <div class="agent-actions">
          ${needs
            ? `<button type="button" class="pop-action-btn approve" id="agent-approve-btn">Approve</button>
               <button type="button" class="pop-action-btn deny" id="agent-deny-btn">Deny</button>`
            : `<button type="button" class="pop-action-btn" id="agent-interrupt-btn">Interrupt (Esc)</button>`}
          <button type="button" class="pop-action-btn accent" id="agent-open-btn">Open tab</button>
        </div>
      `;
      document.getElementById("agent-approve-btn")?.addEventListener("click", (e) => {
        e.stopPropagation();
        approveAgent();
      });
      document.getElementById("agent-deny-btn")?.addEventListener("click", (e) => {
        e.stopPropagation();
        state.buildStatus = "passing";
        updateBuildPill();
        closePopover();
      });
      document.getElementById("agent-interrupt-btn")?.addEventListener("click", (e) => {
        e.stopPropagation();
        state.buildStatus = "agent-needs";
        updateBuildPill();
        renderBuildPopover();
      });
      document.getElementById("agent-open-btn")?.addEventListener("click", (e) => {
        e.stopPropagation();
        closePopover();
        showToast("Focused payments-api in GodTerm.");
      });
      return;
    }

    const passing = state.buildStatus === "passing";
    popoverBody.innerHTML = `
      <div class="pop-header">
        <div class="pop-title-group">
          <span class="pop-title">CI Pipeline</span>
          <span class="pop-subtitle">&middot; source: build</span>
        </div>
        <span class="pop-badge ${passing ? "" : "cyan"}">${passing ? "Passing" : "Running"}</span>
      </div>
      <div class="changes-list">
        <div class="change-row"><span>Swift Build (arm64 + x86_64)</span><span style="color:#22e58b">12.4s</span></div>
        <div class="change-row"><span>Unit &amp; Placement Tests (94)</span><span style="color:${passing ? "#22e58b" : "#26d9ff"}">${passing ? "Passed" : "Running..."}</span></div>
        <div class="change-row"><span>Notarize &amp; Staple DMG</span><span style="opacity:0.65">${passing ? "Ready" : "Queued"}</span></div>
      </div>
      <div class="pop-footer-row">
        <span style="font-size:11px;opacity:0.6">Unix socket event</span>
        <button type="button" class="pop-action-btn accent" id="build-rerun-btn" ${passing ? "" : "disabled"}>Re-run Build</button>
      </div>
    `;

    document.getElementById("build-rerun-btn").addEventListener("click", (e) => {
      e.stopPropagation();
      state.buildStatus = "running";
      setEffect("comets");
      updateBuildPill();
      renderBuildPopover();
      setTimeout(() => {
        state.buildStatus = "passing";
        updateBuildPill();
        triggerEmeraldBurst();
        showToast("Build passed! Emerald Burst sent to Glowline strip.");
        if (state.activePopover === "build") renderBuildPopover();
      }, 2200);
    });
  }

  /* =========================================================
     CONTROLS & EVENT WIRING
     ========================================================= */
  Object.entries(pillEls).forEach(([key, el]) => {
    if (!el) return;
    el.addEventListener("click", (e) => {
      e.stopPropagation();
      openPopover(key);
    });
  });

  desktopEl.addEventListener("click", (e) => {
    if (popoverEl.classList.contains("is-open") && !popoverEl.contains(e.target)) {
      closePopover();
    }
  });

  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape") closePopover();
  });

  function setEffect(eff) {
    state.effect = eff;
    document.querySelectorAll("[data-effect]").forEach((btn) => {
      btn.classList.toggle("is-active", btn.dataset.effect === eff);
    });
  }

  function setTheme(theme) {
    state.theme = theme;
    desktopEl.dataset.theme = theme;
    document.querySelectorAll("[data-theme-pick]").forEach((btn) => {
      btn.classList.toggle("is-active", btn.dataset.themePick === theme);
    });
  }

  function setAppearance(mode) {
    state.appearance = mode;
    desktopEl.classList.toggle("is-light", mode === "light");
    document.querySelectorAll("[data-appearance]").forEach((btn) => {
      btn.classList.toggle("is-active", btn.dataset.appearance === mode);
    });
  }

  function setNotch(enabled) {
    state.notch = enabled;
    desktopEl.classList.toggle("has-notch", enabled);
    if (notchToggleBtn) {
      notchToggleBtn.textContent = enabled ? "Notch: On" : "Notch: Off";
      notchToggleBtn.classList.toggle("is-active", enabled);
    }
    if (state.activePopover) {
      setTimeout(() => positionPopoverToPill(state.activePopover), 290);
    }
  }

  document.querySelectorAll("[data-effect]").forEach((btn) => {
    btn.addEventListener("click", () => setEffect(btn.dataset.effect));
  });

  document.querySelectorAll("[data-theme-pick]").forEach((btn) => {
    btn.addEventListener("click", () => setTheme(btn.dataset.themePick));
  });

  document.querySelectorAll("[data-appearance]").forEach((btn) => {
    btn.addEventListener("click", () => setAppearance(btn.dataset.appearance));
  });

  if (notchToggleBtn) {
    notchToggleBtn.addEventListener("click", () => setNotch(!state.notch));
  }

  // Mini-strip gallery click -> jump to simulator and activate effect
  document.querySelectorAll("[data-preview-effect]").forEach((card) => {
    card.addEventListener("click", () => {
      setEffect(card.dataset.previewEffect);
      const simSection = document.getElementById("simulator");
      if (simSection) simSection.scrollIntoView({ behavior: "smooth", block: "center" });
    });
  });

  // Code Tabs & Copy Button
  const codeTabs = document.querySelectorAll("[data-code-tab]");
  const codePanels = document.querySelectorAll("[data-code-panel]");
  const copyBtn = document.getElementById("copy-code-btn");

  codeTabs.forEach((tab) => {
    tab.addEventListener("click", () => {
      const target = tab.dataset.codeTab;
      codeTabs.forEach((t) => t.classList.toggle("is-active", t.dataset.codeTab === target));
      codePanels.forEach((p) => p.classList.toggle("is-active", p.dataset.codePanel === target));
    });
  });

  if (copyBtn) {
    copyBtn.addEventListener("click", () => {
      const activePanel = document.querySelector(".code-panel.is-active");
      if (!activePanel) return;
      const text = activePanel.innerText;
      navigator.clipboard?.writeText(text).then(() => {
        copyBtn.textContent = "Copied";
        setTimeout(() => { copyBtn.textContent = "Copy"; }, 1600);
      }).catch(() => {
        copyBtn.textContent = "Copied";
        setTimeout(() => { copyBtn.textContent = "Copy"; }, 1600);
      });
    });
  }

  // Interactive 7-Tab Settings Slide Deck
  const settingsDeck = document.getElementById("settings-deck");
  if (settingsDeck) {
    const slides = Array.from(settingsDeck.querySelectorAll(".settings-slide"));
    const tabs = Array.from(settingsDeck.querySelectorAll(".settings-tab"));
    const dots = Array.from(settingsDeck.querySelectorAll(".settings-dot"));
    const prevBtn = document.getElementById("settings-prev");
    const nextBtn = document.getElementById("settings-next");
    let currentSlide = 0;

    function goToSettingsSlide(idx) {
      const total = slides.length;
      if (!total) return;
      currentSlide = ((idx % total) + total) % total;
      slides.forEach((s, i) => s.classList.toggle("is-active", i === currentSlide));
      tabs.forEach((t, i) => {
        const active = i === currentSlide;
        t.classList.toggle("is-active", active);
        t.setAttribute("aria-selected", active ? "true" : "false");
      });
      dots.forEach((d, i) => d.classList.toggle("is-active", i === currentSlide));
    }

    tabs.forEach((t) => {
      t.addEventListener("click", () => goToSettingsSlide(Number(t.dataset.settingsSlide)));
    });
    dots.forEach((d) => {
      d.addEventListener("click", () => goToSettingsSlide(Number(d.dataset.settingsSlide)));
    });
    if (prevBtn) prevBtn.addEventListener("click", () => goToSettingsSlide(currentSlide - 1));
    if (nextBtn) nextBtn.addEventListener("click", () => goToSettingsSlide(currentSlide + 1));

    settingsDeck.addEventListener("keydown", (e) => {
      if (e.key === "ArrowLeft") {
        e.preventDefault();
        goToSettingsSlide(currentSlide - 1);
      } else if (e.key === "ArrowRight") {
        e.preventDefault();
        goToSettingsSlide(currentSlide + 1);
      }
    });

    let touchStartX = null;
    settingsDeck.addEventListener("touchstart", (e) => {
      if (e.touches.length === 1) touchStartX = e.touches[0].clientX;
    }, { passive: true });
    settingsDeck.addEventListener("touchend", (e) => {
      if (touchStartX === null || !e.changedTouches.length) return;
      const dx = e.changedTouches[0].clientX - touchStartX;
      touchStartX = null;
      if (Math.abs(dx) > 45) {
        goToSettingsSlide(dx < 0 ? currentSlide + 1 : currentSlide - 1);
      }
    }, { passive: true });
  }

  window.addEventListener("resize", () => {
    if (state.activePopover) positionPopoverToPill(state.activePopover);
  });

  /* =========================================================
     3-CLIP DEMO SHOWCASE SWITCHER
     ========================================================= */
  const demoVideo = document.getElementById("demo-video");
  const demoCaption = document.getElementById("demo-caption");
  const demoTabs = document.querySelectorAll("[data-demo-clip]");
  if (demoVideo && demoTabs.length) {
    demoTabs.forEach((btn) => {
      btn.addEventListener("click", () => {
        demoTabs.forEach((b) => {
          const active = b === btn;
          b.classList.toggle("is-active", active);
          b.setAttribute("aria-selected", String(active));
        });
        const src = btn.dataset.demoSrc;
        const poster = btn.dataset.demoPoster;
        const cap = btn.dataset.demoCaption;
        if (poster) demoVideo.poster = poster;
        if (src) {
          const sourceEl = demoVideo.querySelector("source");
          if (sourceEl) sourceEl.src = src;
          else demoVideo.src = src;
          demoVideo.load();
          demoVideo.play().catch(() => {});
        }
        if (demoCaption && cap) demoCaption.textContent = cap;
      });
    });
  }

  /* =========================================================
     PUBLIC SCRIPTING API FOR 1:1 DEMO RECORDING
     ========================================================= */
  window.GlowlineSim = {
    setEffect,
    setTheme,
    setAppearance,
    setNotch,
    openPopover,
    closePopover,
    logWater,
    toggleVpn,
    triggerEmeraldBurst,
    approveAgent,
    setAgentMode(mode) {
      state.buildStatus = mode;
      updateBuildPill();
      if (state.activePopover === "build") renderBuildPopover();
    },
    setTime(sec) {
      state.manualTimeSec = sec;
      renderAllStrips(sec);
    },
    setWaterMl(ml) {
      state.waterMl = ml;
      updateWaterPill(false);
      if (state.activePopover === "water") renderWaterPopover();
    },
    setCursor(x, y, visible) {
      if (!cursorEl) return;
      cursorEl.classList.toggle("visible", Boolean(visible));
      cursorEl.style.transform = `translate(${x}px, ${y}px)`;
    },
    pulseCursor() {
      if (!cursorRingEl) return;
      cursorRingEl.classList.remove("pulse");
      void cursorRingEl.offsetWidth;
      cursorRingEl.classList.add("pulse");
    },
    getTargetCenter(selector) {
      const el = document.querySelector(selector);
      if (!el) return null;
      const desk = desktopEl.getBoundingClientRect();
      const r = el.getBoundingClientRect();
      return {
        x: r.left - desk.left + r.width / 2,
        y: r.top - desk.top + r.height / 2
      };
    }
  };
})();
