import SwiftUI
import WebKit
import UIKit
import AVFoundation
import MediaPlayer

/// Manages pooled WKWebView instances per tab, JS bridge messages, DevTools streams,
/// live thumbnails, Element Picker, Reader Mode, Screenshots, and WebArchive exports.
@MainActor
final class WebViewManager: NSObject, ObservableObject {
    weak var appState: AppState?

    // Per-tab WebViews & Live Thumbnails (#3)
    private var webViews: [UUID: WKWebView] = [:]
    private var tabThemeColors: [UUID: UIColor] = [:]
    private var tabBottomThemeColors: [UUID: UIColor] = [:]
    @Published var thumbnails: [UUID: UIImage] = [:]
    @Published var activePageThemeColor: UIColor? = nil
    @Published var activePageIsDark: Bool? = nil
    @Published var activePageBottomColor: UIColor? = nil
    @Published var activePageBottomIsDark: Bool? = nil

    // Lazy Background Audio Session Tracking (never hijacks external audio until web media plays!)
    @Published var hasActiveWebMediaPlayback: Bool = false
    @Published var sleepTimerEndsAt: Date? = nil
    private var playingMediaTabIDs: Set<UUID> = []
    private var audioSessionActivatedForMedia: Bool = false
    private var sleepTimerTask: Task<Void, Never>? = nil

    // Active WebView Reactive State
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var isLoading: Bool = false
    @Published var estimatedProgress: Double = 0
    @Published var currentTLS: TLSInfo = TLSInfo()
    @Published var isToolbarHiddenByScroll: Bool = false

    // Safe Browsing & Pop-up Alerts (#29, #71)
    @Published var safeBrowsingWarning: (tabID: UUID, url: URL, reason: String)?
    @Published var blockedPopupCount: Int = 0

    // Element Picker (#26)
    @Published var isElementPickerActive: Bool = false
    @Published var pickerSelectedSelector: String = ""
    @Published var pickerDepth: Int = 0

    // DevTools Live Buffers (#41–#60, #129)
    @Published var consoleLogs: [ConsoleLogEntry] = []
    @Published var networkLogs: [NetworkLogEntry] = []
    @Published var isErudaVisible: Bool = false
    @Published var viewportMetrics = ViewportMetrics()
    @Published var performanceMetrics = PagePerformanceMetrics()
    @Published var localStorageDump: [String: String] = [:]
    @Published var sessionStorageDump: [String: String] = [:]
    @Published var resourceEntries: [(name: String, initiator: String, durationMs: Int, size: Int)] = []
    @Published var detectedMedia: [MediaItemInfo] = []
    @Published var detectedImages: [PageImageInfo] = []
    @Published var currentReaderArticle: ReaderArticle?

    private var lastScrollOffsetY: CGFloat = 0
    private var lastThemeSampleTime: TimeInterval = 0
    private var observations: [UUID: [NSKeyValueObservation]] = [:]

    private lazy var bridgeScriptSource: String = {
        guard let url = Bundle.main.url(forResource: "nvirya_bridge", withExtension: "js"),
              let txt = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return txt
    }()

    private var adGuardLiteSource: String {
        if let appState {
            return appState.adGuardUpdater.currentSource()
        }
        guard let url = Bundle.main.url(forResource: "nvirya_adguard_lite", withExtension: "js"),
              let txt = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return txt
    }

    private static let gmStoreDefaultsKey = "com.nvirya.browser.adguard.gmstore.v1"

    private func loadPersistedGMStoreJSON() -> String {
        let dict = UserDefaults.standard.dictionary(forKey: Self.gmStoreDefaultsKey) ?? [:]
        guard let data = try? JSONSerialization.data(withJSONObject: dict),
              let str = String(data: data, encoding: .utf8) else { return "{}" }
        return str
    }

    private func saveGMValue(key: String, value: Any?) {
        var dict = UserDefaults.standard.dictionary(forKey: Self.gmStoreDefaultsKey) ?? [:]
        if let value, JSONSerialization.isValidJSONObject([value]) {
            dict[key] = value
        } else if value == nil {
            dict.removeValue(forKey: key)
        }
        UserDefaults.standard.set(dict, forKey: Self.gmStoreDefaultsKey)
    }

