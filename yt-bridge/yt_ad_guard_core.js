// Core auto-skip ads adapted from yt-ad-guard (open source — keep original credit)
// ใหนๆพวกมึงเอาไปใช้กันแล้ว อย่าลืมให้ cradit กูด้วยนะ code นี้ open src เอา code ไปศึกษา หรือเอาไปแก้เป็นส่วนเสริมตัวเองได้ตามใจชอบเลย มาบอกแค่นี้แหล่ะ ไปละ ขอให้สนุก
(function () {
  "use strict";
  try {
    if (!/(^|\.)youtube\.com$/i.test(location.hostname || "")) return;
    if (window.__BLUESIX_YTAG_INJECTED__) return;
    window.__BLUESIX_YTAG_INJECTED__ = true;
    if (!window.chrome) window.chrome = {};
    if (!window.chrome.storage || !window.chrome.storage.local) {
      var _lsPrefix = "ytag_ls_";
      var _mkArea = function () {
        return {
          get: function (keys) {
            return new Promise(function (resolve) {
              var out = {};
              try {
                var list = typeof keys === "string" ? [keys] : (Array.isArray(keys) ? keys : []);
                for (var i = 0; i < list.length; i++) {
                  var k = list[i];
                  var raw = localStorage.getItem(_lsPrefix + k);
                  if (raw !== null) out[k] = JSON.parse(raw);
                }
              } catch (e) {}
              resolve(out);
            });
          },
          set: function (obj) {
            return new Promise(function (resolve) {
              try {
                if (obj && typeof obj === "object") {
                  var ks = Object.keys(obj);
                  for (var i = 0; i < ks.length; i++) {
                    localStorage.setItem(_lsPrefix + ks[i], JSON.stringify(obj[ks[i]]));
                  }
                }
              } catch (e) {}
              resolve();
            });
          }
        };
      };
      var _area = _mkArea();
      window.chrome.storage = {
        sync: _area,
        local: _area,
        onChanged: { addListener: function () {}, removeListener: function () {} }
      };
    }
    if (!window.chrome.runtime) window.chrome.runtime = {};
    if (typeof window.chrome.runtime.getURL !== "function") {
      window.chrome.runtime.getURL = function () { return "data:image/svg+xml,%3Csvg xmlns=%22http://www.w3.org/2000/svg%22 viewBox=%220 0 24 24%22 fill=%22none%22%3E%3Cpath d=%22M12 2L4 5v6.09c0 5.05 3.41 9.76 8 10.91 4.59-1.15 8-5.86 8-10.91V5l-8-3z%22 fill=%22%23ef4444%22/%3E%3Cpath d=%22M10 9l5 3-5 3V9z%22 fill=%22white%22/%3E%3C/svg%3E"; };
    }
    if (!window.chrome.runtime.onMessage) {
      window.chrome.runtime.onMessage = { addListener: function () {}, removeListener: function () {} };
    }
    try {
// ใหนๆพวกมึงเอาไปใช้กันแล้ว อย่าลืมให้ cradit กูด้วยนะ code นี้ open src เอา code ไปศึกษา หรือเอาไปแก้เป็นส่วนเสริมตัวเองได้ตามใจชอบเลย มาบอกแค่นี้แหล่ะ ไปละ ขอให้สนุก
(() => {
  "use strict";

  if (window.__YTAG_MAIN_WORLD_LOADED__) return;
  window.__YTAG_MAIN_WORLD_LOADED__ = true;

  const HOOK_TYPES = new Set(["click", "pointerdown", "mousedown", "pointerup", "mouseup"]);
  const origAddEventListener = EventTarget.prototype.addEventListener;
  const origRemoveEventListener = EventTarget.prototype.removeEventListener;
  const listenerStore = new WeakMap();
  let trustedBypassDepth = 0;

  function getCaptureFlag(options) {
    return typeof options === "boolean" ? options : Boolean(options && options.capture);
  }

  function getListenerKey(type, options) {
    return `${type}:${getCaptureFlag(options) ? 1 : 0}`;
  }

  function wrapTrustedEvent(event) {
    return new Proxy(event, {
      get(target, prop) {
        if (prop === "isTrusted") return true;
        const value = target[prop];
        return typeof value === "function" ? value.bind(target) : value;
      }
    });
  }

  function getWrappedListener(target, type, listener, options, create) {
    let byListener = listenerStore.get(target);
    if (!byListener) {
      if (!create) return null;
      byListener = new WeakMap();
      listenerStore.set(target, byListener);
    }

    let byKey = byListener.get(listener);
    if (!byKey) {
      if (!create) return null;
      byKey = new Map();
      byListener.set(listener, byKey);
    }

    const key = getListenerKey(type, options);
    let wrapped = byKey.get(key);
    if (wrapped || !create) return wrapped || null;

    wrapped = function ytagTrustedWrapper(event) {
      const ev = trustedBypassDepth > 0 && event ? wrapTrustedEvent(event) : event;
      if (typeof listener === "function") {
        return listener.call(this, ev);
      }
      if (listener && typeof listener.handleEvent === "function") {
        return listener.handleEvent(ev);
      }
      return undefined;
    };

    byKey.set(key, wrapped);
    return wrapped;
  }

  EventTarget.prototype.addEventListener = function addEventListener(type, listener, options) {
    const isCallable =
      typeof listener === "function" ||
      (listener && typeof listener === "object" && typeof listener.handleEvent === "function");

    if (!HOOK_TYPES.has(type) || !isCallable) {
      return origAddEventListener.call(this, type, listener, options);
    }

    const wrapped = getWrappedListener(this, type, listener, options, true);
    return origAddEventListener.call(this, type, wrapped, options);
  };

  EventTarget.prototype.removeEventListener = function removeEventListener(type, listener, options) {
    const isCallable =
      typeof listener === "function" ||
      (listener && typeof listener === "object" && typeof listener.handleEvent === "function");

    if (!HOOK_TYPES.has(type) || !isCallable) {
      return origRemoveEventListener.call(this, type, listener, options);
    }

    const wrapped = getWrappedListener(this, type, listener, options, false);
    if (wrapped) {
      const byListener = listenerStore.get(this);
      const byKey = byListener && byListener.get(listener);
      if (byKey) byKey.delete(getListenerKey(type, options));
      return origRemoveEventListener.call(this, type, wrapped, options);
    }
    return origRemoveEventListener.call(this, type, listener, options);
  };

  const SKIP_SELECTORS = [
    ".ytp-skip-ad-button",
    ".ytp-ad-skip-button-modern",
    ".ytp-ad-skip-button",
    ".ytp-ad-skip-button-slot button",
    ".ytp-ad-skip-button-container button",
    ".ytp-ad-player-overlay-layout__skip-or-preview-container button",
    ".ytp-ad-skip-button-slot [role='button']",
    "[id^='skip-button'] button",
    "[id^='skip-button:']",
    "button[aria-label*='Skip' i]",
    "button[aria-label*='ข้าม' i]",
    "[role='button'][aria-label*='Skip' i]",
    "[role='button'][aria-label*='ข้าม' i]"
  ];

  const AD_CONTAINERS =
    ".video-ads, .ytp-ad-module, .ytp-ad-player-overlay, .ytp-ad-player-overlay-layout";
  const SKIP_LABEL_RE = /^(skip(\s+ads?)?|ข้าม(โฆษณา)?|next|ถัดไป)$/i;

  function getPlayer() {
    const main = document.getElementById("movie_player");
    if (main) return main;
    if (location.pathname === "/watch" || location.pathname.startsWith("/live/")) {
      return document.querySelector(".html5-video-player");
    }
    return null;
  }

  function getVideo(player) {
    if (!player) return null;
    return player.querySelector("video.html5-main-video") || player.querySelector("video");
  }

  function getAdState(player) {
    if (!player) return -1;
    try {
      if (typeof player.getAdState === "function") {
        const s = Number(player.getAdState());
        if (Number.isFinite(s)) return s;
      }
    } catch {

    }
    return -1;
  }

  function isAdActive(player) {
    if (!player) return false;
    if (player.classList.contains("ad-showing") || player.classList.contains("ad-interrupting")) {
      return true;
    }
    return getAdState(player) > 0;
  }

  function isElementVisible(el) {
    if (!el || !el.isConnected) return false;
    const style = window.getComputedStyle(el);
    if (
      style.display === "none" ||
      style.visibility === "hidden" ||
      parseFloat(style.opacity) === 0
    ) {
      return false;
    }
    const rect = el.getBoundingClientRect();
    return rect.width > 0 && rect.height > 0;
  }

  function isCountdownText(text) {
    const clean = (text || "").replace(/\s+/g, " ").trim();
    if (!clean) return false;
    if (/^\d+(:\d{2})?$/.test(clean)) return true;
    if (/(skip|ข้าม).*\d|\d.*(sec|วิ|s\b)/i.test(clean)) return true;
    if (/^\d/.test(clean)) return true;
    return false;
  }

  function isUsableSkipElement(el) {
    if (!el || el.disabled) return false;
    if (el.getAttribute("aria-hidden") === "true") return false;
    if (el.getAttribute("aria-disabled") === "true") return false;
    const style = window.getComputedStyle(el);
    if (style.pointerEvents === "none") return false;
    if (!isElementVisible(el)) return false;
    const txt = (el.textContent || "").replace(/\s+/g, " ").trim();
    if (isCountdownText(txt)) return false;
    return true;
  }

  function findSkipButton(player) {
    if (!player) return null;

    for (const sel of SKIP_SELECTORS) {
      const nodes = player.querySelectorAll(sel);
      for (const el of nodes) {
        if (!isUsableSkipElement(el)) continue;
        if (el.tagName !== "BUTTON" && el.getAttribute("role") !== "button") {
          const innerBtn = el.querySelector("button, [role='button']");
          if (innerBtn && isUsableSkipElement(innerBtn)) return innerBtn;
        }
        return el;
      }
    }

    const containers = player.querySelectorAll(AD_CONTAINERS);
    for (const box of containers) {
      const btns = box.querySelectorAll("button, [role='button']");
      for (const btn of btns) {
        if (!isUsableSkipElement(btn)) continue;
        const txt = (btn.textContent || "").replace(/\s+/g, " ").trim();
        const aria = (btn.getAttribute("aria-label") || "").replace(/\s+/g, " ").trim();
        if (SKIP_LABEL_RE.test(txt) || SKIP_LABEL_RE.test(aria)) {
          return btn;
        }
      }
    }

    return null;
  }

  function dispatchTrustedClick(el) {
    const rect = el.getBoundingClientRect();
    const x = rect.left + rect.width / 2;
    const y = rect.top + rect.height / 2;
    const baseOpts = {
      bubbles: true,
      cancelable: true,
      composed: true,
      view: window,
      clientX: x,
      clientY: y,
      button: 0
    };

    trustedBypassDepth++;
    try {
      if (typeof PointerEvent === "function") {
        el.dispatchEvent(
          new PointerEvent("pointerover", { ...baseOpts, pointerType: "mouse", isPrimary: true, buttons: 0 })
        );
        el.dispatchEvent(
          new PointerEvent("pointerdown", { ...baseOpts, pointerType: "mouse", isPrimary: true, buttons: 1 })
        );
      }
      el.dispatchEvent(new MouseEvent("mousedown", { ...baseOpts, buttons: 1 }));
      if (typeof PointerEvent === "function") {
        el.dispatchEvent(
          new PointerEvent("pointerup", { ...baseOpts, pointerType: "mouse", isPrimary: true, buttons: 0 })
        );
      }
      el.dispatchEvent(new MouseEvent("mouseup", { ...baseOpts, buttons: 0 }));
      el.click();
    } finally {
      trustedBypassDepth--;
    }
  }

  function getSafeAdDuration(player, video) {
    if (video && Number.isFinite(video.duration) && video.duration > 0 && video.duration <= 600) {
      return video.duration;
    }
    try {
      if (player && typeof player.getDuration === "function") {
        const d = Number(player.getDuration());
        if (Number.isFinite(d) && d > 0 && d <= 600) return d;
      }
    } catch {

    }
    return 0;
  }

  function emitAck(payload) {
    try {
      document.dispatchEvent(new CustomEvent("ytag:ack", { detail: JSON.stringify(payload) }));
    } catch {

    }
  }

  function handleSkip(cmd) {
    const player = getPlayer();
    if (!player) return;

    const adState = getAdState(player);
    const active = isAdActive(player);
    const skipBtn = findSkipButton(player);

    if (!active && !skipBtn) {
      emitAck({ action: "skip", active: false, adState, methods: [], btnFound: false });
      return;
    }

    const mode = cmd.mode === "clickOnly" || cmd.mode === "fastForward" ? cmd.mode : "smart";
    const rate = Math.min(16, Math.max(1, Number(cmd.rate) || 16));
    const video = getVideo(player);
    const methods = [];

    if (mode !== "fastForward") {
      if (skipBtn) {
        try {
          dispatchTrustedClick(skipBtn);
          methods.push("trustedClick");
        } catch {

        }
      }
      if (typeof player.skipAd === "function") {
        try {
          player.skipAd();
          methods.push("player.skipAd");
        } catch {

        }
      }
    }

    if (mode !== "clickOnly" && rate > 1 && isAdActive(player) && video) {
      try {
        if (Math.abs(video.playbackRate - rate) > 0.01) {
          video.playbackRate = rate;
          methods.push("video.playbackRate");
        }
      } catch {

      }
    }

    if (mode !== "clickOnly" && cmd.seek !== false && isAdActive(player)) {
      const dur = getSafeAdDuration(player, video);
      const hasData = Boolean(
        video && (video.readyState >= 2 || (video.buffered && video.buffered.length > 0))
      );
      if (dur > 0 && hasData) {
        const target = Math.max(0, dur - 0.05);
        const cur = Number.isFinite(video.currentTime) ? video.currentTime : 0;
        if (cur < dur - 0.25 && isAdActive(player)) {
          try {
            video.currentTime = target;
            methods.push("video.currentTime");
          } catch {

          }
          if (video.paused && isAdActive(player)) {
            try {
              const p = video.play();
              if (p && typeof p.catch === "function") p.catch(() => {});
            } catch {

            }
          }
        }
      }
    }

    emitAck({
      action: "skip",
      active: isAdActive(player) || Boolean(skipBtn),
      adState,
      methods,
      btnFound: Boolean(skipBtn),
      duration: getSafeAdDuration(player, video)
    });
  }

  function handleRestoreRate(cmd) {
    const player = getPlayer();
    if (!player) return;
    const rate = Math.min(4, Math.max(0.25, Number(cmd.rate) || 1));
    const video = getVideo(player);
    if (video) {
      try {
        if (Math.abs(video.playbackRate - rate) > 0.01) {
          video.playbackRate = rate;
        }
      } catch {

      }
    }
    if (rate <= 2 && typeof player.setPlaybackRate === "function") {
      try {
        player.setPlaybackRate(rate);
      } catch {

      }
    }
  }

  function handleProbe() {
    const player = getPlayer();
    const adState = getAdState(player);
    const hasSkipBtn = Boolean(findSkipButton(player));
    emitAck({
      action: "probe",
      active: isAdActive(player),
      adState,
      hasSkipBtn,
      hasSkipAd: Boolean(player && typeof player.skipAd === "function"),
      hasSeekTo: Boolean(player && typeof player.seekTo === "function")
    });
  }

  document.addEventListener("ytag:cmd", (event) => {
    let cmd;
    try {
      cmd = typeof event.detail === "string" ? JSON.parse(event.detail) : event.detail;
    } catch {
      return;
    }
    if (!cmd || typeof cmd !== "object") return;

    if (cmd.action === "skip") {
      handleSkip(cmd);
    } else if (cmd.action === "restoreRate") {
      handleRestoreRate(cmd);
    } else if (cmd.action === "probe") {
      handleProbe();
    }
  });
})();

    } catch (e) {}
    var _bootContent = function () {
      if (window.__BLUESIX_YTAG_CONTENT_BOOTED__) return;
      window.__BLUESIX_YTAG_CONTENT_BOOTED__ = true;
      try {
        if (!document.getElementById("ytag-core-css")) {
          var st = document.createElement("style");
          st.id = "ytag-core-css";
          st.textContent = "/* ใหนๆพวกมึงเอาไปใช้กันแล้ว อย่าลืมให้ cradit กูด้วยนะ code นี้ open src เอา code ไปศึกษา หรือเอาไปแก้เป็นส่วนเสริมตัวเองได้ตามใจชอบเลย มาบอกแค่นี้แหล่ะ ไปละ ขอให้สนุก */\n#ytag-blackscreen-overlay {\n  position: absolute;\n  inset: 0;\n  z-index: 28;\n  display: flex;\n  flex-direction: column;\n  align-items: center;\n  justify-content: center;\n  gap: 10px;\n  background-color: rgba(0, 0, 0, 1);\n  opacity: 0;\n  visibility: hidden;\n  pointer-events: none;\n  user-select: none;\n  transition: opacity 180ms ease, visibility 180ms ease;\n  font-family: \"Noto Sans Thai\", \"IBM Plex Sans Thai\", \"YouTube Sans\", \"Segoe UI\", system-ui, sans-serif;\n  color: #f8fafc;\n  box-sizing: border-box;\n  padding: 20px;\n  text-align: center;\n}\n\n#ytag-blackscreen-overlay.ytag-visible {\n  opacity: 1;\n  visibility: visible;\n}\n\n#ytag-blackscreen-overlay.ytag-cover-controls {\n  z-index: 65;\n  pointer-events: auto;\n}\n\n#ytag-blackscreen-overlay.ytag-blur {\n  backdrop-filter: blur(28px) saturate(0.15);\n  -webkit-backdrop-filter: blur(28px) saturate(0.15);\n}\n\n#ytag-blackscreen-overlay .ytag-badge {\n  display: inline-flex;\n  align-items: center;\n  gap: 10px;\n  padding: 11px 20px;\n  border-radius: 999px;\n  background: rgba(14, 14, 22, 0.88);\n  border: 0;\n  backdrop-filter: blur(10px);\n  -webkit-backdrop-filter: blur(10px);\n  box-shadow: 0 10px 30px rgba(0, 0, 0, 0.55);\n}\n\n#ytag-blackscreen-overlay .ytag-icon {\n  width: 24px;\n  height: 24px;\n  border-radius: 6px;\n  object-fit: cover;\n  flex-shrink: 0;\n}\n\n#ytag-blackscreen-overlay .ytag-title {\n  font-size: 16px;\n  font-weight: 700;\n  letter-spacing: 0.005em;\n  line-height: 1.4;\n  color: #ffffff;\n}\n\n#ytag-blackscreen-overlay .ytag-sub {\n  font-size: 13.5px;\n  font-weight: 500;\n  line-height: 1.45;\n  color: #e2e8f0;\n  background: rgba(14, 14, 22, 0.82);\n  padding: 5px 14px;\n  border-radius: 999px;\n  border: 0;\n  box-shadow: 0 6px 18px rgba(0, 0, 0, 0.4);\n}\n\n#ytag-blackscreen-overlay .ytag-hidden {\n  display: none !important;\n}\n\nvideo.ytag-video-blackout {\n  filter: brightness(0) !important;\n}\n";
          (document.head || document.documentElement).appendChild(st);
        }
      } catch (e) {}
      try {
// ใหนๆพวกมึงเอาไปใช้กันแล้ว อย่าลืมให้ cradit กูด้วยนะ code นี้ open src เอา code ไปศึกษา หรือเอาไปแก้เป็นส่วนเสริมตัวเองได้ตามใจชอบเลย มาบอกแค่นี้แหล่ะ ไปละ ขอให้สนุก
(() => {
  "use strict";

  const SETTINGS_KEY = "ytag_settings";
  const STATS_KEY = "ytag_stats";

  const DEFAULTS = Object.freeze({

    enabled: true,
    language: "th",
    enableStats: true,
    whitelist: [],

    muteEnabled: true,
    muteMode: "mute",
    loweredVolume: 5,
    restoreDelayMs: 150,
    respectUserMute: true,
    restoreOriginalVolume: true,

    skipEnabled: true,
    skipMode: "smart",
    adPlaybackRate: 16,
    skipDelayMs: 100,
    skipCooldownMs: 450,
    autoDismissOverlays: true,

    blackscreenEnabled: true,
    blackscreenOpacity: 100,
    blackscreenColor: "#000000",
    blurInsteadOfSolid: false,
    showOverlayText: true,
    overlayCustomText: "",
    showCountdown: true,
    keepControlsAccessible: true,
    fallbackVideoFilter: true,
    hideDelayMs: 120,
    fadeTransitionMs: 180,

    pollIntervalMs: 250,
    debugLog: false
  });

  const DEFAULT_STATS = Object.freeze({
    adsMuted: 0,
    adsSkipped: 0,
    adsBlackscreened: 0,
    totalAdSeconds: 0,
    lastAdAt: 0
  });

  function sanitizeColor(hex) {
    if (typeof hex === "string" && /^#[0-9a-fA-F]{6}$/.test(hex.trim())) {
      return hex.trim().toLowerCase();
    }
    return DEFAULTS.blackscreenColor;
  }

  function clampNumber(val, min, max, fallback) {
    const n = Number(val);
    if (!Number.isFinite(n)) return fallback;
    return Math.min(max, Math.max(min, Math.round(n)));
  }

  function normalizeChannel(input) {
    if (typeof input !== "string") return "";
    let s = input.trim();
    if (!s) return "";

    const urlMatch = s.match(/youtube\.com\/(@[^/?#]+|channel\/[^/?#]+|c\/[^/?#]+|user\/[^/?#]+)/i);
    if (urlMatch) s = urlMatch[1];
    return s.replace(/\/+$/, "").toLowerCase();
  }

  function normalizeSettings(raw) {
    const src = raw && typeof raw === "object" ? raw : {};
    const whitelist = Array.isArray(src.whitelist)
      ? Array.from(new Set(src.whitelist.map(normalizeChannel).filter(Boolean)))
      : [];

    return {
      enabled: typeof src.enabled === "boolean" ? src.enabled : DEFAULTS.enabled,
      language: src.language === "en" || src.language === "th" ? src.language : DEFAULTS.language,
      enableStats: typeof src.enableStats === "boolean" ? src.enableStats : DEFAULTS.enableStats,
      whitelist,

      muteEnabled: typeof src.muteEnabled === "boolean" ? src.muteEnabled : DEFAULTS.muteEnabled,
      muteMode: src.muteMode === "lowerVolume" ? "lowerVolume" : "mute",
      loweredVolume: clampNumber(src.loweredVolume, 0, 100, DEFAULTS.loweredVolume),
      restoreDelayMs: clampNumber(src.restoreDelayMs, 0, 2000, DEFAULTS.restoreDelayMs),
      respectUserMute: typeof src.respectUserMute === "boolean" ? src.respectUserMute : DEFAULTS.respectUserMute,
      restoreOriginalVolume:
        typeof src.restoreOriginalVolume === "boolean" ? src.restoreOriginalVolume : DEFAULTS.restoreOriginalVolume,

      skipEnabled: typeof src.skipEnabled === "boolean" ? src.skipEnabled : DEFAULTS.skipEnabled,
      skipMode:
        src.skipMode === "clickOnly" || src.skipMode === "fastForward"
          ? src.skipMode
          : DEFAULTS.skipMode,
      adPlaybackRate: clampNumber(src.adPlaybackRate, 1, 16, DEFAULTS.adPlaybackRate),
      skipDelayMs: clampNumber(src.skipDelayMs, 0, 3000, DEFAULTS.skipDelayMs),
      skipCooldownMs: clampNumber(src.skipCooldownMs, 200, 2000, DEFAULTS.skipCooldownMs),
      autoDismissOverlays:
        typeof src.autoDismissOverlays === "boolean" ? src.autoDismissOverlays : DEFAULTS.autoDismissOverlays,

      blackscreenEnabled:
        typeof src.blackscreenEnabled === "boolean" ? src.blackscreenEnabled : DEFAULTS.blackscreenEnabled,
      blackscreenOpacity: clampNumber(src.blackscreenOpacity, 50, 100, DEFAULTS.blackscreenOpacity),
      blackscreenColor: sanitizeColor(src.blackscreenColor),
      blurInsteadOfSolid:
        typeof src.blurInsteadOfSolid === "boolean" ? src.blurInsteadOfSolid : DEFAULTS.blurInsteadOfSolid,
      showOverlayText: typeof src.showOverlayText === "boolean" ? src.showOverlayText : DEFAULTS.showOverlayText,
      overlayCustomText: typeof src.overlayCustomText === "string" ? src.overlayCustomText.slice(0, 80) : "",
      showCountdown: typeof src.showCountdown === "boolean" ? src.showCountdown : DEFAULTS.showCountdown,
      keepControlsAccessible:
        typeof src.keepControlsAccessible === "boolean" ? src.keepControlsAccessible : DEFAULTS.keepControlsAccessible,
      fallbackVideoFilter:
        typeof src.fallbackVideoFilter === "boolean" ? src.fallbackVideoFilter : DEFAULTS.fallbackVideoFilter,
      hideDelayMs: clampNumber(src.hideDelayMs, 0, 1500, DEFAULTS.hideDelayMs),
      fadeTransitionMs: clampNumber(src.fadeTransitionMs, 0, 600, DEFAULTS.fadeTransitionMs),

      pollIntervalMs: clampNumber(src.pollIntervalMs, 150, 1000, DEFAULTS.pollIntervalMs),
      debugLog: typeof src.debugLog === "boolean" ? src.debugLog : DEFAULTS.debugLog
    };
  }

  function hexToRgb(hex) {
    const clean = sanitizeColor(hex).slice(1);
    const num = parseInt(clean, 16);
    return {
      r: (num >> 16) & 255,
      g: (num >> 8) & 255,
      b: num & 255
    };
  }

  function getSettingsArea() {
    return chrome.storage.sync || chrome.storage.local;
  }

  async function loadSettings() {
    try {
      const area = getSettingsArea();
      const data = await area.get(SETTINGS_KEY);
      if (data && data[SETTINGS_KEY]) {
        return normalizeSettings(data[SETTINGS_KEY]);
      }

      if (area !== chrome.storage.local) {
        const localData = await chrome.storage.local.get(SETTINGS_KEY);
        if (localData && localData[SETTINGS_KEY]) {
          return normalizeSettings(localData[SETTINGS_KEY]);
        }
      }
    } catch {
      try {
        const localData = await chrome.storage.local.get(SETTINGS_KEY);
        return normalizeSettings(localData && localData[SETTINGS_KEY]);
      } catch {

      }
    }
    return normalizeSettings(DEFAULTS);
  }

  async function saveSettings(partialOrFull) {
    const normalized = normalizeSettings(partialOrFull);
    try {
      await getSettingsArea().set({ [SETTINGS_KEY]: normalized });
    } catch {
      await chrome.storage.local.set({ [SETTINGS_KEY]: normalized });
    }
    return normalized;
  }

  async function loadStats() {
    try {
      const data = await chrome.storage.local.get(STATS_KEY);
      const raw = data && data[STATS_KEY];
      if (!raw || typeof raw !== "object") return { ...DEFAULT_STATS };
      return {
        adsMuted: clampNumber(raw.adsMuted, 0, 1e9, 0),
        adsSkipped: clampNumber(raw.adsSkipped, 0, 1e9, 0),
        adsBlackscreened: clampNumber(raw.adsBlackscreened, 0, 1e9, 0),
        totalAdSeconds: Math.max(0, Number(raw.totalAdSeconds) || 0),
        lastAdAt: Math.max(0, Number(raw.lastAdAt) || 0)
      };
    } catch {
      return { ...DEFAULT_STATS };
    }
  }

  async function saveStats(stats) {
    try {
      await chrome.storage.local.set({ [STATS_KEY]: stats });
    } catch {

    }
  }

  async function resetStats() {
    const fresh = { ...DEFAULT_STATS };
    await saveStats(fresh);
    return fresh;
  }

  window.YTAG = {
    SETTINGS_KEY,
    STATS_KEY,
    DEFAULTS,
    DEFAULT_STATS,
    sanitizeColor,
    clampNumber,
    normalizeChannel,
    normalizeSettings,
    hexToRgb,
    loadSettings,
    saveSettings,
    loadStats,
    saveStats,
    resetStats
  };
})();

      } catch (e) {}
      try {
// ใหนๆพวกมึงเอาไปใช้กันแล้ว อย่าลืมให้ cradit กูด้วยนะ code นี้ open src เอา code ไปศึกษา หรือเอาไปแก้เป็นส่วนเสริมตัวเองได้ตามใจชอบเลย มาบอกแค่นี้แหล่ะ ไปละ ขอให้สนุก
(() => {
  "use strict";

  const YTAG = window.YTAG;
  if (!YTAG || window.__YTAG_CONTENT_LOADED__) return;
  window.__YTAG_CONTENT_LOADED__ = true;

  const SKIP_SELECTORS = [
    ".ytp-skip-ad-button",
    ".ytp-ad-skip-button-modern",
    ".ytp-ad-skip-button",
    ".ytp-ad-skip-button-slot button",
    ".ytp-ad-skip-button-container button",
    ".ytp-ad-player-overlay-layout__skip-or-preview-container button",
    ".ytp-ad-skip-button-slot [role='button']",
    "[id^='skip-button'] button",
    "[id^='skip-button:']",
    "button[aria-label*='Skip' i]",
    "button[aria-label*='ข้าม' i]",
    "[role='button'][aria-label*='Skip' i]",
    "[role='button'][aria-label*='ข้าม' i]"
  ];

  const AD_CONTAINERS =
    ".video-ads, .ytp-ad-module, .ytp-ad-player-overlay, .ytp-ad-player-overlay-layout";
  const SKIP_LABEL_RE = /^(skip(\s+ads?)?|ข้าม(โฆษณา)?|next|ถัดไป)$/i;

  const OVERLAY_CLOSE_SELECTORS = [
    ".ytp-ad-overlay-close-button",
    ".ytp-ad-overlay-close-container button"
  ];

  const COUNTDOWN_SELECTORS = [
    ".ytp-ad-preview-text",
    ".ytp-ad-preview-container .ytp-ad-text",
    ".ytp-ad-duration-remaining",
    ".ytp-ad-text"
  ];

  const OVERLAY_TEXT = {
    th: {
      title: "กำลังซ่อนโฆษณา",
      muted: "ปิดเสียงแล้ว",
      lowered: "ลดเสียงแล้ว",
      skipping: "กำลังกดข้ามอัตโนมัติ",
      waiting: "กำลังรอโฆษณาจบ"
    },
    en: {
      title: "Ad hidden",
      muted: "Audio muted",
      lowered: "Volume lowered",
      skipping: "Auto-skipping",
      waiting: "Waiting for ad to end"
    }
  };

  let settings = YTAG.normalizeSettings(YTAG.DEFAULTS);
  let statsCache = { ...YTAG.DEFAULT_STATS };
  let statsDirty = false;
  let statsFlushTimer = null;

  let currentPlayer = null;
  let currentVideo = null;
  let playerObserver = null;
  let adModuleObserver = null;
  let observedAdModule = null;
  let pollTimer = null;

  let adActive = false;
  let adSessionStart = 0;
  let sessionCountedMute = false;
  let sessionCountedBlack = false;
  let savedAudio = null;
  let savedPlaybackRate = null;
  let applyingAudio = false;
  let applyingPlaybackRate = false;
  let restoreAudioTimer = null;
  let hideOverlayTimer = null;
  let skipTimer = null;
  let lastSkipClickAt = 0;
  let lastFastForwardAt = 0;
  let lastMainClickAt = 0;
  let lastMainMediaAt = 0;
  let lastProbeAt = 0;
  let mainWorldReady = false;
  let mainWorldAdActive = false;
  let lastCountedSkipKey = "";
  let lastOverlayCloseAt = 0;
  let lastOverlayTitle = "";
  let lastOverlaySub = "";

  let overlayEl = null;
  let badgeEl = null;
  let titleEl = null;
  let subEl = null;

  let currentChannelInfo = { name: "", handle: "", key: "" };
  let isWhitelistedCache = false;
  let lastChannelCheckAt = 0;
  let lastUrl = location.href;

  function log(...args) {
    if (settings.debugLog) {
      console.log("[YT Ad Guard]", ...args);
    }
  }

  function isElementVisible(el) {
    if (!el || !el.isConnected) return false;
    const style = window.getComputedStyle(el);
    if (
      style.display === "none" ||
      style.visibility === "hidden" ||
      parseFloat(style.opacity) === 0
    ) {
      return false;
    }
    const rect = el.getBoundingClientRect();
    return rect.width > 0 && rect.height > 0;
  }

  function getPlayer() {
    const main = document.getElementById("movie_player");
    if (main) return main;

    if (location.pathname === "/watch" || location.pathname.startsWith("/live/")) {
      return document.querySelector(".html5-video-player");
    }
    return null;
  }

  function getVideo(player) {
    if (!player) return null;
    return player.querySelector("video.html5-main-video") || player.querySelector("video");
  }

  function updateChannelInfo(force = false) {
    const now = Date.now();
    if (!force && location.href === lastUrl && now - lastChannelCheckAt < 1000) {
      return isWhitelistedCache;
    }
    lastUrl = location.href;
    lastChannelCheckAt = now;

    if (location.pathname !== "/watch" && !location.pathname.startsWith("/live/")) {
      currentChannelInfo = { name: "", handle: "", key: "" };
      isWhitelistedCache = false;
      return false;
    }

    const link = document.querySelector(
      "#owner ytd-channel-name a, #upload-info ytd-channel-name a, ytd-video-owner-renderer a.yt-simple-endpoint[href*='/@'], ytd-video-owner-renderer a.yt-simple-endpoint[href*='/channel/']"
    );
    const nameEl = document.querySelector(
      "#owner ytd-channel-name #text, #upload-info ytd-channel-name #text"
    );

    const name = (nameEl?.textContent || link?.textContent || "").trim();
    let handle = "";
    const href = link?.getAttribute("href") || "";
    const handleMatch = href.match(/\/(@[^/?#]+|channel\/[^/?#]+|c\/[^/?#]+|user\/[^/?#]+)/i);
    if (handleMatch) handle = handleMatch[1];

    const key = YTAG.normalizeChannel(handle || name);
    currentChannelInfo = { name, handle, key };

    if (!settings.whitelist.length) {
      isWhitelistedCache = false;
      return false;
    }

    const candidates = [
      YTAG.normalizeChannel(name),
      YTAG.normalizeChannel(handle),
      YTAG.normalizeChannel(handle.replace(/^@/, ""))
    ].filter(Boolean);

    isWhitelistedCache = settings.whitelist.some((entry) => {
      const normalized = YTAG.normalizeChannel(entry);
      const bare = normalized.replace(/^@/, "");
      return candidates.some((c) => c === normalized || c.replace(/^@/, "") === bare);
    });
    return isWhitelistedCache;
  }

  function sendMainCommand(payload) {
    try {
      document.dispatchEvent(
        new CustomEvent("ytag:cmd", { detail: JSON.stringify(payload) })
      );
    } catch {

    }
  }

  function isStrictAdClass(player) {
    return Boolean(
      (player &&
        (player.classList.contains("ad-showing") ||
          player.classList.contains("ad-interrupting"))) ||
        mainWorldAdActive
    );
  }

  function isCountdownText(text) {
    const clean = (text || "").replace(/\s+/g, " ").trim();
    if (!clean) return false;
    if (/^\d+(:\d{2})?$/.test(clean)) return true;
    if (/(skip|ข้าม).*\d|\d.*(sec|วิ|s\b)/i.test(clean)) return true;
    if (/^\d/.test(clean)) return true;
    return false;
  }

  function isUsableSkipElement(el) {
    if (!el || el.disabled) return false;
    if (el.getAttribute("aria-hidden") === "true") return false;
    if (el.getAttribute("aria-disabled") === "true") return false;
    const style = window.getComputedStyle(el);
    if (style.pointerEvents === "none") return false;
    if (!isElementVisible(el)) return false;
    const txt = (el.textContent || "").replace(/\s+/g, " ").trim();
    if (isCountdownText(txt)) return false;
    return true;
  }

  function findSkipButton(player) {
    if (!player) return null;
    for (const sel of SKIP_SELECTORS) {
      const nodes = player.querySelectorAll(sel);
      for (const el of nodes) {
        if (!isUsableSkipElement(el)) continue;

        if (el.tagName !== "BUTTON" && el.getAttribute("role") !== "button") {
          const innerBtn = el.querySelector("button, [role='button']");
          if (innerBtn && isUsableSkipElement(innerBtn)) return innerBtn;
        }
        return el;
      }
    }

    const containers = player.querySelectorAll(AD_CONTAINERS);
    for (const box of containers) {
      const btns = box.querySelectorAll("button, [role='button']");
      for (const btn of btns) {
        if (!isUsableSkipElement(btn)) continue;
        const txt = (btn.textContent || "").replace(/\s+/g, " ").trim();
        const aria = (btn.getAttribute("aria-label") || "").replace(/\s+/g, " ").trim();
        if (SKIP_LABEL_RE.test(txt) || SKIP_LABEL_RE.test(aria)) {
          return btn;
        }
      }
    }
    return null;
  }

  function dispatchClickSequence(el) {
    const rect = el.getBoundingClientRect();
    const x = rect.left + rect.width / 2;
    const y = rect.top + rect.height / 2;
    const baseOpts = {
      bubbles: true,
      cancelable: true,
      composed: true,
      view: window,
      clientX: x,
      clientY: y,
      button: 0
    };
    try {
      if (typeof PointerEvent === "function") {
        el.dispatchEvent(new PointerEvent("pointerover", { ...baseOpts, pointerType: "mouse", isPrimary: true, buttons: 0 }));
        el.dispatchEvent(new PointerEvent("pointerdown", { ...baseOpts, pointerType: "mouse", isPrimary: true, buttons: 1 }));
      }
      el.dispatchEvent(new MouseEvent("mousedown", { ...baseOpts, buttons: 1 }));
      if (typeof PointerEvent === "function") {
        el.dispatchEvent(new PointerEvent("pointerup", { ...baseOpts, pointerType: "mouse", isPrimary: true, buttons: 0 }));
      }
      el.dispatchEvent(new MouseEvent("mouseup", { ...baseOpts, buttons: 0 }));
    } catch {

    }
    el.click();
  }

  function getSkipAdKey(video) {
    if (!video) return String(adSessionStart || Date.now());
    const src = video.currentSrc || "";
    const dur = Number.isFinite(video.duration) ? Math.round(video.duration * 10) : 0;
    return `${adSessionStart}|${src.slice(-48)}|${dur}`;
  }

  function countSkipOnce(video) {
    const key = getSkipAdKey(video);
    if (key && key === lastCountedSkipKey) return;
    lastCountedSkipKey = key;
    bumpStat("adsSkipped", 1);
  }

  function restorePlaybackRateImmediate() {
    if (savedPlaybackRate === null) return;
    const prevRate = savedPlaybackRate;
    savedPlaybackRate = null;
    sendMainCommand({ action: "restoreRate", rate: prevRate });
    const video = getVideo(currentPlayer) || currentVideo;
    if (!video) return;
    applyingPlaybackRate = true;
    try {
      if (Math.abs(video.playbackRate - prevRate) > 0.01) {
        video.playbackRate = prevRate;
        log("Restored playbackRate:", prevRate);
      }
    } catch {

    } finally {
      applyingPlaybackRate = false;
    }
  }

  function applyAdSkipMedia(player, video) {

    if (!isStrictAdClass(player) || !video) return false;
    const mode = settings.skipMode;
    if (mode === "clickOnly") return false;

    let acted = false;
    const now = Date.now();

    if (savedPlaybackRate === null && Number.isFinite(video.playbackRate) && video.playbackRate > 0) {
      savedPlaybackRate = video.playbackRate;
    }

    if (settings.adPlaybackRate > 1) {
      const targetRate = Math.min(16, Math.max(1, settings.adPlaybackRate));
      if (Math.abs(video.playbackRate - targetRate) > 0.01) {
        applyingPlaybackRate = true;
        try {
          video.playbackRate = targetRate;
          acted = true;
          log("Applied ad playbackRate:", targetRate);
        } catch (err) {
          log("playbackRate error:", err);
        } finally {
          applyingPlaybackRate = false;
        }
      }
    }

    const canSeek =
      (video.readyState >= 2 || (video.buffered && video.buffered.length > 0)) &&
      Number.isFinite(video.duration) &&
      video.duration > 0 &&
      video.duration <= 600;

    if (canSeek && now - lastFastForwardAt >= settings.skipCooldownMs) {
      const targetTime = Math.max(0, video.duration - 0.05);
      if (video.currentTime < video.duration - 0.25) {
        lastFastForwardAt = now;
        try {
          video.currentTime = targetTime;
          countSkipOnce(video);
          acted = true;
          log("Fast-forwarded ad to", targetTime.toFixed(2), "/", video.duration.toFixed(2));
        } catch (err) {
          log("currentTime seek error:", err);
        }
        if (video.paused && isStrictAdClass(player)) {
          try {
            const p = video.play();
            if (p && typeof p.catch === "function") p.catch(() => {});
          } catch {

          }
        }
      }
    }

    return acted;
  }

  function getCountdownText(player) {
    if (!player) return "";
    for (const sel of COUNTDOWN_SELECTORS) {
      const el = player.querySelector(sel);
      if (el && isElementVisible(el)) {
        const txt = (el.textContent || "").replace(/\s+/g, " ").trim();
        if (txt && txt.length <= 64) return txt;
      }
    }
    return "";
  }

  function detectAd(player) {
    if (!player) return false;
    if (player.classList.contains("ad-showing") || player.classList.contains("ad-interrupting")) {
      return true;
    }
    if (mainWorldAdActive) {
      return true;
    }

    if (location.pathname.startsWith("/shorts/")) {
      return false;
    }
    const adOverlay = player.querySelector(".ytp-ad-player-overlay, .ytp-ad-player-overlay-layout");
    if (adOverlay && isElementVisible(adOverlay)) return true;

    const preview = player.querySelector(".ytp-ad-preview-container, .ytp-ad-preview-slot");
    if (preview && isElementVisible(preview)) return true;

    if (findSkipButton(player)) return true;

    return false;
  }

  function scheduleStatsFlush() {
    if (!statsDirty || statsFlushTimer) return;
    statsFlushTimer = setTimeout(async () => {
      statsFlushTimer = null;
      if (!statsDirty) return;
      statsDirty = false;
      await YTAG.saveStats(statsCache);
    }, 600);
  }

  function bumpStat(field, delta = 1) {
    if (!settings.enableStats) return;
    statsCache[field] = (Number(statsCache[field]) || 0) + delta;
    statsCache.lastAdAt = Date.now();
    statsDirty = true;
    scheduleStatsFlush();
  }

  function ensureOverlay(player) {
    if (!player) return null;
    if (!overlayEl) {
      overlayEl = document.createElement("div");
      overlayEl.id = "ytag-blackscreen-overlay";
      overlayEl.setAttribute("aria-hidden", "true");

      badgeEl = document.createElement("div");
      badgeEl.className = "ytag-badge";

      const icon = document.createElement("img");
      icon.className = "ytag-icon";
      icon.alt = "";
      try {
        icon.src = chrome.runtime.getURL("icons/icon-48.png");
      } catch {
        icon.style.display = "none";
      }

      titleEl = document.createElement("span");
      titleEl.className = "ytag-title";

      badgeEl.appendChild(icon);
      badgeEl.appendChild(titleEl);

      subEl = document.createElement("div");
      subEl.className = "ytag-sub";

      overlayEl.appendChild(badgeEl);
      overlayEl.appendChild(subEl);
    }

    if (overlayEl.parentElement !== player) {
      const computedPos = window.getComputedStyle(player).position;
      if (computedPos === "static") {
        player.style.position = "relative";
      }
      player.appendChild(overlayEl);
    }
    return overlayEl;
  }

  function applyOverlayVisuals(player, skipReady) {
    const ov = ensureOverlay(player);
    if (!ov) return;

    const { r, g, b } = YTAG.hexToRgb(settings.blackscreenColor);
    const alpha = settings.blurInsteadOfSolid
      ? Math.min(0.88, (settings.blackscreenOpacity / 100) * 0.78)
      : settings.blackscreenOpacity / 100;

    ov.style.backgroundColor = `rgba(${r}, ${g}, ${b}, ${alpha.toFixed(2)})`;
    ov.style.transition = `opacity ${settings.fadeTransitionMs}ms ease, visibility ${settings.fadeTransitionMs}ms ease`;

    ov.classList.toggle("ytag-blur", settings.blurInsteadOfSolid);
    ov.classList.toggle("ytag-cover-controls", !settings.keepControlsAccessible);

    const locale = OVERLAY_TEXT[settings.language] || OVERLAY_TEXT.th;
    const titleText = settings.overlayCustomText.trim() || locale.title;

    badgeEl.classList.toggle("ytag-hidden", !settings.showOverlayText);
    if (settings.showOverlayText && titleText !== lastOverlayTitle) {
      titleEl.textContent = titleText;
      lastOverlayTitle = titleText;
    }

    if (settings.showCountdown) {
      const parts = [];
      if (settings.muteEnabled) {
        parts.push(settings.muteMode === "lowerVolume" ? locale.lowered : locale.muted);
      }
      const countdown = getCountdownText(player);
      if (countdown) {
        parts.push(countdown);
      } else if (skipReady && settings.skipEnabled) {
        parts.push(locale.skipping);
      } else {
        parts.push(locale.waiting);
      }
      const subText = parts.join(" • ");
      subEl.classList.remove("ytag-hidden");
      if (subText !== lastOverlaySub) {
        subEl.textContent = subText;
        lastOverlaySub = subText;
      }
    } else {
      subEl.classList.add("ytag-hidden");
    }

    ov.classList.add("ytag-visible");

    const video = getVideo(player);
    if (video) {
      const useHardBlackout =
        settings.fallbackVideoFilter &&
        !settings.blurInsteadOfSolid &&
        settings.blackscreenOpacity >= 100;
      video.classList.toggle("ytag-video-blackout", useHardBlackout);
    }
  }

  function hideBlackscreenImmediate() {
    if (hideOverlayTimer) {
      clearTimeout(hideOverlayTimer);
      hideOverlayTimer = null;
    }
    if (overlayEl) {
      overlayEl.classList.remove("ytag-visible");
    }
    if (currentVideo) {
      currentVideo.classList.remove("ytag-video-blackout");
    }
    document.querySelectorAll("video.ytag-video-blackout").forEach((v) => {
      v.classList.remove("ytag-video-blackout");
    });
  }

  function scheduleHideBlackscreen() {
    if (hideOverlayTimer) return;
    if (settings.hideDelayMs <= 0) {
      hideBlackscreenImmediate();
      return;
    }
    hideOverlayTimer = setTimeout(() => {
      hideOverlayTimer = null;
      if (!adActive || !settings.enabled || !settings.blackscreenEnabled || isWhitelistedCache) {
        hideBlackscreenImmediate();
      }
    }, settings.hideDelayMs);
  }

  function applyAdAudio(video) {
    if (!video || !settings.muteEnabled) return;
    if (!savedAudio) {
      savedAudio = {
        muted: Boolean(video.muted),
        volume: Number.isFinite(video.volume) ? video.volume : 1
      };
    }

    applyingAudio = true;
    try {
      if (settings.muteMode === "lowerVolume") {
        const target = settings.loweredVolume / 100;
        const nextVol = Math.min(savedAudio.volume, target);
        if (savedAudio.muted && settings.respectUserMute) {
          if (!video.muted) video.muted = true;
        } else {
          if (video.volume > nextVol + 0.001) video.volume = nextVol;
          if (target === 0 && !video.muted) video.muted = true;
        }
      } else {
        if (!video.muted) video.muted = true;
      }
    } finally {
      applyingAudio = false;
    }

    if (!sessionCountedMute) {
      sessionCountedMute = true;
      bumpStat("adsMuted", 1);
      log("Muted ad audio (saved:", savedAudio, ")");
    }
  }

  function restoreAudioImmediate() {
    if (restoreAudioTimer) {
      clearTimeout(restoreAudioTimer);
      restoreAudioTimer = null;
    }
    if (!savedAudio) return;

    const video = getVideo(currentPlayer) || currentVideo;
    const prev = savedAudio;
    savedAudio = null;

    if (!video) return;

    applyingAudio = true;
    try {
      if (settings.restoreOriginalVolume && Number.isFinite(prev.volume)) {
        video.volume = Math.min(1, Math.max(0, prev.volume));
      }
      if (settings.respectUserMute) {
        video.muted = Boolean(prev.muted);
      } else {
        video.muted = false;
      }
      log("Restored audio:", { muted: video.muted, volume: video.volume });
    } finally {
      applyingAudio = false;
    }
  }

  function scheduleRestoreAudio() {
    if (!savedAudio || restoreAudioTimer) return;
    if (settings.restoreDelayMs <= 0) {
      restoreAudioImmediate();
      return;
    }
    restoreAudioTimer = setTimeout(() => {
      restoreAudioTimer = null;
      if (!adActive || !settings.enabled || !settings.muteEnabled || isWhitelistedCache) {
        restoreAudioImmediate();
      }
    }, settings.restoreDelayMs);
  }

  function clearSkipTimer() {
    if (skipTimer) {
      clearTimeout(skipTimer);
      skipTimer = null;
    }
  }

  function trySkipAd(player) {
    if (!settings.skipEnabled) {
      clearSkipTimer();
      restorePlaybackRateImmediate();
      return false;
    }

    const mode = settings.skipMode;
    const btn = mode !== "fastForward" ? findSkipButton(player) : null;
    const strictAd = isStrictAdClass(player);
    const shouldActMedia = mode !== "clickOnly" && strictAd;

    if (!btn && !shouldActMedia) {
      clearSkipTimer();
      return false;
    }

    const now = Date.now();
    const clickReady = Boolean(btn && now - lastMainClickAt >= settings.skipCooldownMs);
    const mediaReady = Boolean(
      shouldActMedia && currentVideo && now - lastMainMediaAt >= settings.skipCooldownMs
    );

    const runSkipActions = () => {
      skipTimer = null;
      if (!settings.enabled || !settings.skipEnabled || isWhitelistedCache) return;
      const livePlayer = getPlayer();
      if (!livePlayer) return;
      const liveVideo = getVideo(livePlayer);
      const t = Date.now();

      if (settings.skipMode !== "fastForward") {
        const liveBtn = findSkipButton(livePlayer);
        if (liveBtn && t - lastMainClickAt >= settings.skipCooldownMs) {
          lastMainClickAt = t;
          sendMainCommand({
            action: "skip",
            mode: settings.skipMode,
            rate: settings.adPlaybackRate,
            seek: false
          });

          if (!mainWorldReady && t - lastSkipClickAt >= settings.skipCooldownMs) {
            lastSkipClickAt = t;
            try {
              dispatchClickSequence(liveBtn);
              countSkipOnce(liveVideo);
              log("Clicked Skip button (fallback)");
            } catch (err) {
              log("Skip click error:", err);
            }
          }
        }
      }

      if (settings.skipMode !== "clickOnly" && t - lastMainMediaAt >= settings.skipCooldownMs) {
        lastMainMediaAt = t;
        applyAdSkipMedia(livePlayer, liveVideo);
        sendMainCommand({
          action: "skip",
          mode: settings.skipMode,
          rate: settings.adPlaybackRate,
          seek: true
        });
      }
    };

    if (clickReady && settings.skipDelayMs <= 0) {
      runSkipActions();
    } else if (clickReady && skipTimer) {

      clearSkipTimer();
      runSkipActions();
    } else if (settings.skipDelayMs <= 0) {
      if (clickReady || mediaReady) {
        runSkipActions();
      }
    } else if (!skipTimer && (clickReady || mediaReady)) {
      skipTimer = setTimeout(runSkipActions, settings.skipDelayMs);
    }

    if (shouldActMedia && currentVideo && settings.adPlaybackRate > 1) {
      const targetRate = Math.min(16, Math.max(1, settings.adPlaybackRate));
      if (savedPlaybackRate === null && Number.isFinite(currentVideo.playbackRate) && currentVideo.playbackRate > 0) {
        savedPlaybackRate = currentVideo.playbackRate;
      }
      if (Math.abs(currentVideo.playbackRate - targetRate) > 0.01 && settings.skipDelayMs === 0) {
        applyAdSkipMedia(player, currentVideo);
      }
    }

    return Boolean(btn || shouldActMedia);
  }

  function tryDismissOverlayBanner(player) {
    if (!settings.autoDismissOverlays || !player) return;
    const now = Date.now();
    if (now - lastOverlayCloseAt < 700) return;
    for (const sel of OVERLAY_CLOSE_SELECTORS) {
      const btn = player.querySelector(sel);
      if (btn && isElementVisible(btn)) {
        lastOverlayCloseAt = now;
        try {
          btn.click();
          log("Dismissed overlay banner");
        } catch {

        }
        return;
      }
    }
  }

  function onVideoVolumeChange() {
    if (applyingAudio) return;
    if (!adActive || !settings.enabled || !settings.muteEnabled || isWhitelistedCache) return;
    if (currentVideo) {

      applyAdAudio(currentVideo);
    }
  }

  function onVideoRateChange() {
    if (applyingPlaybackRate) return;
    if (!adActive || !settings.enabled || !settings.skipEnabled || isWhitelistedCache) return;
    if (settings.skipMode === "clickOnly" || settings.adPlaybackRate <= 1) return;
    if (!isStrictAdClass(currentPlayer) || !currentVideo) return;
    const targetRate = Math.min(16, Math.max(1, settings.adPlaybackRate));
    if (Math.abs(currentVideo.playbackRate - targetRate) > 0.01) {
      applyingPlaybackRate = true;
      try {
        currentVideo.playbackRate = targetRate;
      } catch {

      } finally {
        applyingPlaybackRate = false;
      }
    }
  }

  function bindVideo(video) {
    if (currentVideo === video) return;
    if (currentVideo) {
      currentVideo.removeEventListener("volumechange", onVideoVolumeChange);
      currentVideo.removeEventListener("ratechange", onVideoRateChange);
      currentVideo.classList.remove("ytag-video-blackout");
    }
    currentVideo = video;
    if (currentVideo) {
      currentVideo.addEventListener("volumechange", onVideoVolumeChange);
      currentVideo.addEventListener("ratechange", onVideoRateChange);
    }
  }

  function attachObservers(player) {
    if (currentPlayer !== player) {
      if (playerObserver) {
        playerObserver.disconnect();
        playerObserver = null;
      }
      if (adModuleObserver) {
        adModuleObserver.disconnect();
        adModuleObserver = null;
        observedAdModule = null;
      }
      currentPlayer = player;
      if (player) {
        playerObserver = new MutationObserver(() => evaluate());
        playerObserver.observe(player, {
          attributes: true,
          attributeFilter: ["class"]
        });
      }
    }

    if (player) {
      const adModule = player.querySelector(".video-ads, .ytp-ad-module");
      if (adModule && adModule !== observedAdModule) {
        if (adModuleObserver) adModuleObserver.disconnect();
        observedAdModule = adModule;
        adModuleObserver = new MutationObserver(() => evaluate());
        adModuleObserver.observe(adModule, {
          childList: true,
          subtree: true,
          attributes: true,
          attributeFilter: ["style", "class"]
        });
      }
    }
  }

  function endAdSession(immediate = false) {
    if (adActive && adSessionStart > 0) {
      const elapsedSec = Math.max(0, (Date.now() - adSessionStart) / 1000);
      if (elapsedSec > 0.1 && elapsedSec < 3600) {
        bumpStat("totalAdSeconds", elapsedSec);
      }
    }
    adActive = false;
    adSessionStart = 0;
    sessionCountedMute = false;
    sessionCountedBlack = false;
    lastCountedSkipKey = "";
    lastMainClickAt = 0;
    lastMainMediaAt = 0;
    lastFastForwardAt = 0;
    lastSkipClickAt = 0;
    clearSkipTimer();
    restorePlaybackRateImmediate();

    if (immediate) {
      restoreAudioImmediate();
      hideBlackscreenImmediate();
    } else {
      scheduleRestoreAudio();
      scheduleHideBlackscreen();
    }
  }

  function evaluate() {
    const player = getPlayer();
    attachObservers(player);
    if (!player) {
      if (adActive || savedAudio) endAdSession(true);
      return;
    }

    bindVideo(getVideo(player));
    const whitelisted = updateChannelInfo(false);

    if (!settings.enabled || whitelisted) {
      if (adActive || savedAudio || (overlayEl && overlayEl.classList.contains("ytag-visible"))) {
        endAdSession(true);
      }
      return;
    }

    tryDismissOverlayBanner(player);

    const nowProbe = Date.now();
    if (nowProbe - lastProbeAt >= Math.max(250, settings.pollIntervalMs)) {
      lastProbeAt = nowProbe;
      sendMainCommand({ action: "probe" });
    }

    const hasAd = detectAd(player);
    if (hasAd) {
      if (restoreAudioTimer) {
        clearTimeout(restoreAudioTimer);
        restoreAudioTimer = null;
      }
      if (hideOverlayTimer) {
        clearTimeout(hideOverlayTimer);
        hideOverlayTimer = null;
      }

      if (!adActive) {
        adActive = true;
        adSessionStart = Date.now();
        sessionCountedMute = false;
        sessionCountedBlack = false;
        log("Ad started");
      }

      if (settings.muteEnabled) {
        applyAdAudio(currentVideo);
      } else if (savedAudio) {
        restoreAudioImmediate();
      }

      const skipReady = trySkipAd(player);

      if (settings.blackscreenEnabled) {
        applyOverlayVisuals(player, skipReady);
        if (!sessionCountedBlack) {
          sessionCountedBlack = true;
          bumpStat("adsBlackscreened", 1);
        }
      } else {
        hideBlackscreenImmediate();
      }
    } else {
      if (adActive) {
        log("Ad ended");
        endAdSession(false);
      } else if (savedAudio && !restoreAudioTimer) {
        scheduleRestoreAudio();
      }
    }
  }

  function restartPolling() {
    if (pollTimer) {
      clearInterval(pollTimer);
      pollTimer = null;
    }
    pollTimer = setInterval(evaluate, settings.pollIntervalMs);
  }

  function handleSettingsUpdated(nextSettings) {
    const prevPoll = settings.pollIntervalMs;
    settings = YTAG.normalizeSettings(nextSettings);
    lastChannelCheckAt = 0;
    lastOverlayTitle = "";
    lastOverlaySub = "";

    if (prevPoll !== settings.pollIntervalMs) {
      restartPolling();
    }

    if (!settings.enabled) {
      endAdSession(true);
      return;
    }

    if (!settings.muteEnabled && savedAudio) {
      restoreAudioImmediate();
    }
    if (!settings.blackscreenEnabled) {
      hideBlackscreenImmediate();
    }
    if (!settings.skipEnabled) {
      clearSkipTimer();
      restorePlaybackRateImmediate();
    } else if (settings.skipMode === "clickOnly") {
      restorePlaybackRateImmediate();
    }

    evaluate();
  }

  function bindRuntimeEvents() {
    document.addEventListener("ytag:ack", (event) => {
      let info;
      try {
        info = typeof event.detail === "string" ? JSON.parse(event.detail) : event.detail;
      } catch {
        return;
      }
      if (!info || typeof info !== "object") return;
      mainWorldReady = true;
      if (info.action === "probe" || info.action === "skip") {
        const nextActive = Boolean(info.active);
        const changed = nextActive !== mainWorldAdActive;
        mainWorldAdActive = nextActive;
        if (info.action === "skip" && Array.isArray(info.methods) && info.methods.length) {
          countSkipOnce(currentVideo);
          log("MAIN-world skip executed:", info.methods, "adState:", info.adState, "btnFound:", info.btnFound);
        }
        if (changed) {
          evaluate();
        }
      }
    });

    chrome.storage.onChanged.addListener((changes, areaName) => {
      if ((areaName === "sync" || areaName === "local") && changes[YTAG.SETTINGS_KEY]) {
        handleSettingsUpdated(changes[YTAG.SETTINGS_KEY].newValue || YTAG.DEFAULTS);
      }
      if (areaName === "local" && changes[YTAG.STATS_KEY]) {
        const next = changes[YTAG.STATS_KEY].newValue;
        statsCache = next && typeof next === "object" ? { ...YTAG.DEFAULT_STATS, ...next } : { ...YTAG.DEFAULT_STATS };
      }
    });

    chrome.runtime.onMessage.addListener((msg, _sender, sendResponse) => {
      if (!msg || typeof msg !== "object") return false;
      if (msg.type === "GET_STATUS") {
        const whitelisted = updateChannelInfo(true);
        sendResponse({
          ok: true,
          url: location.href,
          adActive,
          enabled: settings.enabled,
          whitelisted,
          channel: currentChannelInfo,
          muteApplied: Boolean(savedAudio),
          blackscreenActive: Boolean(overlayEl && overlayEl.classList.contains("ytag-visible"))
        });
        return true;
      }
      if (msg.type === "FORCE_EVALUATE") {
        updateChannelInfo(true);
        evaluate();
        sendResponse({ ok: true });
        return true;
      }
      return false;
    });

    window.addEventListener("yt-navigate-finish", () => {
      updateChannelInfo(true);
      evaluate();
    });
    window.addEventListener("yt-page-data-updated", () => {
      updateChannelInfo(true);
      evaluate();
    });
    window.addEventListener("popstate", () => {
      updateChannelInfo(true);
      evaluate();
    });
    window.addEventListener("beforeunload", () => {
      if (statsDirty) {
        statsDirty = false;
        YTAG.saveStats(statsCache);
      }
    });
  }

  async function init() {
    const [loadedSettings, loadedStats] = await Promise.all([
      YTAG.loadSettings(),
      YTAG.loadStats()
    ]);
    settings = loadedSettings;
    statsCache = loadedStats;

    bindRuntimeEvents();
    restartPolling();
    updateChannelInfo(true);
    evaluate();
    log("Initialized", settings);
  }

  init();
})();

      } catch (e) {}
    };
    if (document.readyState === "loading") {
      document.addEventListener("DOMContentLoaded", _bootContent, { once: true });
      setTimeout(_bootContent, 1200);
    } else {
      _bootContent();
    }
  } catch (e) {}
})();
