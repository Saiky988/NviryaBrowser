// Nvirya Browser — Native WKWebView JavaScript Bridge
// Handles DevTools (Console, Network, DOM, CSS, Storage, Performance),
// Element Picker, Reader Mode, Dark Mode, Blob Downloads, Media Detection,
// Anti-Fingerprinting, Clipboard Guard, Header Overrides, and Quick Translate.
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

  // Runtime state configurable from Swift
  var state = {
    adblockEnabled: true,
    darkMode: false,
    antiFingerprint: false,
    clipboardGuard: true,
    headerOverrides: {},
    pickerActive: false,
    pickerTarget: null,
    pickerDepth: 0,
    pickerOverlay: null
  };

  // --- 1. Console Capture (DevTools #42) ---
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
        if (typeof a === 'object' && a !== null) {
          out.push(JSON.stringify(a).slice(0, 600));
        } else {
          out.push(String(a).slice(0, 600));
        }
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

  // --- 2. JS-Observed Network Monitor (#46) + Request Header Overrides (#128) ---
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

  // --- 3. Clipboard Access Control (#73) ---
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

  // --- 4. Notification Blocking (#66) ---
  try {
    if ('Notification' in window) {
      Object.defineProperty(Notification, 'permission', { get: function() { return 'denied'; } });
      Notification.requestPermission = function() {
        post('privacyEvent', { kind: 'notificationBlocked', detail: 'Blocked Notification.requestPermission()' });
        return Promise.resolve('denied');
      };
    }
  } catch (_) {}

  // --- 5. Blob URL Download Bridge (#85) ---
  document.addEventListener('click', function(ev) {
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

  // --- 6. Element Picker (#26, #27) ---
  function buildSelector(el) {
    if (!el || el.nodeType !== 1) return '';
    if (el.id) return '#' + CSS.escape(el.id);
    var parts = [];
    var curr = el;
    var steps = 0;
    while (curr && curr.nodeType === 1 && steps < 4) {
      var seg = curr.tagName.toLowerCase();
      if (curr.classList && curr.classList.length > 0) {
        var cls = Array.prototype.slice.call(curr.classList, 0, 2).map(function(c) { return '.' + CSS.escape(c); }).join('');
        seg += cls;
      }
      parts.unshift(seg);
      curr = curr.parentElement;
      steps++;
    }
    return parts.join(' > ');
  }

  function ensurePickerOverlay() {
    if (state.pickerOverlay) return state.pickerOverlay;
    var box = document.createElement('div');
    box.id = '__nvirya_picker_overlay';
    box.style.cssText = 'position:fixed;pointer-events:none;z-index:2147483646;border:2px solid #0A84FF;background:rgba(10,132,255,0.18);border-radius:6px;transition:all 120ms ease;display:none;';
    (document.body || document.documentElement).appendChild(box);
    state.pickerOverlay = box;
    return box;
  }

  function highlightElement(el) {
    var box = ensurePickerOverlay();
    if (!el || !el.getBoundingClientRect) { box.style.display = 'none'; return; }
    var r = el.getBoundingClientRect();
    box.style.display = 'block';
    box.style.left = r.left + 'px';
    box.style.top = r.top + 'px';
    box.style.width = Math.max(4, r.width) + 'px';
    box.style.height = Math.max(4, r.height) + 'px';
  }

  function onPickerTap(ev) {
    if (!state.pickerActive) return;
    ev.preventDefault();
    ev.stopPropagation();
    state.pickerTarget = ev.target;
    state.pickerDepth = 0;
    highlightElement(ev.target);
    post('pickerSelected', {
      selector: buildSelector(ev.target),
      tag: ev.target.tagName || '',
      depth: 0
    });
  }

  // --- 7. Dark Mode Smart CSS (#93) ---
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

  // --- 8. Reader Mode Extractor (#86) ---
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

  // --- 9. Public API called from Swift via evaluateJavaScript ---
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
      document.addEventListener('click', onPickerTap, true);
    },
    stopPicker: function() {
      state.pickerActive = false;
      document.removeEventListener('click', onPickerTap, true);
      if (state.pickerOverlay) state.pickerOverlay.style.display = 'none';
    },
    stepPickerDepth: function(delta) {
      if (!state.pickerTarget) return null;
      var target = state.pickerTarget;
      var nextDepth = Math.max(0, Math.min(8, state.pickerDepth + delta));
      var node = target;
      for (var i = 0; i < nextDepth && node.parentElement && node.parentElement !== document.body; i++) {
        node = node.parentElement;
      }
      state.pickerDepth = nextDepth;
      highlightElement(node);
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
})();