    /// Full native Userscript GM_* runtime injected BEFORE `nvirya_adguard_lite.js` (v2.1.0)
    /// so `unsafeWindow`, `GM_addStyle`, cross-domain `GM_getValue`/`GM_setValue`/`GM_deleteValue`,
    /// and CORS-free native `GM_xmlhttpRequest` run at 100% full power in every frame.
    private func buildAdGuardGMShimScript() -> String {
        let initialStoreJSON = loadPersistedGMStoreJSON()
        return #"""
        (function() {
            if (window.__nviryaGMRuntimeReady) return;
            window.__nviryaGMRuntimeReady = true;
            window.unsafeWindow = window;
            var __memStore = \#(initialStoreJSON);
            var __xhrCallbacks = {};
            var __xhrSeq = 1;

            function __postGM(type, payload) {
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

            window.GM_addStyle = function(css) {
                try {
                    var el = document.createElement('style');
                    el.setAttribute('data-nvirya-gm-style', '1');
                    el.textContent = String(css || '');
                    var root = document.head || document.documentElement;
                    if (root) root.appendChild(el);
                    else document.addEventListener('DOMContentLoaded', function() { (document.head || document.documentElement).appendChild(el); }, { once: true });
                    return el;
                } catch (_) { return null; }
            };

            window.GM_getValue = function(k, defVal) {
                if (Object.prototype.hasOwnProperty.call(__memStore, k)) return __memStore[k];
                return defVal;
            };

            window.GM_setValue = function(k, v) {
                __memStore[k] = v;
                __postGM('gmStorageSet', { key: String(k), value: v });
            };

            window.GM_deleteValue = function(k) {
                delete __memStore[k];
                __postGM('gmStorageDel', { key: String(k) });
            };

            window.GM_registerMenuCommand = function(name, fn) {
                return name;
            };
            window.GM = window.GM || {
                registerMenuCommand: function(name, fn) { return Promise.resolve(name); },
                getValue: function(k, d) { return Promise.resolve(window.GM_getValue(k, d)); },
                setValue: function(k, v) { window.GM_setValue(k, v); return Promise.resolve(); },
                deleteValue: function(k) { window.GM_deleteValue(k); return Promise.resolve(); }
            };

            window.__nviryaGMXhrResolve = function(id, ok, status, text, finalUrl) {
                var cb = __xhrCallbacks[id];
                if (!cb) return;
                delete __xhrCallbacks[id];
                try {
                    if (ok && typeof cb.onload === 'function') {
                        cb.onload({ status: status || 200, statusText: 'OK', responseText: String(text || ''), response: String(text || ''), finalUrl: String(finalUrl || cb.url || '') });
                    } else if (!ok && typeof cb.onerror === 'function') {
                        cb.onerror({ status: status || 0, error: String(text || 'Network error') });
                    }
                } catch (_) {}
            };

            window.GM_xmlhttpRequest = function(opts) {
                if (!opts || !opts.url) return;
                var id = __xhrSeq++;
                __xhrCallbacks[id] = opts;
                __postGM('gmXhr', {
                    id: id,
                    method: String(opts.method || 'GET').toUpperCase(),
                    url: String(opts.url),
                    headers: opts.headers || {},
                    timeout: Number(opts.timeout || 10000)
                });
                return { abort: function() { delete __xhrCallbacks[id]; } };
            };
        })();
        """#
    }

    /// Keeps YouTube / web audio and countdown timers alive even when exiting the app or locking the screen.
    /// Tracks playing HTML5 `<video>` / `<audio>` elements and provides `__nviryaResumeBackgroundMedia()`
    /// to counter WebKit's automatic background video pause on iOS.
    private static let backgroundKeepAliveScript: String = #"""
    (function() {
        if (window.__nviryaKeepAliveInstalled) return;
        window.__nviryaKeepAliveInstalled = true;
        window.__nviryaKeepAlive = true;
        window.__nviryaWasPlaying = false;
        try {
            var origHiddenDesc = Object.getOwnPropertyDescriptor(Document.prototype, 'hidden');
            var origVisDesc = Object.getOwnPropertyDescriptor(Document.prototype, 'visibilityState');
            Object.defineProperty(document, 'hidden', {
                configurable: true,
                get: function() { return window.__nviryaKeepAlive ? false : (origHiddenDesc && origHiddenDesc.get ? origHiddenDesc.get.call(document) : false); }
            });
            Object.defineProperty(document, 'visibilityState', {
                configurable: true,
                get: function() { return window.__nviryaKeepAlive ? 'visible' : (origVisDesc && origVisDesc.get ? origVisDesc.get.call(document) : 'visible'); }
            });
            Object.defineProperty(document, 'webkitHidden', {
                configurable: true,
                get: function() { return window.__nviryaKeepAlive ? false : document.hidden; }
            });
            Object.defineProperty(document, 'webkitVisibilityState', {
                configurable: true,
                get: function() { return window.__nviryaKeepAlive ? 'visible' : document.visibilityState; }
            });
        } catch (e) {}

        var blockWhenKeepAlive = function(e) {
            if (window.__nviryaKeepAlive) {
                e.stopImmediatePropagation();
            }
        };
        document.addEventListener('visibilitychange', blockWhenKeepAlive, true);
        document.addEventListener('webkitvisibilitychange', blockWhenKeepAlive, true);
        window.addEventListener('blur', blockWhenKeepAlive, true);
        window.addEventListener('pagehide', blockWhenKeepAlive, true);

        function notifyMediaState(isPlaying) {
            try {
                if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.nviryaBridge) {
                    window.webkit.messageHandlers.nviryaBridge.postMessage({
                        type: 'mediaPlaybackState',
                        payload: { playing: !!isPlaying, title: String(document.title || '') },
                        url: String(location.href || ''),
                        ts: Date.now()
                    });
                }
            } catch (_) {}
        }

        function hasAnyAudiblePlayingMedia() {
            var nodes = document.querySelectorAll('video, audio');
            for (var i = 0; i < nodes.length; i++) {
                var m = nodes[i];
                if (!m.paused && !m.ended && !m.muted && m.volume > 0) return true;
            }
            return false;
        }

        document.addEventListener('play', function(e) {
            if (e.target && (e.target.tagName === 'VIDEO' || e.target.tagName === 'AUDIO')) {
                window.__nviryaLastMedia = e.target;
                window.__nviryaWasPlaying = true;
                e.target.setAttribute('data-nvirya-playing', '1');
                if (!e.target.muted && e.target.volume > 0) {
                    notifyMediaState(true);
                }
            }
        }, true);

        document.addEventListener('volumechange', function(e) {
            if (e.target && (e.target.tagName === 'VIDEO' || e.target.tagName === 'AUDIO')) {
                if (!e.target.paused && !e.target.ended && !e.target.muted && e.target.volume > 0) {
                    notifyMediaState(true);
                } else if (!hasAnyAudiblePlayingMedia()) {
                    notifyMediaState(false);
                }
            }
        }, true);

        var onMediaStopped = function(e) {
            if (e.target && (e.target.tagName === 'VIDEO' || e.target.tagName === 'AUDIO')) {
                if (!window.__nviryaBackgrounding) {
                    window.__nviryaWasPlaying = false;
                    e.target.removeAttribute('data-nvirya-playing');
                    setTimeout(function() {
                        if (!hasAnyAudiblePlayingMedia()) notifyMediaState(false);
                    }, 120);
                }
            }
        };
        document.addEventListener('pause', onMediaStopped, true);
        document.addEventListener('ended', onMediaStopped, true);

        window.__nviryaResumeBackgroundMedia = function() {
            if (!window.__nviryaKeepAlive) return false;
            window.__nviryaBackgrounding = true;
            var resumed = false;
            try {
                var nodes = document.querySelectorAll('video, audio');
                for (var i = 0; i < nodes.length; i++) {
                    var m = nodes[i];
                    if (m.getAttribute('data-nvirya-playing') === '1' || (window.__nviryaWasPlaying && m === window.__nviryaLastMedia)) {
                        if (m.paused && !m.ended) {
                            var p = m.play();
                            if (p && p.catch) p.catch(function(){});
                        }
                        resumed = true;
                    }
                }
            } catch (e) {}
            setTimeout(function() { window.__nviryaBackgrounding = false; }, 1200);
            return resumed;
        };

        window.__nviryaControlMedia = function(cmd) {
            var m = window.__nviryaLastMedia || document.querySelector('video, audio');
            if (!m) return;
            if (cmd === 'play') { m.setAttribute('data-nvirya-playing', '1'); window.__nviryaWasPlaying = true; var p = m.play(); if (p && p.catch) p.catch(function(){}); }
            else if (cmd === 'pause') { window.__nviryaWasPlaying = false; m.removeAttribute('data-nvirya-playing'); m.pause(); }
            else if (cmd === 'toggle') { if (m.paused) { window.__nviryaControlMedia('play'); } else { window.__nviryaControlMedia('pause'); } }
            else if (cmd === 'next') { var btn = document.querySelector('.ytp-next-button, button[aria-label*="Next"], button[aria-label*="Tiếp"]'); if (btn) btn.click(); else m.currentTime = Math.min(m.duration || m.currentTime + 15, m.currentTime + 15); }
            else if (cmd === 'prev') { m.currentTime = Math.max(0, m.currentTime - 15); }
        };
    })();
    """#

    private var remoteCommandsRegistered: Bool = false

    /// Passive configuration: NEVER activates `.playback` or hijacks Spotify/Apple Music on launch.
    /// Audio session is only activated lazily when a tab actually begins playing audible web media.
    func configureAudioSessionForBackground(enabled: Bool) {
        if !enabled {
            deactivatePlaybackAudioSessionIfNeeded()
        } else if !audioSessionActivatedForMedia {
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        }
        for wv in webViews.values {
            wv.evaluateJavaScript("window.__nviryaKeepAlive = \(enabled ? "true" : "false");", completionHandler: nil)
        }
    }

    private func activatePlaybackAudioSessionIfNeeded() {
        guard appState?.settings.backgroundKeepAliveEnabled == true else { return }
        guard !audioSessionActivatedForMedia else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
            audioSessionActivatedForMedia = true
            registerRemoteMediaCommandsIfNeeded()
        } catch {}
    }

    private func deactivatePlaybackAudioSessionIfNeeded() {
        guard audioSessionActivatedForMedia else { return }
        audioSessionActivatedForMedia = false
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
    }

    private func registerRemoteMediaCommandsIfNeeded() {
        guard !remoteCommandsRegistered else { return }
        remoteCommandsRegistered = true
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.togglePlayPauseCommand.isEnabled = true
        center.nextTrackCommand.isEnabled = true
        center.previousTrackCommand.isEnabled = true

        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.dispatchMediaCommand("play") }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.dispatchMediaCommand("pause") }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.dispatchMediaCommand("toggle") }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.dispatchMediaCommand("next") }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.dispatchMediaCommand("prev") }
            return .success
        }
    }

    private func dispatchMediaCommand(_ cmd: String) {
        for wv in webViews.values {
            wv.evaluateJavaScript("window.__nviryaControlMedia && window.__nviryaControlMedia('\(cmd)');", completionHandler: nil)
        }
    }

    // MARK: - Media Sleep Timer & Tab Sleeping (Memory Saver)

    func setSleepTimer(minutes: Int) {
        sleepTimerTask?.cancel()
        sleepTimerTask = nil
        guard minutes > 0 else {
            sleepTimerEndsAt = nil
            return
        }
        sleepTimerEndsAt = Date().addingTimeInterval(TimeInterval(minutes * 60))
        sleepTimerTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(minutes * 60) * 1_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self?.dispatchMediaCommand("pause")
                self?.sleepTimerEndsAt = nil
                self?.appState?.showToast(L10n.t("sleep_timer_off", lang: self?.appState?.settings.language ?? .system))
            }
        }
    }

    func sleepIdleWebViewsIfNeeded() {
        guard let appState else { return }
        let timeoutMins = appState.settings.tabSleepTimeoutMinutes
        guard timeoutMins > 0 else { return }
        let cutoff = Date().addingTimeInterval(-TimeInterval(timeoutMins * 60))
        var protected: Set<UUID> = []
        if let activeID = appState.activeTabID { protected.insert(activeID) }
        if let secID = appState.secondaryTabID, appState.isSplitViewEnabled { protected.insert(secID) }
        protected.formUnion(appState.floatingTabIDs)
        protected.formUnion(playingMediaTabIDs)
        for tab in appState.tabs where tab.isPinned { protected.insert(tab.id) }

        let candidates = Array(webViews.keys).filter { id in
            guard !protected.contains(id) else { return false }
            guard let tab = appState.tabs.first(where: { $0.id == id }) else { return true }
            return tab.lastAccessed < cutoff
        }
        for id in candidates {
            removeWebView(for: id)
        }
    }

    func checkAndApplyAdGuardOTA(force: Bool = false) async -> Bool {
        guard let appState else { return false }
        let updated = await appState.adGuardUpdater.checkForUpdates(force: force)
        if updated {
            syncUserscriptsToOpenTabs()
        }
        return updated
    }

    /// Called when the app transitions to `.background` (swipe home or lock screen).
    /// Keeps AVAudioSession active, updates Lock Screen Now Playing info, and auto-resumes
    /// any playing HTML5 video/audio that iOS WebKit tries to pause on background entry.
    func handleAppDidEnterBackground() {
        guard appState?.settings.backgroundKeepAliveEnabled == true,
              hasActiveWebMediaPlayback else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true)
        registerRemoteMediaCommandsIfNeeded()

        if let active = appState?.activeTab, !active.isStartPage {
            var info: [String: Any] = [
                MPMediaItemPropertyTitle: active.title.isEmpty ? active.host : active.title,
                MPMediaItemPropertyArtist: active.host.isEmpty ? "Nvirya Browser" : active.host,
                MPNowPlayingInfoPropertyPlaybackRate: 1.0
            ]
            MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        }

        var bgTaskID: UIBackgroundTaskIdentifier = .invalid
        bgTaskID = UIApplication.shared.beginBackgroundTask(withName: "NviryaBackgroundMediaResume") {
            UIApplication.shared.endBackgroundTask(bgTaskID)
            bgTaskID = .invalid
        }

        let resumeAll: () -> Void = { [weak self] in
            guard let self else { return }
            for wv in self.webViews.values {
                wv.evaluateJavaScript("window.__nviryaResumeBackgroundMedia && window.__nviryaResumeBackgroundMedia();", completionHandler: nil)
            }
        }
        resumeAll()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { resumeAll() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            resumeAll()
            if bgTaskID != .invalid {
                UIApplication.shared.endBackgroundTask(bgTaskID)
                bgTaskID = .invalid
            }
        }
    }

    func webView(for tab: BrowserTab) -> WKWebView {
        if let existing = webViews[tab.id] {
            return existing
        }
        let config = WKWebViewConfiguration()
        config.websiteDataStore = tab.isPrivate ? .nonPersistent() : .default()
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true // PiP (#96)
        config.mediaTypesRequiringUserActionForPlayback = []

        let ucc = WKUserContentController()
        // Use weak proxy to avoid retain cycle
        ucc.add(WeakScriptMessageHandler(delegate: self), name: "nviryaBridge")

        // 1. Inject Full GM_* Runtime + Nvirya AdGuard Lite v2.1.0 FIRST at document-start
        // so its mainWorldShield hooks pristine native window.open/fetch/XHR before anything else!
        if let appState, appState.settings.adBlockEnabled, !adGuardLiteSource.isEmpty {
            ucc.addUserScript(WKUserScript(source: buildAdGuardGMShimScript(), injectionTime: .atDocumentStart, forMainFrameOnly: false))
            ucc.addUserScript(WKUserScript(source: adGuardLiteSource, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        }
        if !bridgeScriptSource.isEmpty {
            ucc.addUserScript(WKUserScript(source: bridgeScriptSource, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        }
        let keepAliveFlag = (appState?.settings.backgroundKeepAliveEnabled ?? true) ? "true" : "false"
        ucc.addUserScript(WKUserScript(
            source: Self.backgroundKeepAliveScript + "\nwindow.__nviryaKeepAlive = \(keepAliveFlag);",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        ))
        if let appState, appState.settings.adBlockEnabled {
            for ruleList in appState.adBlock.compiledRuleLists {
                ucc.add(ruleList)
            }
        }

        // Inject enabled Userscripts with @match filtering + GM_* compatibility shim (#120)
        if let scripts = appState?.userscripts {
            for script in scripts where script.isEnabled {
                let time: WKUserScriptInjectionTime = script.runAtDocumentStart ? .atDocumentStart : .atDocumentEnd
                let wrapped = Self.wrapUserscript(script)
                ucc.addUserScript(WKUserScript(source: wrapped, injectionTime: time, forMainFrameOnly: true))
            }
        }

        config.userContentController = ucc

        let wv = WKWebView(frame: .zero, configuration: config)
        wv.navigationDelegate = self
        wv.uiDelegate = self
        wv.allowsBackForwardNavigationGestures = true // Navigation Gestures (#20)
        wv.scrollView.delegate = self
        wv.isOpaque = false
        wv.backgroundColor = .clear
        wv.scrollView.backgroundColor = .clear
        wv.scrollView.contentInsetAdjustmentBehavior = .never
        if appState?.settings.isDesktopWindowMode == true {
            wv.customUserAgent = DevicePreset.macSafari.userAgent
            wv.pageZoom = 1.0
        } else if let ua = tab.devicePreset.userAgent {
            wv.customUserAgent = ua
        }

        webViews[tab.id] = wv
        observeWebView(wv, tabID: tab.id)

        if let url = tab.url {
            wv.load(URLRequest(url: url))
        }
        return wv
    }

    func removeWebView(for tabID: UUID) {
        observations[tabID]?.forEach { $0.invalidate() }
        observations.removeValue(forKey: tabID)
        if let wv = webViews.removeValue(forKey: tabID) {
            wv.stopLoading()
            wv.navigationDelegate = nil
            wv.uiDelegate = nil
            wv.scrollView.delegate = nil
            wv.configuration.userContentController.removeScriptMessageHandler(forName: "nviryaBridge")
            wv.removeFromSuperview()
        }
        thumbnails.removeValue(forKey: tabID)
        tabThemeColors.removeValue(forKey: tabID)
        tabBottomThemeColors.removeValue(forKey: tabID)
        if playingMediaTabIDs.remove(tabID) != nil {
            hasActiveWebMediaPlayback = !playingMediaTabIDs.isEmpty
            if !hasActiveWebMediaPlayback {
                deactivatePlaybackAudioSessionIfNeeded()
            }
        }
    }

    /// Re-applies all enabled userscripts to currently open WebViews without requiring app restart.
    func syncUserscriptsToOpenTabs() {
        guard let appState else { return }
        for wv in webViews.values {
            let ucc = wv.configuration.userContentController
            ucc.removeAllUserScripts()
            if appState.settings.adBlockEnabled, !adGuardLiteSource.isEmpty {
                ucc.addUserScript(WKUserScript(source: buildAdGuardGMShimScript(), injectionTime: .atDocumentStart, forMainFrameOnly: false))
                ucc.addUserScript(WKUserScript(source: adGuardLiteSource, injectionTime: .atDocumentStart, forMainFrameOnly: false))
            }
            if !bridgeScriptSource.isEmpty {
                ucc.addUserScript(WKUserScript(source: bridgeScriptSource, injectionTime: .atDocumentStart, forMainFrameOnly: false))
            }
            let keepAliveFlag = appState.settings.backgroundKeepAliveEnabled ? "true" : "false"
            ucc.addUserScript(WKUserScript(
                source: Self.backgroundKeepAliveScript + "\nwindow.__nviryaKeepAlive = \(keepAliveFlag);",
                injectionTime: .atDocumentStart,
                forMainFrameOnly: false
            ))
            for script in appState.userscripts where script.isEnabled {
                let time: WKUserScriptInjectionTime = script.runAtDocumentStart ? .atDocumentStart : .atDocumentEnd
                ucc.addUserScript(WKUserScript(source: Self.wrapUserscript(script), injectionTime: time, forMainFrameOnly: true))
            }
        }
    }

    /// Wraps a user-installed script with `@match` URL pattern filtering and a `GM_*` compatibility shim
    /// so real GreasyFork / Tampermonkey / Stay userscripts work smoothly inside WKWebView.
    static func wrapUserscript(_ script: UserscriptItem) -> String {
        let escapedPattern = (try? String(data: JSONSerialization.data(withJSONObject: [script.matchPattern]), encoding: .utf8)) ?? "[\"*\"]"
        let escapedName = (try? String(data: JSONSerialization.data(withJSONObject: [script.name]), encoding: .utf8)) ?? "[\"Userscript\"]"
        return #"""
        (function() {
            var __nvPatterns = (\#(escapedPattern)[0] || '*').split(/[,\n]+/).map(function(s){ return s.trim(); }).filter(Boolean);
            var __nvHref = String(location.href || '');
            var __nvHost = String(location.hostname || '').toLowerCase();
            function __nvMatchOne(pat) {
                if (!pat || pat === '*' || pat === '*://*/*' || pat === '<all_urls>') return true;
                if (pat.indexOf('://') === -1 && pat.indexOf('/') === -1) {
                    var clean = pat.replace(/^\*\.?/, '').toLowerCase();
                    return __nvHost === clean || __nvHost.endsWith('.' + clean);
                }
                try {
                    var rx = '^' + pat.replace(/[.+?^${}()|[\]\\]/g, '\\$&').replace(/\*/g, '.*') + '$';
                    return new RegExp(rx, 'i').test(__nvHref);
                } catch (_) { return false; }
            }
            var __nvMatched = __nvPatterns.length === 0 || __nvPatterns.some(__nvMatchOne);
            if (!__nvMatched) return;

            var __nvScriptName = \#(escapedName)[0] || 'Userscript';
            var __nvPrefix = '__nv_gm_' + __nvScriptName.replace(/[^a-zA-Z0-9_]/g, '_') + '_';
            var unsafeWindow = window;
            function GM_addStyle(css) {
                var el = document.createElement('style');
                el.textContent = String(css || '');
                (document.head || document.documentElement).appendChild(el);
                return el;
            }
            function GM_getValue(k, def) {
                try {
                    var raw = localStorage.getItem(__nvPrefix + k);
                    return raw === null ? def : JSON.parse(raw);
                } catch (_) { return def; }
            }
            function GM_setValue(k, v) {
                try { localStorage.setItem(__nvPrefix + k, JSON.stringify(v)); } catch (_) {}
            }
            function GM_deleteValue(k) {
                try { localStorage.removeItem(__nvPrefix + k); } catch (_) {}
            }
            function GM_listValues() {
                var out = [];
                try {
                    for (var i = 0; i < localStorage.length; i++) {
                        var key = localStorage.key(i);
                        if (key && key.indexOf(__nvPrefix) === 0) out.push(key.slice(__nvPrefix.length));
                    }
                } catch (_) {}
                return out;
            }
            var GM_info = { script: { name: __nvScriptName, version: '1.0' }, scriptHandler: 'Nvirya Browser', version: '1.2.0' };
            var GM = {
                info: GM_info,
                addStyle: GM_addStyle,
                getValue: function(k, d) { return Promise.resolve(GM_getValue(k, d)); },
                setValue: function(k, v) { GM_setValue(k, v); return Promise.resolve(); },
                deleteValue: function(k) { GM_deleteValue(k); return Promise.resolve(); },
                listValues: function() { return Promise.resolve(GM_listValues()); }
            };
            try {
        \#(script.code)
            } catch (__nvErr) {
                console.error('[Nvirya Userscript: ' + __nvScriptName + ']', __nvErr);
            }
        })();
        """#
    }

    func activeWebView() -> WKWebView? {
        guard let id = appState?.activeTabID else { return nil }
        return webViews[id]
    }

    func syncActiveState(for tabID: UUID?) {
        guard let tabID,
              let tab = appState?.tabs.first(where: { $0.id == tabID }),
              !tab.isStartPage,
              let wv = webViews[tabID] else {
            canGoBack = false
            canGoForward = false
            isLoading = false
            estimatedProgress = 0
            activePageThemeColor = nil
            activePageIsDark = nil
            activePageBottomColor = nil
            activePageBottomIsDark = nil
            return
        }
        canGoBack = wv.canGoBack
        canGoForward = wv.canGoForward
        isLoading = wv.isLoading
        estimatedProgress = wv.estimatedProgress
        updateTLSInfo(for: wv)
        if let cached = tabThemeColors[tabID] ?? wv.themeColor {
            activePageThemeColor = cached
            activePageIsDark = Self.isDarkUIColor(cached)
        } else {
            activePageThemeColor = nil
            activePageIsDark = nil
            samplePageThemeColor(for: wv, tabID: tabID)
        }
        if let cachedBottom = tabBottomThemeColors[tabID] ?? tabThemeColors[tabID] ?? wv.themeColor {
            activePageBottomColor = cachedBottom
            activePageBottomIsDark = Self.isDarkUIColor(cachedBottom)
        } else {
            activePageBottomColor = nil
            activePageBottomIsDark = nil
        }
    }

    // MARK: - Navigation Actions

    func load(url: URL, in tabID: UUID) {
        guard let appState, let tab = appState.tabs.first(where: { $0.id == tabID }) else { return }
        if appState.settings.safeBrowsingEnabled, let warning = appState.adBlock.isSuspiciousURL(url) {
            safeBrowsingWarning = (tabID, url, warning)
            HapticsManager.shared.warning()
            return
        }
        let cleaned = appState.applyTrackingCleanupIfNeeded(url)
        appState.updateTab(id: tabID, urlString: cleaned.absoluteString)
        let wv = webView(for: tab)
        var req = URLRequest(url: cleaned)
        // Apply Request Header Overrides (#128) for main navigation
        if let host = cleaned.host {
            let prof = appState.profile(forDomain: host)
            for (k, v) in prof.headerOverrides where !k.isEmpty {
                req.setValue(v, forHTTPHeaderField: k)
            }
        }
        wv.load(req)
    }

    func goBack() { activeWebView()?.goBack(); HapticsManager.shared.tap() }
    func goBack(tabID: UUID) { webViews[tabID]?.goBack(); HapticsManager.shared.tap() }
    func goForward(tabID: UUID) { webViews[tabID]?.goForward(); HapticsManager.shared.tap() }
    func reload(tabID: UUID, bypassCache: Bool = false) {
        guard let wv = webViews[tabID] else { return }
        if bypassCache { wv.reloadFromOrigin() } else { wv.reload() }
        HapticsManager.shared.tap()
    }
    func canGoBack(tabID: UUID) -> Bool { webViews[tabID]?.canGoBack ?? false }
    func canGoForward(tabID: UUID) -> Bool { webViews[tabID]?.canGoForward ?? false }
    func goForward() { activeWebView()?.goForward(); HapticsManager.shared.tap() }
    func reload(bypassCache: Bool = false) {
        guard let wv = activeWebView() else { return }
        if bypassCache {
            wv.reloadFromOrigin()
        } else {
            wv.reload()
        }
        HapticsManager.shared.tap()
    }
    func stopLoading() { activeWebView()?.stopLoading() }

    /// Applies crisp native WebKit viewport scaling (50% - 300%) via `<meta name="viewport">`
    /// instead of CSS `zoom` (which breaks flex/grid line-heights and search bars) and keeps
    /// `WKWebView.pageZoom = 1.0` (which otherwise shrinks the layout box to the left).
    func applyCSSZoom(_ zoom: Double, to wv: WKWebView) {
        let clamped = min(3.0, max(0.5, zoom))
        if abs(wv.pageZoom - 1.0) > 0.001 {
            wv.pageZoom = 1.0
        }
        let viewWidth = max(320.0, Double(wv.bounds.width > 100 ? wv.bounds.width : UIScreen.main.bounds.width))
        let logicalWidth = max(320, Int((viewWidth / clamped).rounded()))
        let zStr = String(format: "%.3f", clamped)
        let js = """
        (function(){
            var h = document.documentElement;
            if (h) {
                h.style.removeProperty('zoom');
                h.style.removeProperty('-webkit-text-size-adjust');
            }
            var head = document.head || document.getElementsByTagName('head')[0];
            if (!head) return;
            var meta = document.querySelector('meta[name="viewport"]');
            if (!meta) {
                meta = document.createElement('meta');
                meta.name = 'viewport';
                head.appendChild(meta);
            }
            if (typeof window.__nviryaOrigViewport === 'undefined') {
                window.__nviryaOrigViewport = meta.getAttribute('content') || 'width=device-width, initial-scale=1.0';
            }
            var z = \(zStr);
            if (Math.abs(z - 1.0) < 0.01) {
                meta.setAttribute('content', window.__nviryaOrigViewport);
            } else {
                meta.setAttribute('content', 'width=\(logicalWidth), initial-scale=' + z + ', maximum-scale=5.0, user-scalable=yes');
            }
        })();
        """
        wv.evaluateJavaScript(js, completionHandler: nil)
    }

    func applyDesktopViewportScale(enabled: Bool, zoom: Double) {
        let clamped = min(3.0, max(0.5, zoom))
        for (tabID, wv) in webViews {
            let tab = appState?.tabs.first(where: { $0.id == tabID })
            wv.pageZoom = 1.0
            if enabled {
                wv.customUserAgent = DevicePreset.macSafari.userAgent
                applyCSSZoom(appState?.currentZoom(for: tab) ?? clamped, to: wv)
            } else {
                wv.customUserAgent = tab?.devicePreset.userAgent
                applyCSSZoom(appState?.currentZoom(for: tab) ?? 1.0, to: wv)
            }
            wv.reload()
        }
    }

    func setPageZoom(_ zoom: Double, for tabID: UUID) {
        let clamped = min(3.0, max(0.5, zoom))
        appState?.setZoom(clamped, for: tabID)
        if let wv = webViews[tabID] {
            applyCSSZoom(clamped, to: wv)
        }
        HapticsManager.shared.select()
    }

    func applyDevicePreset(_ preset: DevicePreset, for tabID: UUID) {
        guard let appState, let idx = appState.tabs.firstIndex(where: { $0.id == tabID }) else { return }
        appState.tabs[idx].devicePreset = preset
        if let wv = webViews[tabID] {
            wv.customUserAgent = preset.userAgent
            wv.reload()
        }
        appState.saveState()
    }

    func toggleDarkModeInjection(for tabID: UUID) {
        guard let appState, let idx = appState.tabs.firstIndex(where: { $0.id == tabID }) else { return }
        appState.tabs[idx].isDarkModeInjected.toggle()
        let enabled = appState.tabs[idx].isDarkModeInjected
        if let wv = webViews[tabID] {
            wv.evaluateJavaScript("window.__nvirya && window.__nvirya.configure({ darkMode: \(enabled ? "true" : "false") });")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
                self?.samplePageThemeColor(for: wv, tabID: tabID)
            }
        }
        HapticsManager.shared.select()
    }

    func toggleJavaScript(for tabID: UUID) {
        guard let appState, let idx = appState.tabs.firstIndex(where: { $0.id == tabID }) else { return }
        appState.tabs[idx].isJavaScriptEnabled.toggle()
        webViews[tabID]?.reload()
    }

    // MARK: - Element Picker (#26)

    func startElementPicker() {
        isElementPickerActive = true
        pickerSelectedSelector = ""
        pickerDepth = 0
        activeWebView()?.evaluateJavaScript("window.__nvirya && window.__nvirya.startPicker();")
        HapticsManager.shared.pop()
    }

    func stopElementPicker() {
        isElementPickerActive = false
        pickerSelectedSelector = ""
        activeWebView()?.evaluateJavaScript("window.__nvirya && window.__nvirya.stopPicker();")
    }

    func stepPickerDepth(_ delta: Int) {
        activeWebView()?.evaluateJavaScript("window.__nvirya && window.__nvirya.stepPickerDepth(\(delta));") { [weak self] res, _ in
            Task { @MainActor in
                if let dict = res as? [String: Any] {
                    self?.pickerSelectedSelector = dict["selector"] as? String ?? ""
                    self?.pickerDepth = dict["depth"] as? Int ?? 0
                }
            }
        }
    }

    func confirmPickerRule() {
        guard let host = appState?.activeTab?.host, !host.isEmpty, !pickerSelectedSelector.isEmpty else { return }
        appState?.addElementHidingSelector(pickerSelectedSelector, forDomain: host)
        applySiteProfileRules(forHost: host, in: activeWebView())
        stopElementPicker()
    }

    // MARK: - DevTools, Eruda, Reader Mode, Screenshots, WebArchive

    func toggleEruda() {
        isErudaVisible.toggle()
        activeWebView()?.evaluateJavaScript("window.__nvirya && window.__nvirya.toggleEruda(\(isErudaVisible ? "true" : "false"));")
        HapticsManager.shared.select()
    }

    func executeJS(_ code: String) async -> String {
        guard let wv = activeWebView() else { return "No active page" }
        do {
            let result = try await wv.evaluateJavaScript(code)
            return result.map { String(describing: $0) } ?? "undefined"
        } catch {
            return "Error: \(error.localizedDescription)"
        }
    }

    func fetchPageSource() async -> String {
        await executeJS("document.documentElement.outerHTML")
    }

    func refreshDevToolsSnapshot() async {
        guard let wv = activeWebView() else { return }
        do {
            let raw = try await wv.evaluateJavaScript("window.__nvirya ? window.__nvirya.getDevToolsSnapshot() : null")
            guard let dict = raw as? [String: Any] else { return }
            if let vp = dict["viewport"] as? [String: Any] {
                viewportMetrics = ViewportMetrics(
                    width: vp["width"] as? Int ?? 0,
                    height: vp["height"] as? Int ?? 0,
                    dpr: vp["dpr"] as? Double ?? 1.0,
                    scrollHeight: vp["scrollHeight"] as? Int ?? 0
                )
            }
            if let perf = dict["performance"] as? [String: Any] {
                performanceMetrics = PagePerformanceMetrics(
                    ttfbMs: perf["ttfbMs"] as? Int ?? 0,
                    domInteractiveMs: perf["domInteractiveMs"] as? Int ?? 0,
                    fcpMs: perf["fcpMs"] as? Int ?? 0,
                    loadEventMs: perf["loadEventMs"] as? Int ?? 0,
                    resourceCount: perf["resourceCount"] as? Int ?? 0
                )
            }
            localStorageDump = dict["localStorage"] as? [String: String] ?? [:]
            sessionStorageDump = dict["sessionStorage"] as? [String: String] ?? [:]
            if let resList = dict["resources"] as? [[String: Any]] {
                resourceEntries = resList.map {
                    (
                        name: $0["name"] as? String ?? "",
                        initiator: $0["initiator"] as? String ?? "",
                        durationMs: $0["durationMs"] as? Int ?? 0,
                        size: $0["size"] as? Int ?? 0
                    )
                }
            }
            if let mediaList = dict["media"] as? [[String: Any]] {
                detectedMedia = mediaList.map {
                    MediaItemInfo(
                        index: $0["index"] as? Int ?? 0,
                        tag: $0["tag"] as? String ?? "video",
                        src: $0["src"] as? String ?? "",
                        paused: $0["paused"] as? Bool ?? true,
                        muted: $0["muted"] as? Bool ?? false,
                        duration: $0["duration"] as? Double ?? 0,
                        currentTime: $0["currentTime"] as? Double ?? 0,
                        playbackRate: $0["playbackRate"] as? Double ?? 1.0
                    )
                }
            }
            if let imgList = dict["images"] as? [[String: Any]] {
                detectedImages = imgList.map {
                    PageImageInfo(
                        src: $0["src"] as? String ?? "",
                        alt: $0["alt"] as? String ?? "",
                        width: $0["w"] as? Int ?? 0,
                        height: $0["h"] as? Int ?? 0
                    )
                }
            }
        } catch {}
    }

    func controlMedia(index: Int, action: String, value: Double = 1.0) {
        activeWebView()?.evaluateJavaScript("window.__nvirya && window.__nvirya.controlMedia(\(index), '\(action)', \(value));")
        Task { await refreshDevToolsSnapshot() }
    }

    func extractReaderArticle() async -> ReaderArticle? {
        guard let wv = activeWebView() else { return nil }
        do {
            let raw = try await wv.evaluateJavaScript("window.__nvirya ? window.__nvirya.extractReader() : null")
            guard let dict = raw as? [String: Any] else { return nil }
            let blocksRaw = dict["blocks"] as? [[String: Any]] ?? []
            let blocks = blocksRaw.map {
                ReaderArticle.Block(tag: $0["tag"] as? String ?? "p", text: $0["text"] as? String ?? "")
            }
            let article = ReaderArticle(
                title: dict["title"] as? String ?? (wv.title ?? "Article"),
                byline: dict["byline"] as? String ?? (wv.url?.host ?? ""),
                urlString: dict["url"] as? String ?? (wv.url?.absoluteString ?? ""),
                blocks: blocks
            )
            currentReaderArticle = article
            return article
        } catch {
            return nil
        }
    }

    func captureVisibleScreenshot() async -> UIImage? {
        guard let wv = activeWebView() else { return nil }
        return try? await wv.takeSnapshot(configuration: WKSnapshotConfiguration())
    }

    func captureFullPagePDFData() async -> Data? {
        guard let wv = activeWebView() else { return nil }
        let config = WKPDFConfiguration()
        return try? await wv.pdf(configuration: config)
    }

    func exportWebArchive() async -> URL? {
        guard let wv = activeWebView(), let appState else { return nil }
        do {
            let data: Data = try await withCheckedThrowingContinuation { continuation in
                wv.createWebArchiveData { result in
                    continuation.resume(with: result)
                }
            }
            let host = wv.url?.host ?? "page"
            return appState.downloads.saveExportedData(data, filename: "\(host).webarchive", mime: "application/x-webarchive")
        } catch {
            return nil
        }
    }

    func captureThumbnail(for tabID: UUID) {
        guard let wv = webViews[tabID], wv.bounds.width > 10 else { return }
        let cfg = WKSnapshotConfiguration()
        cfg.snapshotWidth = 260
        wv.takeSnapshot(with: cfg) { [weak self] img, _ in
            guard let img else { return }
            // Compress thumbnail to lightweight JPEG to prevent memory bloat
            let compact: UIImage = {
                if let jpeg = img.jpegData(compressionQuality: 0.55), let small = UIImage(data: jpeg) {
                    return small
                }
                return img
            }()
            Task { @MainActor in
                guard let self else { return }
                self.thumbnails[tabID] = compact
                if self.thumbnails.count > 25, let appState = self.appState {
                    let activeSet = Set(appState.tabs.sorted { $0.lastAccessed > $1.lastAccessed }.prefix(25).map(\.id))
                    for key in Array(self.thumbnails.keys) where !activeSet.contains(key) {
                        self.thumbnails.removeValue(forKey: key)
                    }
                }
            }
        }
    }

    // MARK: - Internal Helpers

    private func observeWebView(_ wv: WKWebView, tabID: UUID) {
        let o1 = wv.observe(\.estimatedProgress, options: [.new]) { [weak self] webView, _ in
            Task { @MainActor in
                if self?.appState?.activeTabID == tabID {
                    self?.estimatedProgress = webView.estimatedProgress
                }
            }
        }
        let o2 = wv.observe(\.isLoading, options: [.new]) { [weak self] webView, _ in
            Task { @MainActor in
                if self?.appState?.activeTabID == tabID {
                    self?.isLoading = webView.isLoading
                    self?.canGoBack = webView.canGoBack
                    self?.canGoForward = webView.canGoForward
                }
            }
        }
        let o3 = wv.observe(\.title, options: [.new]) { [weak self] webView, _ in
            Task { @MainActor in
                if let title = webView.title, !title.isEmpty {
                    self?.appState?.updateTab(id: tabID, title: title)
                }
            }
        }
        let o4 = wv.observe(\.themeColor, options: [.new]) { [weak self] webView, _ in
            Task { @MainActor in
                if let color = webView.themeColor {
                    self?.applyDetectedThemeColor(color, for: tabID, webView: webView)
                }
            }
        }
        observations[tabID] = [o1, o2, o3, o4]
    }

    // MARK: - Live Webpage Theme Color Sampling (Full-Bleed Safe Area)

    func samplePageThemeColor(for webView: WKWebView, tabID: UUID) {
        let js = #"""
        (function() {
            var cvs = document.createElement('canvas');
            cvs.width = 1; cvs.height = 1;
            var ctx = cvs.getContext('2d', { willReadFrequently: true });
            function normalizeCSSColor(raw) {
                if (!raw || raw === 'transparent') return null;
                try {
                    ctx.clearRect(0, 0, 1, 1);
                    ctx.fillStyle = 'rgba(0,0,0,0)';
                    ctx.fillStyle = raw;
                    ctx.fillRect(0, 0, 1, 1);
                    var d = ctx.getImageData(0, 0, 1, 1).data;
                    if (d[3] < 200) return null;
                    return 'rgb(' + d[0] + ',' + d[1] + ',' + d[2] + ')';
                } catch (e) { return null; }
            }
            function firstOpaque(nodes) {
                for (var j = 0; j < nodes.length; j++) {
                    if (!nodes[j]) continue;
                    var norm = normalizeCSSColor(getComputedStyle(nodes[j]).backgroundColor);
                    if (norm) return norm;
                }
                return '';
            }
            function chainAt(x, y) {
                var arr = [];
                try {
                    var el = document.elementFromPoint(x, y);
                    while (el && el !== document.documentElement) {
                        arr.push(el);
                        el = el.parentElement;
                    }
                } catch (e) {}
                return arr;
            }
            var w = Math.max(10, window.innerWidth || 375);
            var h = Math.max(10, window.innerHeight || 667);

            // 1. Prefer explicit <meta name="theme-color"> if present
            var topColor = '';
            var hasExplicitMeta = false;
            var metas = document.querySelectorAll('meta[name="theme-color"]');
            for (var i = 0; i < metas.length; i++) {
                var content = metas[i].getAttribute('content');
                var normMeta = normalizeCSSColor(content && content.trim());
                if (normMeta) { topColor = normMeta; hasExplicitMeta = true; break; }
            }

            // 2. Otherwise sample top bar / body DOM background consistently
            if (!topColor) {
                topColor = firstOpaque(chainAt(Math.floor(w / 2), 8))
                    || firstOpaque(chainAt(20, 8))
                    || firstOpaque([document.querySelector('header, nav'), document.body, document.documentElement]);
            }

            // 3. Bottom edge color
            var bottomColor = firstOpaque(chainAt(Math.floor(w / 2), Math.max(8, h - 10)))
                || firstOpaque([document.querySelector('footer, [role="tablist"]'), document.body, document.documentElement])
                || topColor;

            return { top: topColor || '', bottom: bottomColor || '', hasMeta: hasExplicitMeta };
        })();
        """#
        webView.evaluateJavaScript(js) { [weak self] result, _ in
            Task { @MainActor in
                guard let self else { return }
                let dict = result as? [String: Any]
                let topCol = (dict?["top"] as? String).flatMap { Self.parseCSSRGB($0) }
                let botCol = (dict?["bottom"] as? String).flatMap { Self.parseCSSRGB($0) }
                if let topCol {
                    self.applyDetectedThemeColor(topCol, bottomColor: botCol ?? topCol, for: tabID, webView: webView)
                } else if let nativeTheme = webView.themeColor {
                    self.applyDetectedThemeColor(nativeTheme, bottomColor: nativeTheme, for: tabID, webView: webView)
                } else {
                    // Only snapshot rendered pixels as a last-resort fallback (eliminates JS vs pixel flicker!)
                    self.sampleRenderedEdgePixels(for: webView, tabID: tabID)
                }
            }
        }
    }

    /// Reads actual rendered pixels from the top & bottom 2pt strips of WKWebView so gradients,
    /// dark hero images, backdrop-blur headers, and Tailwind oklch/p3 pages NEVER leave a white safe zone.
    private func sampleRenderedEdgePixels(for webView: WKWebView, tabID: UUID) {
        let bounds = webView.bounds
        guard bounds.width > 20, bounds.height > 40 else { return }

        let topCfg = WKSnapshotConfiguration()
        topCfg.rect = CGRect(x: 0, y: 2, width: bounds.width, height: 2)
        topCfg.snapshotWidth = 16
        topCfg.afterScreenUpdates = false

        let botCfg = WKSnapshotConfiguration()
        botCfg.rect = CGRect(x: 0, y: max(2, bounds.height - 4), width: bounds.width, height: 2)
        botCfg.snapshotWidth = 16
        botCfg.afterScreenUpdates = false

        webView.takeSnapshot(with: topCfg) { [weak self, weak webView] topImg, _ in
            guard let topImg, let topColor = Self.averageColor(of: topImg) else { return }
            Task { @MainActor in
                guard let self, let webView else { return }
                webView.takeSnapshot(with: botCfg) { [weak self, weak webView] botImg, _ in
                    let botColor = botImg.flatMap { Self.averageColor(of: $0) } ?? topColor
                    Task { @MainActor in
                        guard let self, let webView else { return }
                        self.applyDetectedThemeColor(topColor, bottomColor: botColor, for: tabID, webView: webView)
                    }
                }
            }
        }
    }

    private static func averageColor(of image: UIImage) -> UIColor? {
        guard let cgImage = image.cgImage else { return nil }
        let w = min(cgImage.width, 16)
        let h = min(cgImage.height, 4)
        guard w > 0, h > 0 else { return nil }
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixels,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
        var rSum: CGFloat = 0, gSum: CGFloat = 0, bSum: CGFloat = 0, count: CGFloat = 0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let a = CGFloat(pixels[i + 3]) / 255.0
            if a > 0.5 {
                rSum += CGFloat(pixels[i]) / 255.0
                gSum += CGFloat(pixels[i + 1]) / 255.0
                bSum += CGFloat(pixels[i + 2]) / 255.0
                count += 1
            }
        }
        guard count > 0 else { return nil }
        return UIColor(red: rSum / count, green: gSum / count, blue: bSum / count, alpha: 1.0)
    }

    private static func colorsAreClose(_ a: UIColor?, _ b: UIColor?, threshold: CGFloat = 0.035) -> Bool {
        guard let a, let b else { return false }
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return abs(r1 - r2) < threshold && abs(g1 - g2) < threshold && abs(b1 - b2) < threshold
    }

    private func applyDetectedThemeColor(_ color: UIColor, bottomColor: UIColor? = nil, for tabID: UUID, webView: WKWebView) {
        let resolvedBottom = bottomColor ?? tabBottomThemeColors[tabID] ?? color
        let topChanged = !Self.colorsAreClose(tabThemeColors[tabID], color)
        let botChanged = !Self.colorsAreClose(tabBottomThemeColors[tabID], resolvedBottom)
        guard topChanged || botChanged else { return }

        if topChanged {
            tabThemeColors[tabID] = color
            webView.backgroundColor = color
            webView.underPageBackgroundColor = color
        }
        if botChanged {
            tabBottomThemeColors[tabID] = resolvedBottom
        }
        if appState?.activeTabID == tabID,
           appState?.tabs.first(where: { $0.id == tabID })?.isStartPage == false {
            if topChanged || activePageThemeColor == nil {
                activePageThemeColor = color
                activePageIsDark = Self.isDarkUIColor(color)
            }
            if botChanged || activePageBottomColor == nil {
                activePageBottomColor = resolvedBottom
                activePageBottomIsDark = Self.isDarkUIColor(resolvedBottom)
            }
        }
    }

    private static func parseCSSRGB(_ str: String) -> UIColor? {
        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("rgb") else { return nil }
        let nums = trimmed
            .components(separatedBy: CharacterSet(charactersIn: "0123456789.").inverted)
            .compactMap { Double($0) }
        guard nums.count >= 3 else { return nil }
        let r = CGFloat(min(255, max(0, nums[0]))) / 255.0
        let g = CGFloat(min(255, max(0, nums[1]))) / 255.0
        let b = CGFloat(min(255, max(0, nums[2]))) / 255.0
        let a = nums.count >= 4 ? CGFloat(min(1.0, max(0.0, nums[3]))) : 1.0
        guard a > 0.5 else { return nil }
        return UIColor(red: r, green: g, blue: b, alpha: 1.0)
    }

    static func isDarkUIColor(_ color: UIColor) -> Bool {
        var r: CGFloat = 1, g: CGFloat = 1, b: CGFloat = 1, a: CGFloat = 1
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        let luminance = 0.299 * r + 0.587 * g + 0.114 * b
        return luminance < 0.45
    }

    private func updateTLSInfo(for wv: WKWebView) {
        guard let url = wv.url else {
            currentTLS = TLSInfo()
            return
        }
        let isHTTPS = url.scheme?.lowercased() == "https"
        let hasTrust = wv.serverTrust != nil
        currentTLS = TLSInfo(
            isSecure: isHTTPS && (wv.hasOnlySecureContent || hasTrust),
            host: url.host ?? "",
            protocolVersion: isHTTPS ? "TLS (WebKit Verified)" : "Unencrypted HTTP",
            issuerSummary: hasTrust ? "Valid X.509 Certificate Chain" : (isHTTPS ? "HTTPS Connection" : "No TLS Certificate"),
            statusText: isHTTPS ? (wv.hasOnlySecureContent ? "Secure HTTPS" : "Mixed Content") : "Not Secure"
        )
    }

    private func applySiteProfileRules(forHost host: String, in wv: WKWebView?) {
        guard let wv, let appState, !host.isEmpty else { return }
        let prof = appState.profile(forDomain: host)
        if !prof.elementHidingSelectors.isEmpty,
           let data = try? JSONSerialization.data(withJSONObject: prof.elementHidingSelectors),
           let arr = String(data: data, encoding: .utf8) {
            wv.evaluateJavaScript("window.__nvirya && window.__nvirya.hideSelectors(\(arr));")
        }
        if !prof.customCSS.isEmpty,
           let data = try? JSONSerialization.data(withJSONObject: prof.customCSS),
           let str = String(data: data, encoding: .utf8) {
            wv.evaluateJavaScript("window.__nvirya && window.__nvirya.injectCSS(\(str), '__nvirya_site_css');")
        }
        if !prof.customJS.isEmpty {
            wv.evaluateJavaScript(prof.customJS)
        }
        let cfgObj: [String: Any] = [
            "clipboardGuard": appState.settings.clipboardGuardEnabled,
            "antiFingerprint": appState.settings.antiFingerprintEnabled,
            "headerOverrides": prof.headerOverrides
        ]
        if let cfgData = try? JSONSerialization.data(withJSONObject: cfgObj),
           let cfgStr = String(data: cfgData, encoding: .utf8) {
            wv.evaluateJavaScript("window.__nvirya && window.__nvirya.configure(\(cfgStr));")
        }
    }
}

// MARK: - Weak Script Message Proxy

private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?
    init(delegate: WKScriptMessageHandler) { self.delegate = delegate }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}

// MARK: - WKScriptMessageHandler

extension WebViewManager: WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return }
        let payload = body["payload"] as? [String: Any] ?? [:]
        let pageURL = body["url"] as? String ?? ""

        do {
            let host = URL(string: pageURL)?.host ?? ""
            switch type {
            case "console":
                let entry = ConsoleLogEntry(
                    timestamp: Date(),
                    level: payload["level"] as? String ?? "log",
                    message: payload["message"] as? String ?? ""
                )
                self.consoleLogs.insert(entry, at: 0)
                if self.consoleLogs.count > 250 { self.consoleLogs.removeLast() }

            case "network":
                let entry = NetworkLogEntry(
                    timestamp: Date(),
                    kind: payload["kind"] as? String ?? "fetch",
                    method: payload["method"] as? String ?? "GET",
                    url: payload["url"] as? String ?? "",
                    status: payload["status"] as? Int ?? 0,
                    durationMs: payload["durationMs"] as? Int ?? 0,
                    mime: payload["mime"] as? String ?? ""
                )
                self.networkLogs.insert(entry, at: 0)
                if self.networkLogs.count > 250 { self.networkLogs.removeLast() }

            case "pickerSelected":
                self.pickerSelectedSelector = payload["selector"] as? String ?? ""
                self.pickerDepth = payload["depth"] as? Int ?? 0
                HapticsManager.shared.select()

            case "blobDownload":
                let name = payload["filename"] as? String ?? "download.bin"
                let mime = payload["mime"] as? String ?? "application/octet-stream"
                let b64 = payload["base64"] as? String ?? ""
                self.appState?.downloads.saveBlobDownload(filename: name, mime: mime, base64: b64)
                self.appState?.showToast("Downloaded \(name)")

            case "adblockStat":
                let hidden = payload["cosmeticHidden"] as? Int ?? 1
                self.appState?.adBlock.recordCosmeticHide(host: host, count: hidden)

            case "adblockNetwork":
                let target = payload["target"] as? String ?? "Ad/Tracker"
                let reason = payload["reason"] as? String ?? "Network Filter"
                self.appState?.adBlock.recordNetworkBlock(host: host, target: target, reason: reason)

            case "adblockPopup":
                let kind = payload["kind"] as? String ?? "popup"
                let reason = payload["reason"] as? String ?? "AdGuard Lite"
                self.blockedPopupCount += 1
                self.appState?.adBlock.recordPopupBlock(host: host, target: kind, reason: reason)

            case "gmStorageSet":
                if let key = payload["key"] as? String {
                    self.saveGMValue(key: key, value: payload["value"])
                }

            case "gmStorageDel":
                if let key = payload["key"] as? String {
                    self.saveGMValue(key: key, value: nil)
                }

            case "gmXhr":
                if let reqID = payload["id"] as? Int,
                   let urlStr = payload["url"] as? String,
                   let reqURL = URL(string: urlStr) {
                    let method = payload["method"] as? String ?? "GET"
                    let headers = payload["headers"] as? [String: String] ?? [:]
                    let timeoutMs = payload["timeout"] as? Double ?? 10000
                    let targetWV = self.webViews.values.first(where: { $0.configuration.userContentController === userContentController })
                    Task {
                        var req = URLRequest(url: reqURL)
                        req.httpMethod = method
                        req.timeoutInterval = max(3, timeoutMs / 1000.0)
                        for (hk, hv) in headers { req.setValue(hv, forHTTPHeaderField: hk) }
                        do {
                            let (data, resp) = try await URLSession.shared.data(for: req)
                            let status = (resp as? HTTPURLResponse)?.statusCode ?? 200
                            let text = String(data: data, encoding: .utf8) ?? ""
                            let finalURL = resp.url?.absoluteString ?? urlStr
                            let payloadJSON = (try? String(data: JSONSerialization.data(withJSONObject: [text, finalURL]), encoding: .utf8)) ?? "[\"\",\"\"]"
                            await MainActor.run {
                                targetWV?.evaluateJavaScript("window.__nviryaGMXhrResolve && window.__nviryaGMXhrResolve(\(reqID), true, \(status), (\(payloadJSON))[0], (\(payloadJSON))[1]);", completionHandler: nil)
                            }
                        } catch {
                            let errJSON = (try? String(data: JSONSerialization.data(withJSONObject: [error.localizedDescription]), encoding: .utf8)) ?? "[\"Error\"]"
                            await MainActor.run {
                                targetWV?.evaluateJavaScript("window.__nviryaGMXhrResolve && window.__nviryaGMXhrResolve(\(reqID), false, 0, (\(errJSON))[0], '');", completionHandler: nil)
                            }
                        }
                    }
                }

            case "privacyEvent":
                let detail = payload["detail"] as? String ?? "Privacy event"
                self.appState?.adBlock.appendLog(host: host, target: detail, action: .blocked, reason: "Privacy Guard")

            case "themeColorMaybeChanged":
                let now = Date().timeIntervalSinceReferenceDate
                if now - self.lastThemeSampleTime >= 0.65,
                   let match = self.webViews.first(where: { $0.value.configuration.userContentController === userContentController }) {
                    self.lastThemeSampleTime = now
                    self.samplePageThemeColor(for: match.value, tabID: match.key)
                }

            case "mediaPlaybackState":
                let isPlaying = payload["playing"] as? Bool ?? false
                let senderTabID = self.webViews.first(where: { $0.value.configuration.userContentController === userContentController })?.key ?? self.appState?.activeTabID
                if let tid = senderTabID {
                    if isPlaying {
                        self.playingMediaTabIDs.insert(tid)
                        self.hasActiveWebMediaPlayback = true
                        self.activatePlaybackAudioSessionIfNeeded()
                    } else {
                        self.playingMediaTabIDs.remove(tid)
                        self.hasActiveWebMediaPlayback = !self.playingMediaTabIDs.isEmpty
                        if !self.hasActiveWebMediaPlayback {
                            self.deactivatePlaybackAudioSessionIfNeeded()
                        }
                    }
                }

            default:
                break
            }
        }
    }
}

// MARK: - WKNavigationDelegate

extension WebViewManager: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, preferences: WKWebpagePreferences) async -> (WKNavigationActionPolicy, WKWebpagePreferences) {
        if let tab = appState?.tabs.first(where: { webViews[$0.id] === webView }) {
            let prof = appState?.profile(forDomain: navigationAction.request.url?.host ?? "")
            preferences.allowsContentJavaScript = tab.isJavaScriptEnabled && (prof?.javaScriptEnabled ?? true)
            preferences.preferredContentMode = (appState?.settings.isDesktopWindowMode == true || tab.devicePreset.isDesktop) ? .desktop : .mobile
        }

        guard let url = navigationAction.request.url else {
            return (.allow, preferences)
        }

        // Custom URL Schemes (#116)
        let scheme = (url.scheme ?? "").lowercased()
        if !["http", "https", "about", "blob", "data", "file"].contains(scheme) {
            if UIApplication.shared.canOpenURL(url) {
                await UIApplication.shared.open(url)
            }
            return (.cancel, preferences)
        }

        // Ad/Tracker & Redirect Guard (Main Frame HTTP/HTTPS Only — never false-triggers on subframe about:blank!)
        if let appState,
           appState.settings.adBlockEnabled,
           navigationAction.targetFrame?.isMainFrame == true,
           (scheme == "http" || scheme == "https"),
           let currentHost = webView.url?.host,
           !appState.tempAllowedRedirectHosts.contains(currentHost.lowercased()),
           navigationAction.navigationType != .linkActivated,
           appState.adBlock.shouldBlockNavigationURL(url, currentHost: currentHost) {
            if appState.settings.redirectPromptEnabled,
               let tabID = webViews.first(where: { $0.value === webView })?.key {
                appState.presentRedirectPrompt(
                    RedirectPromptRequest(sourceHost: currentHost, targetURL: url, kind: "redirect", tabID: tabID)
                )
            }
            return (.cancel, preferences)
        }

        return (.allow, preferences)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if !navigationResponse.canShowMIMEType, let url = navigationResponse.response.url {
            appState?.downloads.checkAndStartDownload(
                url: url,
                suggestedFilename: navigationResponse.response.suggestedFilename
            )
            return .cancel
        }
        return .allow
    }


    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let appState,
              let tabID = webViews.first(where: { $0.value === webView })?.key else { return }
        let urlStr = webView.url?.absoluteString ?? ""
        let title = webView.title ?? (webView.url?.host ?? "Page")
        appState.updateTab(id: tabID, title: title, urlString: urlStr)
        let tabObj = appState.tabs.first(where: { $0.id == tabID })
        let isPrivate = (tabObj?.isPrivate ?? false) || appState.isPrivateMode
        appState.recordHistory(title: title, urlString: urlStr, isPrivate: isPrivate)
        let targetZoom = appState.currentZoom(for: tabObj)
        applyCSSZoom(targetZoom, to: webView)

        if appState.activeTabID == tabID {
            syncActiveState(for: tabID)
            if appState.settings.devToolsAutoHide && isErudaVisible {
                isErudaVisible = false
            }
        }
        if let host = webView.url?.host {
            applySiteProfileRules(forHost: host, in: webView)
        }
        if let tab = appState.tabs.first(where: { $0.id == tabID }), tab.isDarkModeInjected {
            webView.evaluateJavaScript("window.__nvirya && window.__nvirya.configure({ darkMode: true });")
        }
        samplePageThemeColor(for: webView, tabID: tabID)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { [weak self, weak webView] in
            guard let self, let webView else { return }
            self.samplePageThemeColor(for: webView, tabID: tabID)
        }
        captureThumbnail(for: tabID)
    }
}

// MARK: - WKUIDelegate (Pop-up Blocker #29, Background Tabs #4, Permissions #63–#65)

extension WebViewManager: WKUIDelegate {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let url = navigationAction.request.url, let appState else { return nil }
        let currentHost = (webView.url?.host ?? "").lowercased()
        let targetHost = (url.host ?? "").lowercased()
        let sourceTabID = webViews.first(where: { $0.value === webView })?.key ?? appState.activeTabID
        let isCrossOrigin = !currentHost.isEmpty && !targetHost.isEmpty && currentHost != targetHost && !targetHost.hasSuffix("." + currentHost)
        let isHostAllowed = appState.tempAllowedRedirectHosts.contains(currentHost)

        // Fortress Popup Blocker:
        // 1. Block ALL scripted/non-link popups, about:blank popups, and known ad/popup URLs.
        // 2. Intercept ALL cross-origin target=_blank/window.open popups from non-trusted sites
        //    so ad overlays/popunders can NEVER open a surprise tab — user chooses via interactive banner!
        let isBlankOrScript = url.absoluteString.isEmpty || url.scheme?.lowercased() == "about" || url.scheme?.lowercased() == "javascript"
        let isTrustedSource = appState.adBlock.isTrustedPortalHost(currentHost)
        let isKnownBad = appState.adBlock.shouldBlockNavigationURL(url, currentHost: currentHost)
        let shouldInterceptPopup = appState.settings.popupBlockerEnabled && !isHostAllowed && (
            isBlankOrScript ||
            navigationAction.navigationType != .linkActivated ||
            isKnownBad ||
            (isCrossOrigin && !isTrustedSource)
        )
        if shouldInterceptPopup {
            blockedPopupCount += 1
            appState.adBlock.recordPopupBlock(host: currentHost, target: targetHost.isEmpty ? url.absoluteString : targetHost)
            if !isBlankOrScript, appState.settings.redirectPromptEnabled, let tabID = sourceTabID {
                appState.presentRedirectPrompt(
                    RedirectPromptRequest(sourceHost: currentHost, targetURL: url, kind: "popup", tabID: tabID)
                )
            }
            return nil
        }

        // CRITICAL iOS WebKit Crash Fix:
        // Never return a WKWebView created with a different WKWebViewConfiguration than `configuration`!
        // Instead, return nil and safely open the target URL in a new tab asynchronously on MainActor.
        let cleaned = appState.applyTrackingCleanupIfNeeded(url)
        DispatchQueue.main.async { [weak self, weak appState] in
            guard let self, let appState else { return }
            let isPriv = appState.tabs.first(where: { $0.id == sourceTabID })?.isPrivate ?? appState.isPrivateMode
            let newTab = appState.createNewTab(urlString: cleaned.absoluteString, inBackground: false, isPrivate: isPriv)
            self.load(url: cleaned, in: newTab.id)
        }
        return nil
    }

    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        guard let appState else { decisionHandler(.prompt); return }
        let perm = appState.profile(forDomain: origin.host).permissions
        let choice: SitePermission.PermissionChoice = (type == .microphone) ? perm.microphone : perm.camera
        switch choice {
        case .allow: decisionHandler(.grant)
        case .deny: decisionHandler(.deny)
        case .ask: decisionHandler(.prompt)
        }
    }
}

// MARK: - UIScrollViewDelegate (Toolbar Auto-hide #114)

extension WebViewManager: UIScrollViewDelegate {
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard appState?.settings.toolbarAutoHide == true else {
            if isToolbarHiddenByScroll { isToolbarHiddenByScroll = false }
            return
        }
        let y = scrollView.contentOffset.y
        let delta = y - lastScrollOffsetY
        if y > 64 && delta > 14 && !isToolbarHiddenByScroll {
            withAnimation(NVSpring.smooth) { isToolbarHiddenByScroll = true }
        } else if (delta < -14 || y <= 20) && isToolbarHiddenByScroll {
            withAnimation(NVSpring.smooth) { isToolbarHiddenByScroll = false }
        }
        lastScrollOffsetY = y
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { resampleActiveWebViewThemeIfNeeded() }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        resampleActiveWebViewThemeIfNeeded()
    }

    private func resampleActiveWebViewThemeIfNeeded() {
        let now = Date().timeIntervalSinceReferenceDate
        guard now - lastThemeSampleTime >= 0.35,
              let tabID = appState?.activeTabID,
              let wv = webViews[tabID] else { return }
        lastThemeSampleTime = now
        samplePageThemeColor(for: wv, tabID: tabID)
    }
}

// MARK: - SwiftUI Wrapper

struct WebViewRepresentable: UIViewRepresentable {
    let tab: BrowserTab
    @ObservedObject var manager: WebViewManager

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .clear
        attachWebView(to: container)
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        attachWebView(to: uiView)
        uiView.setNeedsLayout()
    }

    private func attachWebView(to container: UIView) {
        let wv = manager.webView(for: tab)
        if wv.superview !== container {
            container.subviews.forEach { $0.removeFromSuperview() }
            wv.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(wv)
            NSLayoutConstraint.activate([
                wv.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                wv.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                wv.topAnchor.constraint(equalTo: container.topAnchor),
                wv.bottomAnchor.constraint(equalTo: container.bottomAnchor)
            ])
        }
    }
}
