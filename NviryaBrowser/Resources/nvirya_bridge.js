// Nvirya Browser — Native WKWebView JavaScript Bridge
// Handles DevTools (Console, Network, DOM, CSS, Storage, Performance),
// Scroll-Tracking Element Picker, Reader Mode, Dark Mode, Blob Downloads,
// Media Detection, Anti-Fingerprinting, Clipboard Guard, Header Overrides.
(function() {
  'use strict';
  if (window.__nviryaBridgeReady) return;
  window.__nviryaBridgeReady = true;

  function post(type, payload) {
    try {
      if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.nviryaBridge) {
        window.webkit.messageHandlers.nviryaBridge.postMessage({
          type: type,
          payload: payload || {},
          url: String(location.href || ''),
          ts: Date.now()
        });
      }
    } catch (_) {}
  }

  var state = {
    adblockEnabled: true,
    darkMode: false,
    antiFingerprint: false,
    clipboardGuard: true,
    headerOverrides: {},
    pickerActive: false,
    pickerBaseTarget: null,
    pickerCurrentNode: null,
    pickerDepth: 0,
    pickerOverlay: null,
    pickerLabel: null,
    pickerRafId: 0
  };

  // --- 1. Console Capture ---
  var origConsole = {
    log: console.log.bind(console),
    warn: console.warn.bind(console),
    error: console.error.bind(console),
    info: console.info.bind(console)
  };
  function formatArgs(args) {
    var out = [];
    for (var i = 0; i < args.length; i++) {
      var a = args[i];
      try {
        out.push((typeof a === 'object' && a !== null) ? JSON.stringify(a).slice(0, 600) : String(a).slice(0, 600));
      } catch (_) {
        out.push('[Unserializable]');
      }
    }
    return out.join(' ');
  }
  ['log', 'warn', 'error', 'info'].forEach(function(level) {
    console[level] = function() {
      post('console', { level: level, message: formatArgs(arguments) });
      return origConsole[level].apply(console, arguments);
    };
  });
  window.addEventListener('error', function(e) {
    post('console', { level: 'error', message: (e.message || 'Script error') + ' @ ' + (e.filename || '') + ':' + (e.lineno || 0) });
  });

  // --- 2. JS-Observed Network Monitor + Header Overrides ---
  var origFetch = window.fetch;
  if (typeof origFetch === 'function') {
    window.fetch = function(input, init) {
      var reqUrl = typeof input === 'string' ? input : (input && input.url ? input.url : '');
      var method = (init && init.method) ? init.method.toUpperCase() : 'GET';
      var t0 = performance.now();
      var nextInit = init ? Object.assign({}, init) : {};
      if (state.headerOverrides && Object.keys(state.headerOverrides).length > 0) {
        var hdrs = new Headers(nextInit.headers || (input && input.headers) || {});
        Object.keys(state.headerOverrides).forEach(function(k) {
          if (k && state.headerOverrides[k]) hdrs.set(k, state.headerOverrides[k]);
        });
        nextInit.headers = hdrs;
      }
      return origFetch.call(this, input, nextInit).then(function(res) {
        post('network', {
          kind: 'fetch',
          url: String(reqUrl).slice(0, 500),
          method: method,
          status: res.status,
          durationMs: Math.round(performance.now() - t0),
          mime: res.headers ? (res.headers.get('content-type') || '') : ''
        });
        return res;
      }, function(err) {
        post('network', {
          kind: 'fetch',
          url: String(reqUrl).slice(0, 500),
          method: method,
          status: 0,
          durationMs: Math.round(performance.now() - t0),
          error: String(err && err.message || 'Failed')
        });
        throw err;
      });
    };
  }

  var origXHROpen = XMLHttpRequest.prototype.open;
  var origXHRSend = XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.open = function(method, url) {
    this.__nvMethod = String(method || 'GET').toUpperCase();
    this.__nvUrl = String(url || '');
    return origXHROpen.apply(this, arguments);
  };
  XMLHttpRequest.prototype.send = function() {
    var xhr = this;
    var t0 = performance.now();
    if (state.headerOverrides) {
      Object.keys(state.headerOverrides).forEach(function(k) {
        try { if (k && state.headerOverrides[k]) xhr.setRequestHeader(k, state.headerOverrides[k]); } catch (_) {}
      });
    }
    xhr.addEventListener('loadend', function() {
      post('network', {
        kind: 'xhr',
        url: String(xhr.__nvUrl || '').slice(0, 500),
        method: xhr.__nvMethod || 'GET',
        status: xhr.status,
        durationMs: Math.round(performance.now() - t0),
        mime: xhr.getResponseHeader('content-type') || ''
      });
    });
    return origXHRSend.apply(this, arguments);
  };

  // --- 3. Clipboard Access Control ---
  if (navigator.clipboard && typeof navigator.clipboard.readText === 'function') {
    var origReadText = navigator.clipboard.readText.bind(navigator.clipboard);
    navigator.clipboard.readText = function() {
      if (state.clipboardGuard) {
        post('privacyEvent', { kind: 'clipboardBlocked', detail: 'Blocked silent clipboard.readText()' });
        return Promise.reject(new DOMException('Clipboard read blocked by Nvirya Browser', 'NotAllowedError'));
      }
      return origReadText();
    };
  }

  // --- 4. Notification Blocking ---
  try {
    if ('Notification' in window) {
      Object.defineProperty(Notification, 'permission', { get: function() { return 'denied'; } });
      Notification.requestPermission = function() {
        post('privacyEvent', { kind: 'notificationBlocked', detail: 'Blocked Notification.requestPermission()' });
        return Promise.resolve('denied');
      };
    }
  } catch (_) {}

  // --- 5. Blob URL Download Bridge ---
  document.addEventListener('click', function(ev) {
    if (state.pickerActive) return;
    var a = ev.target && ev.target.closest ? ev.target.closest('a[href^="blob:"]') : null;
    if (!a) return;
    ev.preventDefault();
    var blobUrl = a.href;
    var filename = a.getAttribute('download') || 'download.bin';
    fetch(blobUrl).then(function(r) { return r.blob(); }).then(function(blob) {
      var reader = new FileReader();
      reader.onloadend = function() {
        var result = String(reader.result || '');
        var comma = result.indexOf(',');
        var b64 = comma >= 0 ? result.slice(comma + 1) : result;
        post('blobDownload', { filename: filename, mime: blob.type || 'application/octet-stream', base64: b64 });
      };
      reader.readAsDataURL(blob);
    }).catch(function(err) {
      post('console', { level: 'error', message: 'Blob download failed: ' + err });
    });
  }, true);

  // --- 6. Scroll-Tracking Element Picker ---
  function buildSelector(el) {
    if (!el || el.nodeType !== 1) return '';
    if (el.id) return '#' + CSS.escape(el.id);
    var parts = [];
    var curr = el;
    var steps = 0;
    while (curr && curr.nodeType === 1 && curr !== document.body && steps < 4) {
      var seg = curr.tagName.toLowerCase();
      if (curr.classList && curr.classList.length > 0) {
        var cls = Array.prototype.slice.call(curr.classList, 0, 2)
          .filter(function(c) { return c.indexOf('__nvirya') !== 0; })
          .map(function(c) { return '.' + CSS.escape(c); }).join('');
        seg += cls;
      }
      parts.unshift(seg);
      curr = curr.parentElement;
      steps++;
    }
    return parts.join(' > ');
  }

  function ensurePickerOverlay() {
    if (state.pickerOverlay && state.pickerOverlay.isConnected) return state.pickerOverlay;
    var box = document.createElement('div');
    box.id = '__nvirya_picker_overlay';
    box.style.cssText = 'position:fixed;pointer-events:none;z-index:2147483646;border:2px solid #0A84FF;background:rgba(10,132,255,0.16);border-radius:8px;box-shadow:0 0 0 1px rgba(255,255,255,0.45) inset;display:none;will-change:transform,width,height;';
    var badge = document.createElement('div');
    badge.style.cssText = 'position:absolute;left:0;top:-22px;background:#0A84FF;color:#fff;font:600 10px/16px -apple-system,SF Mono,monospace;padding:2px 6px;border-radius:5px;white-space:nowrap;max-width:220px;overflow:hidden;text-overflow:ellipsis;';
    box.appendChild(badge);
    (document.body || document.documentElement).appendChild(box);
    state.pickerOverlay = box;
    state.pickerLabel = badge;
    return box;
  }

  function syncPickerBoxPosition() {
    if (!state.pickerActive || !state.pickerCurrentNode) return;
    var el = state.pickerCurrentNode;
    var box = ensurePickerOverlay();
    if (!el.isConnected || !el.getBoundingClientRect) {
      box.style.display = 'none';
      return;
    }
    var r = el.getBoundingClientRect();
    if (r.width <= 0 && r.height <= 0) {
      box.style.display = 'none';
      return;
    }
    box.style.display = 'block';
    box.style.left = Math.round(r.left) + 'px';
    box.style.top = Math.round(r.top) + 'px';
    box.style.width = Math.max(4, Math.round(r.width)) + 'px';
    box.style.height = Math.max(4, Math.round(r.height)) + 'px';
    if (state.pickerLabel) {
      var tag = el.tagName ? el.tagName.toLowerCase() : 'el';
      var dim = Math.round(r.width) + '×' + Math.round(r.height);
      state.pickerLabel.textContent = tag + ' · ' + dim;
      state.pickerLabel.style.top = (r.top < 26) ? '4px' : '-22px';
    }
  }

  function schedulePickerSync() {
    if (!state.pickerActive || state.pickerRafId) return;
    state.pickerRafId = requestAnimationFrame(function() {
      state.pickerRafId = 0;
      syncPickerBoxPosition();
    });
  }

  function onPickerTap(ev) {
    if (!state.pickerActive) return;
    ev.preventDefault();
    ev.stopPropagation();
    ev.stopImmediatePropagation();
    var target = ev.target;
    if (!target || target === state.pickerOverlay || target === state.pickerLabel) return;
    state.pickerBaseTarget = target;
    state.pickerCurrentNode = target;
    state.pickerDepth = 0;
    syncPickerBoxPosition();
    post('pickerSelected', {
      selector: buildSelector(target),
      tag: target.tagName || '',
      depth: 0
    });
  }

  // --- 7. Dark Mode Smart CSS ---
  function setDarkMode(enabled) {
    state.darkMode = !!enabled;
    var id = '__nvirya_dark_mode_style';
    var existing = document.getElementById(id);
    if (!enabled) {
      if (existing) existing.remove();
      return;
    }
    if (!existing) {
      var style = document.createElement('style');
      style.id = id;
      style.textContent = [
        'html { filter: invert(0.92) hue-rotate(180deg) !important; background: #111 !important; }',
        'img, video, picture, canvas, svg, iframe, [style*="background-image"] { filter: invert(1) hue-rotate(180deg) !important; }'
      ].join('\n');
      (document.head || document.documentElement).appendChild(style);
    }
  }

  // --- 8. Reader Mode Extractor ---
  function extractReaderArticle() {
    var title = (document.querySelector('h1') && document.querySelector('h1').innerText) || document.title || '';
    var candidates = document.querySelectorAll('article, main, [role="main"], .post-content, .article-body, .entry-content');
    var best = null;
    var bestScore = 0;
    for (var i = 0; i < candidates.length; i++) {
      var len = (candidates[i].innerText || '').trim().length;
      if (len > bestScore) { bestScore = len; best = candidates[i]; }
    }
    var root = best || document.body;
    var blocks = [];
    if (root) {
      var nodes = root.querySelectorAll('h1, h2, h3, p, blockquote, li');
      for (var j = 0; j < nodes.length; j++) {
        var txt = (nodes[j].innerText || '').trim();
        if (txt.length >= 20 || /^H[1-3]$/.test(nodes[j].tagName)) {
          blocks.push({ tag: nodes[j].tagName.toLowerCase(), text: txt });
        }
        if (blocks.length >= 250) break;
      }
    }
    return {
      title: title.trim(),
      byline: (document.querySelector('meta[name="author"]') && document.querySelector('meta[name="author"]').content) || location.hostname,
      url: location.href,
      blocks: blocks
    };
  }

  // --- 9. Public API called from Swift ---
  window.__nvirya = {
    configure: function(cfg) {
      if (!cfg) return;
      if (typeof cfg.darkMode === 'boolean') setDarkMode(cfg.darkMode);
      if (typeof cfg.clipboardGuard === 'boolean') state.clipboardGuard = cfg.clipboardGuard;
      if (typeof cfg.antiFingerprint === 'boolean' && cfg.antiFingerprint && !state.antiFingerprint) {
        state.antiFingerprint = true;
        try {
          Object.defineProperty(navigator, 'hardwareConcurrency', { get: function() { return 4; } });
          Object.defineProperty(navigator, 'deviceMemory', { get: function() { return 4; } });
        } catch (_) {}
      }
      if (cfg.headerOverrides && typeof cfg.headerOverrides === 'object') {
        state.headerOverrides = cfg.headerOverrides;
      }
    },
    injectCSS: function(css, id) {
      var styleId = id || '__nvirya_custom_css';
      var el = document.getElementById(styleId);
      if (!el) {
        el = document.createElement('style');
        el.id = styleId;
        (document.head || document.documentElement).appendChild(el);
      }
      el.textContent = css || '';
    },
    hideSelectors: function(selectors) {
      if (!Array.isArray(selectors) || selectors.length === 0) return;
      var css = selectors.join(', ') + ' { display: none !important; visibility: hidden !important; }';
      window.__nvirya.injectCSS(css, '__nvirya_element_hiding');
      post('adblockStat', { cosmeticHidden: selectors.length });
    },
    startPicker: function() {
      state.pickerActive = true;
      state.pickerBaseTarget = null;
      state.pickerCurrentNode = null;
      state.pickerDepth = 0;
      document.addEventListener('click', onPickerTap, true);
      window.addEventListener('scroll', schedulePickerSync, true);
      window.addEventListener('resize', schedulePickerSync, true);
    },
    stopPicker: function() {
      state.pickerActive = false;
      state.pickerBaseTarget = null;
      state.pickerCurrentNode = null;
      document.removeEventListener('click', onPickerTap, true);
      window.removeEventListener('scroll', schedulePickerSync, true);
      window.removeEventListener('resize', schedulePickerSync, true);
      if (state.pickerOverlay) state.pickerOverlay.style.display = 'none';
    },
    stepPickerDepth: function(delta) {
      if (!state.pickerBaseTarget) return null;
      var nextDepth = Math.max(0, Math.min(8, state.pickerDepth + delta));
      var node = state.pickerBaseTarget;
      for (var i = 0; i < nextDepth && node.parentElement && node.parentElement !== document.body; i++) {
        node = node.parentElement;
      }
      state.pickerDepth = nextDepth;
      state.pickerCurrentNode = node;
      syncPickerBoxPosition();
      return { selector: buildSelector(node), tag: node.tagName || '', depth: nextDepth };
    },
    extractReader: extractReaderArticle,
    getDevToolsSnapshot: function() {
      var ls = {};
      var ss = {};
      try { for (var i = 0; i < localStorage.length && i < 60; i++) { var k = localStorage.key(i); ls[k] = String(localStorage.getItem(k)).slice(0, 200); } } catch (_) {}
      try { for (var j = 0; j < sessionStorage.length && j < 60; j++) { var sk = sessionStorage.key(j); ss[sk] = String(sessionStorage.getItem(sk)).slice(0, 200); } } catch (_) {}
      var nav = (performance.getEntriesByType && performance.getEntriesByType('navigation')[0]) || null;
      var paints = (performance.getEntriesByType && performance.getEntriesByType('paint')) || [];
      var fcp = 0;
      paints.forEach(function(p) { if (p.name === 'first-contentful-paint') fcp = Math.round(p.startTime); });
      var resources = (performance.getEntriesByType && performance.getEntriesByType('resource')) || [];
      var media = [];
      document.querySelectorAll('video, audio').forEach(function(m, idx) {
        media.push({
          index: idx,
          tag: m.tagName.toLowerCase(),
          src: m.currentSrc || m.src || '',
          paused: !!m.paused,
          muted: !!m.muted,
          duration: isFinite(m.duration) ? m.duration : 0,
          currentTime: isFinite(m.currentTime) ? m.currentTime : 0,
          playbackRate: m.playbackRate || 1
        });
      });
      var imgs = [];
      document.querySelectorAll('img').forEach(function(im) {
        if (im.currentSrc && imgs.length < 40) imgs.push({ src: im.currentSrc, alt: im.alt || '', w: im.naturalWidth, h: im.naturalHeight });
      });
      return {
        viewport: { width: window.innerWidth, height: window.innerHeight, dpr: window.devicePixelRatio || 1, scrollHeight: document.documentElement.scrollHeight },
        localStorage: ls,
        sessionStorage: ss,
        performance: {
          domInteractiveMs: nav ? Math.round(nav.domInteractive) : 0,
          loadEventMs: nav ? Math.round(nav.loadEventEnd) : 0,
          ttfbMs: nav ? Math.round(nav.responseStart) : 0,
          fcpMs: fcp,
          resourceCount: resources.length
        },
        resources: resources.slice(0, 50).map(function(r) {
          return { name: r.name, initiator: r.initiatorType, durationMs: Math.round(r.duration), size: r.transferSize || 0 };
        }),
        media: media,
        images: imgs,
        selection: (window.getSelection && window.getSelection().toString()) || ''
      };
    },
    controlMedia: function(index, action, value) {
      var list = document.querySelectorAll('video, audio');
      var m = list[index];
      if (!m) return false;
      if (action === 'toggle') { if (m.paused) m.play().catch(function(){}); else m.pause(); }
      else if (action === 'mute') { m.muted = !m.muted; }
      else if (action === 'rate') { m.playbackRate = Number(value) || 1; }
      else if (action === 'pip' && m.requestPictureInPicture) { m.requestPictureInPicture().catch(function(){}); }
      return true;
    },
    toggleEruda: function(show) {
      if (window.eruda) {
        if (show) window.eruda.show(); else window.eruda.hide();
        return 'ready';
      }
      if (!show) return 'hidden';
      var s = document.createElement('script');
      s.src = 'https://cdn.jsdelivr.net/npm/eruda';
      s.onload = function() {
        try { window.eruda.init(); window.eruda.show(); } catch (_) {}
      };
      (document.head || document.documentElement).appendChild(s);
      return 'loading';
    }
  };

  // --- 10. AdGuard Telemetry Bridge (Feeds Real Stats to Nvirya Shield) ---
  var reportedHiddenNodes = new WeakSet();
  var adUrlPattern = /(?:doubleclick\.net|googlesyndication\.com|googleadservices\.com|adservice\.google|googletagmanager\.com|google-analytics\.com|connect\.facebook\.net|pixel\.facebook\.com|amazon-adsystem\.com|adnxs\.com|taboola\.com|outbrain\.com|criteo\.|pubmatic\.com|rubiconproject\.com|openx\.net|popads\.net|popcash\.net|propellerads\.com|exoclick\.com|mgid\.com|hotjar\.com|clarity\.ms|scorecardresearch\.com|quantserve\.com|adsterra|monetag)/i;

  function scanHiddenAdNodes() {
    try {
      var nodes = document.querySelectorAll('[data-nvirya-hidden], ins.adsbygoogle, [id^="google_ads_iframe"]');
      var newlyCounted = 0;
      for (var i = 0; i < nodes.length; i++) {
        if (!reportedHiddenNodes.has(nodes[i])) {
          reportedHiddenNodes.add(nodes[i]);
          newlyCounted++;
        }
      }
      if (newlyCounted > 0) {
        post('adblockStat', { cosmeticHidden: newlyCounted });
      }
    } catch (_) {}
  }

  // Also observe blocked third-party ad/tracker resources via PerformanceObserver
  try {
    if (typeof PerformanceObserver === 'function') {
      var seenRes = new Set();
      var po = new PerformanceObserver(function(list) {
        var entries = list.getEntries();
        for (var i = 0; i < entries.length; i++) {
          var name = String(entries[i].name || '');
          if (name && !seenRes.has(name) && adUrlPattern.test(name)) {
            seenRes.add(name);
            if (entries[i].transferSize === 0 && entries[i].decodedBodySize === 0) {
              post('adblockNetwork', { target: name.slice(0, 180), reason: 'Content Rule / AdGuard' });
            }
          }
        }
      });
      po.observe({ type: 'resource', buffered: true });
    }
  } catch (_) {}

  window.addEventListener('DOMContentLoaded', function() { setTimeout(scanHiddenAdNodes, 600); });
  window.addEventListener('load', function() { setTimeout(scanHiddenAdNodes, 1200); });
  setTimeout(scanHiddenAdNodes, 2500);

  // --- 10. Realtime Theme & Safe-Zone Color Change Observer (Top Frame Only) ---
  if (window === window.top) {
    var __nvThemeTimer = 0;
    function __nvNotifyThemeChange(delayMs) {
      if (__nvThemeTimer) clearTimeout(__nvThemeTimer);
      __nvThemeTimer = setTimeout(function() {
        __nvThemeTimer = 0;
        post('themeColorMaybeChanged', {});
      }, delayMs || 180);
    }
    function __nvInstallThemeObserver() {
      try {
        var obs = new MutationObserver(function() { __nvNotifyThemeChange(160); });
        if (document.documentElement) {
          obs.observe(document.documentElement, { attributes: true, attributeFilter: ['class', 'style', 'data-theme', 'data-color-scheme', 'data-mode', 'theme'] });
        }
        if (document.body) {
          obs.observe(document.body, { attributes: true, attributeFilter: ['class', 'style', 'data-theme', 'data-color-scheme', 'data-mode'] });
        }
        var head = document.head;
        if (head) {
          var metaObs = new MutationObserver(function(muts) {
            for (var i = 0; i < muts.length; i++) {
              var m = muts[i];
              if (m.target && m.target.nodeName === 'META') { __nvNotifyThemeChange(120); return; }
              if (m.addedNodes) {
                for (var j = 0; j < m.addedNodes.length; j++) {
                  if (m.addedNodes[j].nodeName === 'META') { __nvNotifyThemeChange(120); return; }
                }
              }
            }
          });
          metaObs.observe(head, { childList: true, subtree: true, attributes: true, attributeFilter: ['content'] });
        }
      } catch (_) {}
    }
    if (document.readyState === 'loading') {
      document.addEventListener('DOMContentLoaded', __nvInstallThemeObserver, { once: true });
    } else {
      __nvInstallThemeObserver();
    }
    window.addEventListener('popstate', function() { __nvNotifyThemeChange(220); });
    window.addEventListener('hashchange', function() { __nvNotifyThemeChange(220); });
    document.addEventListener('click', function() { __nvNotifyThemeChange(280); }, true);
  }

})();
