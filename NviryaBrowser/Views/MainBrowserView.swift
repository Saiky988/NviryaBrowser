import SwiftUI
import UIKit

/// Root browser screen decomposed into shallow child structs with a single `.sheet(item:)`
/// and single `.fullScreenCover(item:)` router to keep SwiftUI's generic type depth minimal on iOS 18.
struct MainBrowserView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    @State private var shareItems: [Any] = []
    @State private var showShareSheet: Bool = false

    private var shouldHideFloatingButtons: Bool {
        webManager.isElementPickerActive || (appState.activeTab?.isStartPage == true)
    }

    var body: some View {
        ZStack {
            BrowserCanvasView(
                onShare: { items in
                    shareItems = items
                    showShareSheet = true
                }
            )

            if webManager.isElementPickerActive {
                VStack {
                    Spacer()
                    ElementPickerBarView()
                        .padding(.horizontal, 14)
                        .padding(.bottom, 10)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(30)
            }

            if !shouldHideFloatingButtons {
                FloatingButtonsOverlayView()
            }

            if !appState.floatingTabIDs.isEmpty {
                FloatingTabsOverlayView()
                    .zIndex(40)
            }

            if let redirectReq = appState.activeRedirectPrompt {
                VStack {
                    Spacer()
                    RedirectPromptBannerView(request: redirectReq)
                        .padding(.horizontal, 14)
                        .padding(.bottom, appState.settings.toolbarPosition == .bottom && !appState.settings.isDesktopWindowMode ? 76 : 18)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(55)
            }

            if let toast = appState.toastMessage {
                VStack {
                    Text(toast)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .nvGlassCapsule(interactive: false)
                        .padding(.top, 10)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(50)
            }
        }
        .onChange(of: appState.activeTabID) { _, newID in
            webManager.syncActiveState(for: newID)
        }
        .onChange(of: appState.settings.isDesktopWindowMode) { _, enabled in
            webManager.applyDesktopViewportScale(enabled: enabled, zoom: appState.settings.desktopPageZoom)
        }
        .fullScreenCover(item: $appState.activeCover) { cover in
            switch cover {
            case .tabSwitcher:
                TabSwitcherView()
            case .addressOverlay:
                AddressBarOverlayView()
            }
        }
        .sheet(item: $appState.activeSheet) { sheet in
            BrowserSheetRouterView(sheet: sheet, onShare: { items in
                shareItems = items
                showShareSheet = true
            })
        }
        .sheet(isPresented: $showShareSheet) {
            ActivityShareSheet(items: shareItems)
        }
        .modifier(BrowserSecurityAlertsModifier())
    }
}

// MARK: - Single Sheet Router

private struct BrowserSheetRouterView: View {
    let sheet: AppState.ActiveSheet
    let onShare: ([Any]) -> Void

    var body: some View {
        switch sheet {
        case .adBlock: AdBlockShieldView()
        case .devTools: DevToolsSheetView()
        case .reader: ReaderModeView()
        case .downloads: DownloadsView()
        case .bookmarks: BookmarksHistoryView()
        case .settings: SettingsView()
        case .commandPalette: CommandPaletteView()
        case .websiteInspector: WebsiteInspectorView()
        case .clipboardHelper: ClipboardHelperView()
        case .siteNotes: SiteNotesView()
        case .siteProfiles: SiteProfilesView()
        case .userscripts: UserscriptManagerView()
        case .mediaPanel: MediaControlPanelView()
        case .qrGenerator(let url): QRCodeGeneratorSheet(urlString: url)
        case .imageViewer(let url): ImageViewerSheet(imageURL: url)
        case .quickTranslate(let txt): QuickTranslateSheet(sourceText: txt)
        case .pageMenu: PageMenuSheetView(onShare: onShare)
        case .privacyNotice: PrivacyNoticeDocumentView()
        case .termsOfUse: TermsOfUseDocumentView()
        }
    }
}

// MARK: - Extracted Security & Download Alerts

private struct BrowserSecurityAlertsModifier: ViewModifier {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    func body(content: Content) -> some View {
        content
            .alert(
                "Safe Browsing Warning",
                isPresented: Binding(
                    get: { webManager.safeBrowsingWarning != nil },
                    set: { if !$0 { webManager.safeBrowsingWarning = nil } }
                ),
                presenting: webManager.safeBrowsingWarning
            ) { warning in
                Button("Go Back", role: .cancel) { webManager.safeBrowsingWarning = nil }
                Button("Proceed Anyway", role: .destructive) {
                    appState.settings.safeBrowsingEnabled = false
                    webManager.load(url: warning.url, in: warning.tabID)
                    appState.settings.safeBrowsingEnabled = true
                    webManager.safeBrowsingWarning = nil
                }
            } message: { warning in
                Text("\(warning.url.host ?? warning.url.absoluteString)\n\(warning.reason)")
            }
            .alert(
                "Potentially Unsafe Download",
                isPresented: Binding(
                    get: { appState.downloads.pendingRiskyDownload != nil },
                    set: { if !$0 { appState.downloads.pendingRiskyDownload = nil } }
                ),
                presenting: appState.downloads.pendingRiskyDownload
            ) { item in
                Button("Cancel", role: .cancel) { appState.downloads.pendingRiskyDownload = nil }
                Button("Download Anyway", role: .destructive) {
                    appState.downloads.checkAndStartDownload(
                        url: item.url,
                        suggestedFilename: item.suggestedFilename,
                        bypassWarning: true
                    )
                    appState.downloads.pendingRiskyDownload = nil
                }
            } message: { item in
                Text("\(item.suggestedFilename)\n\(item.reason)")
            }
    }
}

// MARK: - Main Canvas (Full-Bleed Safe Zones + True Docked Safari-Style Bars)

private struct BrowserCanvasView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.colorScheme) private var currentColorScheme
    let onShare: ([Any]) -> Void

    private var isOnWebPage: Bool {
        appState.activeTab?.isStartPage == false && !appState.isSplitViewEnabled
    }

    /// Seamless full-bleed background color that fills the top notch (tai thỏ) and bottom home indicator
    /// with the active website's real theme/background color (zero harsh white strips).
    private var chromeBackgroundColor: Color {
        if isOnWebPage, let uiColor = webManager.activePageThemeColor {
            return Color(uiColor: uiColor)
        }
        if appState.activeTab?.isStartPage == true {
            return Color(uiColor: .systemGroupedBackground)
        }
        return Color(uiColor: .systemBackground)
    }

    private var bottomChromeBackgroundColor: Color {
        if isOnWebPage, let uiColor = webManager.activePageBottomColor ?? webManager.activePageThemeColor {
            return Color(uiColor: uiColor)
        }
        if appState.activeTab?.isStartPage == true {
            return Color(uiColor: .systemGroupedBackground)
        }
        return Color(uiColor: .systemBackground)
    }

    private var chromeColorScheme: ColorScheme? {
        guard isOnWebPage, let isDark = webManager.activePageIsDark else { return nil }
        return isDark ? .dark : .light
    }

    private var bottomChromeColorScheme: ColorScheme? {
        guard isOnWebPage, let isDark = webManager.activePageBottomIsDark ?? webManager.activePageIsDark else { return nil }
        return isDark ? .dark : .light
    }

    private var hasBottomDockedBar: Bool {
        !appState.settings.isDesktopWindowMode && appState.settings.toolbarPosition == .bottom && !appState.isSplitViewEnabled && !webManager.isElementPickerActive
    }

    var body: some View {
        ZStack {
            // Full-bleed edge-to-edge safe-zone fill: top half matches webpage top, bottom half matches webpage bottom
            VStack(spacing: 0) {
                chromeBackgroundColor
                bottomChromeBackgroundColor
            }
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.22), value: webManager.activePageThemeColor)
            .animation(.easeInOut(duration: 0.22), value: webManager.activePageBottomColor)

            // Hidden Live Background Tab Host (keeps up to maxBackgroundActiveTabs mounted for YouTube audio & countdown timers)
            if appState.settings.backgroundKeepAliveEnabled {
                BackgroundKeepAliveHostView()
            }

            VStack(spacing: 0) {
                // 1. Top Chrome (Native PC Mode OR Top Bar Mode) — Docked ABOVE WebView
                if appState.settings.isDesktopWindowMode && !appState.isSplitViewEnabled {
                    PCBrowserChromeBarView()
                        .background(chromeBackgroundColor.ignoresSafeArea(edges: .top))
                        .overlay(alignment: .bottom) { NVDivider() }
                        .environment(\.colorScheme, chromeColorScheme ?? currentColorScheme)
                } else if appState.settings.toolbarPosition == .top && !appState.isSplitViewEnabled {
                    if webManager.isToolbarHiddenByScroll && appState.activeTab?.isStartPage == false {
                        TopCompactDomainHeaderView(backgroundColor: chromeBackgroundColor)
                            .environment(\.colorScheme, chromeColorScheme ?? currentColorScheme)
                            .transition(.opacity)
                    } else {
                        UnifiedCompactBarView(onShare: onShare)
                            .padding(.top, 4)
                            .padding(.bottom, 6)
                            .background(chromeBackgroundColor.ignoresSafeArea(edges: .top))
                            .overlay(alignment: .bottom) { NVDivider() }
                            .environment(\.colorScheme, chromeColorScheme ?? currentColorScheme)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }

                // 2. Main Web / Start Page Viewport (NEVER overlapped by top/bottom bars)
                ZStack {
                    if appState.isSplitViewEnabled,
                       let primary = appState.activeTab,
                       let secID = appState.secondaryTabID,
                       let secondary = appState.tabs.first(where: { $0.id == secID }) {
                        SplitViewWorkspaceView(primary: primary, secondary: secondary)
                    } else if let active = appState.activeTab {
                        TabContentSlotView(tab: active)
                            .ignoresSafeArea(edges: hasBottomDockedBar ? [] : .bottom)
                    }

                    if webManager.isLoading && webManager.estimatedProgress < 1.0 && !appState.isSplitViewEnabled {
                        VStack {
                            GeometryReader { geo in
                                Capsule()
                                    .fill(appState.settings.accent.color)
                                    .frame(width: geo.size.width * max(0.06, webManager.estimatedProgress), height: 2.5)
                                    .animation(NVSpring.smooth, value: webManager.estimatedProgress)
                            }
                            .frame(height: 2.5)
                            Spacer()
                        }
                        .allowsHitTesting(false)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // 3. Bottom Chrome — True Docked Bar BELOW WebView (ZERO overlap with website bottom hotbars!)
                if hasBottomDockedBar {
                    if webManager.isToolbarHiddenByScroll && appState.activeTab?.isStartPage == false {
                        BottomCompactDomainFooterView(backgroundColor: bottomChromeBackgroundColor)
                            .environment(\.colorScheme, bottomChromeColorScheme ?? currentColorScheme)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else {
                        UnifiedCompactBarView(onShare: onShare)
                            .padding(.top, 8)
                            .padding(.bottom, 6)
                            .background(bottomChromeBackgroundColor.ignoresSafeArea(edges: .bottom))
                            .overlay(alignment: .top) { NVDivider() }
                            .environment(\.colorScheme, bottomChromeColorScheme ?? currentColorScheme)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            .animation(NVSpring.smooth, value: webManager.isToolbarHiddenByScroll)
        }
    }
}

private struct TopCompactDomainHeaderView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    var backgroundColor: Color = Color(uiColor: .systemBackground)

    var body: some View {
        Button {
            withAnimation(NVSpring.bouncy) {
                webManager.isToolbarHiddenByScroll = false
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: webManager.currentTLS.isSecure ? "lock.fill" : "globe")
                    .font(.system(size: 10, weight: .semibold))
                Text(appState.activeTab?.host.isEmpty == false ? (appState.activeTab?.host ?? "Nvirya") : "Nvirya")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(backgroundColor.ignoresSafeArea(edges: .top))
            .overlay(alignment: .bottom) { NVDivider() }
        }
        .buttonStyle(.plain)
    }
}

/// Safari-style ultra-compact docked bottom domain strip when scrolled down.
/// Sits cleanly BELOW the WKWebView viewport so website bottom hotbars are never obscured.
private struct BottomCompactDomainFooterView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    var backgroundColor: Color = Color(uiColor: .systemBackground)

    var body: some View {
        Button {
            withAnimation(NVSpring.bouncy) {
                webManager.isToolbarHiddenByScroll = false
            }
            HapticsManager.shared.tap()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: webManager.currentTLS.isSecure ? "lock.fill" : "globe")
                    .font(.system(size: 10, weight: .semibold))
                Text(appState.activeTab?.host.isEmpty == false ? (appState.activeTab?.host ?? "Nvirya") : "Nvirya")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.top, 7)
            .padding(.bottom, 4)
            .contentShape(Rectangle())
            .background(backgroundColor.ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) { NVDivider() }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Single Tab Slot

private struct TabContentSlotView: View {
    let tab: BrowserTab
    @EnvironmentObject var webManager: WebViewManager

    var body: some View {
        if tab.isStartPage {
            StartPageView(tab: tab)
        } else {
            WebViewRepresentable(tab: tab, manager: webManager)
        }
    }
}

/// Keeps the most recently used background web tabs (up to `maxBackgroundActiveTabs`) mounted in a
/// 1x1 hidden layer so iOS WebKit does not suspend background YouTube audio or countdown timers.
private struct BackgroundKeepAliveHostView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    private var backgroundTabs: [BrowserTab] {
        let limit = max(0, min(10, appState.settings.maxBackgroundActiveTabs))
        guard limit > 0 else { return [] }
        let excludedIDs: Set<UUID> = {
            var set = Set<UUID>()
            if let active = appState.activeTabID { set.insert(active) }
            if appState.isSplitViewEnabled, let sec = appState.secondaryTabID { set.insert(sec) }
            for fid in appState.floatingTabIDs { set.insert(fid) }
            return set
        }()
        return appState.tabs
            .filter { !$0.isStartPage && !excludedIDs.contains($0.id) }
            .sorted { $0.lastAccessed > $1.lastAccessed }
            .prefix(limit)
            .map { $0 }
    }

    var body: some View {
        ZStack {
            ForEach(backgroundTabs) { tab in
                WebViewRepresentable(tab: tab, manager: webManager)
                    .id(tab.id)
                    .frame(width: 1, height: 1)
            }
        }
        .frame(width: 1, height: 1)
        .opacity(0.001)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Unified Compact Floating Liquid Glass Bar

private struct UnifiedCompactBarView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    let onShare: ([Any]) -> Void

    private var lang: AppLanguage { appState.settings.language }

    private var addressDisplayText: String {
        guard let tab = appState.activeTab else { return L10n.t("search_placeholder", lang: lang) }
        if tab.isStartPage {
            return tab.isPrivate ? L10n.t("private_search", lang: lang) : L10n.t("search_placeholder", lang: lang)
        }
        return tab.host.isEmpty ? tab.urlString : tab.host
    }

    var body: some View {
        HStack(spacing: 8) {
            if webManager.canGoBack || webManager.canGoForward {
                HStack(spacing: 2) {
                    Button { webManager.goBack() } label: {
                        Image(systemName: "chevron.backward")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(width: 32, height: 38)
                            .foregroundStyle(webManager.canGoBack ? Color.primary : Color.secondary.opacity(0.35))
                    }
                    .buttonStyle(NVSpringButtonStyle())
                    .disabled(!webManager.canGoBack)

                    if webManager.canGoForward {
                        Button { webManager.goForward() } label: {
                            Image(systemName: "chevron.forward")
                                .font(.system(size: 15, weight: .semibold))
                                .frame(width: 32, height: 38)
                                .foregroundStyle(Color.primary)
                        }
                        .buttonStyle(NVSpringButtonStyle())
                    }
                }
                .padding(.horizontal, 4)
                .nvGlassCapsule()
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            }

            HStack(spacing: 8) {
                Button {
                    appState.activeSheet = .adBlock
                } label: {
                    Image(systemName: appState.settings.adBlockEnabled ? "shield.lefthalf.filled" : "shield.slash")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(appState.settings.adBlockEnabled ? appState.settings.accent.color : Color.secondary)
                }
                .buttonStyle(NVSpringButtonStyle())

                Button {
                    appState.addressBarTargetTabID = appState.activeTabID
                    appState.activeCover = .addressOverlay
                    HapticsManager.shared.tap()
                } label: {
                    HStack(spacing: 5) {
                        if let active = appState.activeTab, !active.isStartPage {
                            Image(systemName: webManager.currentTLS.isSecure ? "lock.fill" : "exclamationmark.triangle.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(webManager.currentTLS.isSecure ? Color.secondary : Color.orange)
                        } else if appState.isPrivateMode {
                            Image(systemName: "hand.raised.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(Color.purple)
                        }
                        Text(addressDisplayText)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(appState.activeTab?.isStartPage == true ? Color.secondary : Color.primary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if webManager.isLoading {
                    Button { webManager.stopLoading() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(NVSpringButtonStyle())
                } else if appState.activeTab?.isStartPage == false {
                    Menu {
                        Button("Reload", systemImage: "arrow.clockwise") { webManager.reload(bypassCache: false) }
                        Button("Reload Without Cache", systemImage: "arrow.triangle.2.circlepath") { webManager.reload(bypassCache: true) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                    } primaryAction: {
                        webManager.reload(bypassCache: false)
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .nvGlassCapsule()
            .highPriorityGesture(
                DragGesture(minimumDistance: 28)
                    .onEnded { val in
                        guard abs(val.translation.width) > abs(val.translation.height) * 1.4 else { return }
                        let list = appState.visibleTabs
                        guard list.count > 1,
                              let currIdx = list.firstIndex(where: { $0.id == appState.activeTabID }) else { return }
                        if val.translation.width < -32, currIdx + 1 < list.count {
                            withAnimation(NVSpring.bouncy) { appState.activeTabID = list[currIdx + 1].id }
                            HapticsManager.shared.select()
                        } else if val.translation.width > 32, currIdx - 1 >= 0 {
                            withAnimation(NVSpring.bouncy) { appState.activeTabID = list[currIdx - 1].id }
                            HapticsManager.shared.select()
                        }
                    }
            )

            HStack(spacing: 2) {
                Button {
                    if let id = appState.activeTabID { webManager.captureThumbnail(for: id) }
                    appState.activeCover = .tabSwitcher
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(Color.primary, lineWidth: 1.5)
                            .frame(width: 19, height: 19)
                        Text("\(appState.visibleTabs.count)")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                    }
                    .frame(width: 34, height: 38)
                }
                .buttonStyle(NVSpringButtonStyle())

                Button {
                    appState.activeSheet = .pageMenu
                    HapticsManager.shared.tap()
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 40, height: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(NVSpringButtonStyle())
            }
            .padding(.horizontal, 4)
            .nvGlassCapsule()
        }
        .padding(.horizontal, 12)
        .animation(NVSpring.snappy, value: webManager.canGoBack)
    }
}

private struct CompactRestorerPillView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    var body: some View {
        Button {
            withAnimation(NVSpring.bouncy) {
                webManager.isToolbarHiddenByScroll = false
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: webManager.currentTLS.isSecure ? "lock.fill" : "globe")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(appState.activeTab?.host.isEmpty == false ? (appState.activeTab?.host ?? "Nvirya") : "Nvirya")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 16)
            .frame(height: 34)
            .nvGlassCapsule()
        }
        .buttonStyle(NVSpringButtonStyle())
    }
}

// MARK: - Page Actions Menu

private struct PageActionsMenuView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    let onShare: ([Any]) -> Void

    private var lang: AppLanguage { appState.settings.language }

    var body: some View {
        Menu {
            if let tab = appState.activeTab, !tab.isStartPage {
                Section {
                    Button(appState.isBookmarked(tab.urlString) ? "Remove Bookmark" : "Add Bookmark",
                           systemImage: appState.isBookmarked(tab.urlString) ? "bookmark.fill" : "bookmark") {
                        appState.toggleBookmarkForActiveTab()
                    }
                    Button(L10n.t("reading_list", lang: lang), systemImage: "eyeglasses") {
                        Task {
                            let art = await webManager.extractReaderArticle()
                            let txt = art?.blocks.map(\.text).joined(separator: "\n\n")
                            appState.addToReadingList(title: tab.title, urlString: tab.urlString, offlineText: txt)
                        }
                    }
                    Button("Reader Mode", systemImage: "doc.plaintext") {
                        Task {
                            _ = await webManager.extractReaderArticle()
                            appState.activeSheet = .reader
                        }
                    }
                    Button(tab.isDarkModeInjected ? "Disable Dark Mode" : "Dark Mode Injection", systemImage: "moon.stars") {
                        webManager.toggleDarkModeInjection(for: tab.id)
                    }
                }

                Section("Share & QR") {
                    Button("Share Page", systemImage: "square.and.arrow.up") {
                        if let url = tab.url { onShare([tab.title, url]) }
                    }
                    Button("Copy Clean URL", systemImage: "link") {
                        if let url = tab.url {
                            let cleaned = appState.adBlock.cleanURL(url).url.absoluteString
                            appState.copyToClipboard(cleaned, sourceHost: tab.host)
                            appState.showToast("Clean URL copied")
                        }
                    }
                    Button(L10n.t("qr_code", lang: lang), systemImage: "qrcode") {
                        appState.activeSheet = .qrGenerator(tab.urlString)
                    }
                    Button("Translate Page", systemImage: "character.bubble") {
                        if let encoded = tab.urlString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                           let trURL = URL(string: "https://translate.google.com/translate?sl=auto&tl=vi&u=\(encoded)") {
                            webManager.load(url: trURL, in: tab.id)
                        }
                    }
                    Button("Quick Translate Selection", systemImage: "text.bubble") {
                        Task {
                            let sel = await webManager.executeJS("window.getSelection ? window.getSelection().toString() : ''")
                            appState.activeSheet = .quickTranslate(sel.isEmpty ? tab.title : sel)
                        }
                    }
                    Button("Open in External App", systemImage: "arrow.up.forward.app") {
                        if let url = tab.url { UIApplication.shared.open(url) }
                    }
                }

                Section("Capture & Export") {
                    Button("Page Screenshot", systemImage: "camera.viewfinder") {
                        Task {
                            if let img = await webManager.captureVisibleScreenshot() {
                                UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil)
                                appState.showToast("Screenshot saved to Photos")
                            }
                        }
                    }
                    Button("Full-Page PDF Export", systemImage: "doc.richtext") {
                        Task {
                            if let data = await webManager.captureFullPagePDFData(),
                               let fileURL = appState.downloads.saveExportedData(data, filename: "\(tab.host.isEmpty ? "page" : tab.host).pdf", mime: "application/pdf") {
                                onShare([fileURL])
                            }
                        }
                    }
                    Button("Export Web Archive", systemImage: "archivebox") {
                        Task {
                            if let url = await webManager.exportWebArchive() { onShare([url]) }
                        }
                    }
                }

                Section("Tools") {
                    Button(tab.devicePreset.isDesktop ? "Force Mobile Site" : "Force Desktop Site",
                           systemImage: tab.devicePreset.isDesktop ? "iphone" : "desktopcomputer") {
                        webManager.applyDevicePreset(tab.devicePreset.isDesktop ? .iPhoneSafari : .macSafari, for: tab.id)
                    }
                    Button("Element Picker", systemImage: "eyedropper") { webManager.startElementPicker() }
                    Button("Media & Images", systemImage: "play.square.stack") {
                        Task { await webManager.refreshDevToolsSnapshot() }
                        appState.activeSheet = .mediaPanel
                    }
                    Button("Website Inspector", systemImage: "magnifyingglass.circle") { appState.activeSheet = .websiteInspector }
                    Button("Site Notes", systemImage: "note.text") { appState.activeSheet = .siteNotes }
                    Button("Site Profile", systemImage: "slider.horizontal.3") { appState.activeSheet = .siteProfiles }
                }
            }

            Section("Workspace") {
                Button(appState.settings.isDesktopWindowMode ? L10n.t("pc_mode_on", lang: lang) : L10n.t("desktop_mode", lang: lang),
                       systemImage: "desktopcomputer") {
                    appState.toggleDesktopWindowMode()
                }
                Button(appState.isSplitViewEnabled ? L10n.t("exit_split", lang: lang) : L10n.t("split_view", lang: lang),
                       systemImage: "rectangle.split.2x1") {
                    withAnimation(NVSpring.bouncy) {
                        if appState.isSplitViewEnabled {
                            appState.isSplitViewEnabled = false
                        } else {
                            appState.secondaryTabID = appState.visibleTabs.first(where: { $0.id != appState.activeTabID })?.id ?? appState.createNewTab(inBackground: true).id
                            appState.isSplitViewEnabled = true
                        }
                    }
                }
                Button(L10n.t("commands", lang: lang), systemImage: "command") { appState.activeSheet = .commandPalette }
                Button("Developer Tools", systemImage: "hammer") { appState.activeSheet = .devTools }
                Button(L10n.t("downloads", lang: lang), systemImage: "arrow.down.circle") { appState.activeSheet = .downloads }
                Button(L10n.t("bookmarks", lang: lang), systemImage: "book") { appState.activeSheet = .bookmarks }
                Button("Userscripts", systemImage: "scroll") { appState.activeSheet = .userscripts }
                Button("Clipboard Helper", systemImage: "doc.on.clipboard") { appState.activeSheet = .clipboardHelper }
                Button(L10n.t("settings", lang: lang), systemImage: "gearshape") { appState.activeSheet = .settings }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.primary)
        }
    }
}

// MARK: - Dual-Pane Split View Workspace (Auto Top/Bottom in Portrait, Left/Right in Landscape)

private struct SplitViewWorkspaceView: View {
    let primary: BrowserTab
    let secondary: BrowserTab
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    /// nil = auto (Top/Bottom in Portrait, Left/Right in Landscape); true = force horizontal; false = force vertical
    @State private var forceHorizontal: Bool? = nil

    private var lang: AppLanguage { appState.settings.language }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let useSideBySide = forceHorizontal ?? isLandscape

            VStack(spacing: 0) {
                Group {
                    if useSideBySide {
                        HStack(spacing: 0) {
                            splitPaneColumn(tab: primary, isPrimary: true)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipped()
                            Rectangle()
                                .fill(Color.primary.opacity(0.16))
                                .frame(width: 1.5)
                            splitPaneColumn(tab: secondary, isPrimary: false)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipped()
                        }
                    } else {
                        VStack(spacing: 0) {
                            splitPaneColumn(tab: primary, isPrimary: true)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipped()
                            Rectangle()
                                .fill(Color.primary.opacity(0.16))
                                .frame(height: 1.5)
                            splitPaneColumn(tab: secondary, isPrimary: false)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipped()
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Clean Single-Line Split View Control Bar (Zero 2-line wrap, full-bleed bottom safe area)
                HStack(spacing: 8) {
                    Button {
                        appState.toggleDesktopWindowMode()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "desktopcomputer")
                            Text(appState.settings.isDesktopWindowMode ? "PC: ON" : "PC")
                        }
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(appState.settings.isDesktopWindowMode ? appState.settings.accent.color : Color.secondary.opacity(0.15), in: Capsule())
                        .foregroundStyle(appState.settings.isDesktopWindowMode ? Color.white : Color.primary)
                    }
                    .buttonStyle(NVSpringButtonStyle())

                    Button {
                        withAnimation(NVSpring.bouncy) {
                            forceHorizontal = !useSideBySide
                        }
                        HapticsManager.shared.select()
                    } label: {
                        Image(systemName: useSideBySide ? "rectangle.split.1x2" : "rectangle.split.2x1")
                            .font(.caption.weight(.semibold))
                            .frame(width: 34, height: 32)
                            .background(Color.secondary.opacity(0.14), in: Circle())
                            .foregroundStyle(.primary)
                    }
                    .buttonStyle(NVSpringButtonStyle())

                    Button {
                        withAnimation(NVSpring.bouncy) {
                            let tmp = appState.activeTabID
                            appState.activeTabID = appState.secondaryTabID
                            appState.secondaryTabID = tmp
                        }
                        HapticsManager.shared.select()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: useSideBySide ? "arrow.left.arrow.right" : "arrow.up.arrow.down")
                            Text(L10n.t("swap", lang: lang))
                        }
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(Color.secondary.opacity(0.14), in: Capsule())
                        .foregroundStyle(.primary)
                    }
                    .buttonStyle(NVSpringButtonStyle())

                    Spacer(minLength: 4)

                    Button {
                        if let id = appState.activeTabID { webManager.captureThumbnail(for: id) }
                        appState.activeCover = .tabSwitcher
                    } label: {
                        Image(systemName: "square.on.square")
                            .font(.caption.weight(.semibold))
                            .frame(width: 34, height: 32)
                            .background(Color.secondary.opacity(0.14), in: Circle())
                            .foregroundStyle(.primary)
                    }
                    .buttonStyle(NVSpringButtonStyle())

                    Button {
                        withAnimation(NVSpring.bouncy) { appState.isSplitViewEnabled = false }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "xmark")
                            Text(L10n.t("exit_split", lang: lang))
                        }
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(Color.red.opacity(0.15), in: Capsule())
                        .foregroundStyle(Color.red)
                    }
                    .buttonStyle(NVSpringButtonStyle())
                }
                .padding(.horizontal, 12)
                .padding(.top, 7)
                .padding(.bottom, 6)
                .background(Color(uiColor: .systemBackground).ignoresSafeArea(edges: .bottom))
                .overlay(alignment: .top) { NVDivider() }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func splitPaneColumn(tab: BrowserTab, isPrimary: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Button { webManager.goBack(tabID: tab.id) } label: {
                    Image(systemName: "chevron.backward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(webManager.canGoBack(tabID: tab.id) ? Color.primary : Color.secondary.opacity(0.35))
                        .frame(width: 24, height: 28)
                }
                .buttonStyle(.plain)

                Button {
                    appState.addressBarTargetTabID = tab.id
                    appState.activeCover = .addressOverlay
                    HapticsManager.shared.tap()
                } label: {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(isPrimary ? appState.settings.accent.color : Color.secondary.opacity(0.4))
                            .frame(width: 6, height: 6)
                        Text(tab.isStartPage ? L10n.t("search_placeholder", lang: lang) : (tab.host.isEmpty ? tab.urlString : tab.host))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(tab.isStartPage ? Color.secondary : Color.primary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 28)
                    .background(Color.secondary.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)

                if !tab.isStartPage {
                    Button { webManager.reload(tabID: tab.id) } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 28)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .background(Color(uiColor: .secondarySystemBackground))
            .overlay(alignment: .bottom) { NVDivider() }

            TabContentSlotView(tab: tab)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: - 120fps Zero-Lag Adaptive Start Page (Mobile + Native PC Mode + Long-Press Delete)

private struct StartPageView: View {
    let tab: BrowserTab
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @State private var showAddShortcutAlert: Bool = false
    @State private var newShortcutTitle: String = ""
    @State private var newShortcutURL: String = ""

    private var lang: AppLanguage { appState.settings.language }
    private func tr(_ key: String) -> String { L10n.t(key, lang: lang) }
    private var isPC: Bool { appState.settings.isDesktopWindowMode }

    private var cardSurfaceColor: Color {
        appState.homeBackgroundImage != nil
            ? Color(uiColor: .secondarySystemGroupedBackground).opacity(0.90)
            : Color(uiColor: .secondarySystemGroupedBackground)
    }

    var body: some View {
        GeometryReader { geo in
            let isNarrow = geo.size.width < 280
            let hPad: CGFloat = isNarrow ? 10 : 18
            let favColumns = isNarrow ? 2 : (isPC ? 6 : 4)
            let tileSize: CGFloat = isNarrow ? 44 : (isPC ? 46 : 56)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: isPC || isNarrow ? 14 : 18) {
                    // Brand Header (Single-line safe even in narrow split panes)
                    HStack(alignment: .center, spacing: isNarrow ? 7 : 10) {
                        Image("LaunchLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: isNarrow ? 28 : (isPC ? 32 : 40), height: isNarrow ? 28 : (isPC ? 32 : 40))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(tab.isPrivate ? tr("private") : "Nvirya")
                                .font(.system(size: isNarrow ? 17 : (isPC ? 21 : 27), weight: .bold, design: .rounded))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            if !isNarrow {
                                Text(tab.isPrivate ? tr("private_session") : (isPC ? tr("pc_mode_on") : tr("native_browser")))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                        }
                        Spacer(minLength: 4)
                        HStack(spacing: isNarrow ? 6 : 8) {
                            Button {
                                appState.toggleDesktopWindowMode()
                                appState.restartInterfaceForPCMode()
                            } label: {
                                Image(systemName: isPC ? "desktopcomputer" : "iphone")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(isPC ? appState.settings.accent.color : Color.primary)
                                    .frame(width: isNarrow ? 30 : (isPC ? 32 : 36), height: isNarrow ? 30 : (isPC ? 32 : 36))
                                    .background(cardSurfaceColor, in: Circle())
                                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6))
                            }
                            .buttonStyle(NVSpringButtonStyle())

                            Button { appState.activeSheet = .settings } label: {
                                Image(systemName: "gearshape.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .frame(width: isNarrow ? 30 : (isPC ? 32 : 36), height: isNarrow ? 30 : (isPC ? 32 : 36))
                                    .background(cardSurfaceColor, in: Circle())
                                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6))
                            }
                            .buttonStyle(NVSpringButtonStyle())
                        }
                    }
                    .padding(.horizontal, hPad)
                    .padding(.top, isPC || isNarrow ? 10 : 14)

                // Inline Quick Search Capsule (Zero-Lag GPU-Flat Surface)
                Button {
                    appState.addressBarTargetTabID = tab.id
                    appState.activeCover = .addressOverlay
                    HapticsManager.shared.tap()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(appState.settings.accent.color)
                        Text(tab.isPrivate ? tr("private_search") : tr("search_placeholder"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "qrcode.viewfinder")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 15)
                    .frame(height: isPC ? 38 : 46)
                    .background(cardSurfaceColor, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6))
                }
                .buttonStyle(NVSpringButtonStyle(scale: 0.98))
                .padding(.horizontal, 18)

                // Nvirya Shield 3-Metric Privacy Card
                Button { appState.activeSheet = .adBlock } label: {
                    VStack(spacing: 8) {
                        HStack {
                            Image(systemName: "shield.lefthalf.filled")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(appState.settings.accent.color)
                            Text(tr("shield_title"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        HStack(spacing: 8) {
                            miniMetric(value: "\(appState.adBlock.blockedNetworkCount)", label: tr("shield_stats_network"))
                            miniMetric(value: "\(appState.adBlock.hiddenCosmeticCount)", label: tr("shield_stats_hidden"))
                            miniMetric(value: "\(appState.adBlock.cleanedTrackingURLCount)", label: tr("cleaned"))
                        }
                    }
                    .padding(isPC ? 11 : 14)
                    .background(cardSurfaceColor, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.6))
                }
                .buttonStyle(NVSpringButtonStyle(scale: 0.98))
                .padding(.horizontal, 18)

                // Favorites Grid with Cached Real Favicons + Long-Press Delete
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(tr("favorites"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            showAddShortcutAlert = true
                        } label: {
                            Label(tr("add_favorite"), systemImage: "plus")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(appState.settings.accent.color)
                        }
                    }
                    .padding(.horizontal, 18)

                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: isPC ? 10 : 12), count: favColumns),
                        spacing: isPC ? 12 : 14
                    ) {
                        ForEach(appState.shortcuts) { item in
                            Button {
                                if let url = URL(string: item.urlString) {
                                    webManager.load(url: url, in: tab.id)
                                }
                            } label: {
                                VStack(spacing: 6) {
                                    WebsiteFaviconView(
                                        urlString: item.urlString,
                                        fallbackSymbol: item.systemImage,
                                        size: isPC ? 24 : 28,
                                        tint: appState.settings.accent.color
                                    )
                                    .frame(width: tileSize, height: tileSize)
                                    .background(cardSurfaceColor, in: RoundedRectangle(cornerRadius: isPC ? 13 : 16, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: isPC ? 13 : 16, style: .continuous)
                                            .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.6)
                                    )

                                    Text(item.title)
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                }
                            }
                            .buttonStyle(NVSpringButtonStyle(scale: 0.92))
                            .contextMenu {
                                Button {
                                    if let url = URL(string: item.urlString) {
                                        let nt = appState.createNewTab(urlString: url.absoluteString, inBackground: false, isPrivate: tab.isPrivate)
                                        webManager.load(url: url, in: nt.id)
                                    }
                                } label: {
                                    Label(tr("open_in_new_tab"), systemImage: "plus.square.on.square")
                                }
                                Button(role: .destructive) {
                                    appState.removeShortcut(id: item.id)
                                } label: {
                                    Label(tr("delete_favorite"), systemImage: "trash")
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                }

                // Zero-Shadow Clean Quick Access Strip (Zero Clipped Shadow!)
                VStack(alignment: .leading, spacing: 8) {
                    Text(tr("quick_access"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 18)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 9) {
                            quickAccessPill(title: tr("bookmarks"), count: appState.bookmarks.count, icon: "book.fill") {
                                appState.activeSheet = .bookmarks
                            }
                            quickAccessPill(title: tr("reading_list"), count: appState.readingList.count, icon: "eyeglasses") {
                                appState.activeSheet = .bookmarks
                            }
                            quickAccessPill(title: tr("downloads"), count: appState.downloads.downloads.count, icon: "arrow.down.circle.fill") {
                                appState.activeSheet = .downloads
                            }
                            quickAccessPill(title: tr("commands"), count: nil, icon: "command") {
                                appState.activeSheet = .commandPalette
                            }
                            quickAccessPill(title: tr("split_view"), count: nil, icon: "rectangle.split.2x1") {
                                withAnimation(NVSpring.bouncy) {
                                    appState.secondaryTabID = appState.visibleTabs.first(where: { $0.id != appState.activeTabID })?.id ?? appState.createNewTab(inBackground: true).id
                                    appState.isSplitViewEnabled = true
                                }
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 2)
                    }
                }

                // Recently Visited Card (Hidden in Private Tabs, Long-Press to Delete!)
                if !tab.isPrivate && !appState.history.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(tr("recently_visited"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        VStack(spacing: 0) {
                            ForEach(Array(appState.history.prefix(5).enumerated()), id: \.element.id) { idx, item in
                                Button {
                                    if let url = URL(string: item.urlString) {
                                        webManager.load(url: url, in: tab.id)
                                    }
                                } label: {
                                    HStack(spacing: 12) {
                                        WebsiteFaviconView(urlString: item.urlString, size: 22, tint: appState.settings.accent.color)
                                            .frame(width: 30, height: 30)
                                            .background(Color.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(item.title)
                                                .font(.subheadline.weight(.medium))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            Text(URL(string: item.urlString)?.host ?? item.urlString)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        Image(systemName: "arrow.up.right")
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button {
                                        if let url = URL(string: item.urlString) {
                                            let nt = appState.createNewTab(urlString: url.absoluteString, inBackground: false, isPrivate: false)
                                            webManager.load(url: url, in: nt.id)
                                        }
                                    } label: {
                                        Label(tr("open_in_new_tab"), systemImage: "plus.square.on.square")
                                    }
                                    Button {
                                        appState.copyToClipboard(item.urlString, sourceHost: URL(string: item.urlString)?.host ?? "")
                                        appState.showToast(tr("copy_url"))
                                    } label: {
                                        Label(tr("copy_url"), systemImage: "doc.on.doc")
                                    }
                                    Button(role: .destructive) {
                                        appState.removeHistoryItem(id: item.id)
                                    } label: {
                                        Label(tr("remove_from_recent"), systemImage: "trash")
                                    }
                                }

                                if idx < min(4, appState.history.count - 1) {
                                    NVDivider().padding(.leading, 56)
                                }
                            }
                        }
                        .background(cardSurfaceColor, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.6))
                    }
                    .padding(.horizontal, 18)
                }
            }
            .frame(maxWidth: isPC ? 740 : .infinity, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 28)
        }
        .background {
            if let bg = appState.homeBackgroundImage {
                GeometryReader { geo in
                    Image(uiImage: bg)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .overlay(Color(uiColor: .systemBackground).opacity(0.32))
                }
                .ignoresSafeArea()
            } else {
                Color(uiColor: .systemGroupedBackground)
                    .ignoresSafeArea()
            }
        }
        }
        .alert(tr("add_favorite"), isPresented: $showAddShortcutAlert) {
            TextField("Title (e.g. Nvirya)", text: $newShortcutTitle)
            TextField("https://...", text: $newShortcutURL)
            Button("Add") {
                let t = newShortcutTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                var u = newShortcutURL.trimmingCharacters(in: .whitespacesAndNewlines)
                if !u.isEmpty && !u.hasPrefix("http") { u = "https://\(u)" }
                if !t.isEmpty && !u.isEmpty {
                    appState.shortcuts.append(QuickShortcut(title: t, urlString: u, systemImage: "globe"))
                    appState.saveState()
                }
                newShortcutTitle = ""
                newShortcutURL = ""
            }
            Button(tr("cancel"), role: .cancel) {}
        }
    }

    private func miniMetric(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.subheadline.bold().monospacedDigit())
                .foregroundStyle(.primary)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func quickAccessPill(title: String, count: Int?, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.subheadline)
                    .foregroundStyle(appState.settings.accent.color)
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                if let count, count > 0 {
                    Text("\(count)")
                        .font(.caption2.bold().monospacedDigit())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(appState.settings.accent.color.opacity(0.16), in: Capsule())
                        .foregroundStyle(appState.settings.accent.color)
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(cardSurfaceColor, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6))
        }
        .buttonStyle(NVSpringButtonStyle(scale: 0.95))
    }
}

// MARK: - Element Picker Bar & Floating Buttons

private struct ElementPickerBarView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "eyedropper.halffull")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(appState.settings.accent.color)
                Text(webManager.pickerSelectedSelector.isEmpty ? "Tap any element on page" : webManager.pickerSelectedSelector)
                    .font(.caption.monospaced())
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                HStack(spacing: 0) {
                    Button { webManager.stepPickerDepth(-1) } label: {
                        Image(systemName: "minus").font(.caption.bold()).frame(width: 34, height: 32)
                    }
                    .buttonStyle(NVSpringButtonStyle())

                    Text("L\(webManager.pickerDepth)")
                        .font(.caption2.bold().monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 24)

                    Button { webManager.stepPickerDepth(1) } label: {
                        Image(systemName: "plus").font(.caption.bold()).frame(width: 34, height: 32)
                    }
                    .buttonStyle(NVSpringButtonStyle())
                }
                .background(Color.secondary.opacity(0.14), in: Capsule())

                Spacer(minLength: 4)

                Button("Cancel") { webManager.stopElementPicker() }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .frame(height: 34)

                Button("Hide") { webManager.confirmPickerRule() }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16)
                    .frame(height: 34)
                    .background(webManager.pickerSelectedSelector.isEmpty ? Color.secondary.opacity(0.3) : appState.settings.accent.color, in: Capsule())
                    .foregroundStyle(.white)
                    .disabled(webManager.pickerSelectedSelector.isEmpty)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .nvGlassCard(cornerRadius: 22)
    }
}

private struct FloatingButtonsOverlayView: View {
    @EnvironmentObject var appState: AppState
    @State private var fabExpanded: Bool = false

    var body: some View {
        VStack {
            Spacer()
            HStack {
                if appState.settings.showDevToolsFloatingButton {
                    Button { appState.activeSheet = .devTools } label: {
                        Image(systemName: "hammer.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 40, height: 40)
                            .nvGlassCapsule()
                    }
                    .buttonStyle(NVSpringButtonStyle())
                }
                Spacer()
                if appState.settings.showFloatingActionButton {
                    VStack(spacing: 8) {
                        if fabExpanded {
                            Button {
                                fabExpanded = false
                                appState.activeSheet = .commandPalette
                            } label: {
                                Image(systemName: "command").font(.subheadline).frame(width: 38, height: 38).nvGlassCapsule()
                            }
                            .buttonStyle(NVSpringButtonStyle())
                            .transition(.scale.combined(with: .opacity))

                            Button {
                                fabExpanded = false
                                _ = appState.createNewTab()
                            } label: {
                                Image(systemName: "plus").font(.subheadline).frame(width: 38, height: 38).nvGlassCapsule()
                            }
                            .buttonStyle(NVSpringButtonStyle())
                            .transition(.scale.combined(with: .opacity))
                        }
                        Button {
                            withAnimation(NVSpring.bouncy) { fabExpanded.toggle() }
                        } label: {
                            Image(systemName: fabExpanded ? "xmark" : "command")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(appState.settings.accent.color, in: Circle())
                                .shadow(color: appState.settings.accent.color.opacity(0.3), radius: 8, y: 4)
                        }
                        .buttonStyle(NVSpringButtonStyle())
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, appState.settings.toolbarPosition == .bottom ? 66 : 16)
        }
    }
}

struct IdentifiableString: Identifiable {
    let id = UUID()
    let value: String
}

struct IdentifiableURL: Identifiable {
    let id = UUID()
    let url: URL
}

struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}


// MARK: - Native PC Browser Chrome (Desktop Tab Strip + Desktop Navigation Bar)

private struct PCBrowserChromeBarView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    private var lang: AppLanguage { appState.settings.language }
    private var zoomPercent: Int { Int((appState.currentZoom(for: appState.activeTab) * 100).rounded()) }

    var body: some View {
        VStack(spacing: 0) {
            // Row 1: Native Desktop Horizontal Tab Strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(appState.visibleTabs) { tab in
                        let isActive = tab.id == appState.activeTabID
                        HStack(spacing: 6) {
                            if tab.isStartPage {
                                Image(systemName: tab.isPrivate ? "hand.raised.fill" : "safari")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(tab.isPrivate ? Color.purple : appState.settings.accent.color)
                            } else {
                                WebsiteFaviconView(
                                    urlString: tab.urlString,
                                    fallbackSymbol: "globe",
                                    size: 14,
                                    tint: appState.settings.accent.color
                                )
                            }

                            Text(tab.title.isEmpty ? L10n.t("start_page", lang: lang) : tab.title)
                                .font(.system(size: 11.5, weight: isActive ? .semibold : .regular))
                                .lineLimit(1)
                                .frame(maxWidth: 118, alignment: .leading)

                            Button {
                                webManager.removeWebView(for: tab.id)
                                appState.closeTab(id: tab.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 18, height: 18)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            isActive ? Color(uiColor: .systemBackground) : Color.secondary.opacity(0.10),
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(isActive ? appState.settings.accent.color.opacity(0.45) : Color.clear, lineWidth: 1)
                        )
                        .onTapGesture {
                            withAnimation(NVSpring.snappy) {
                                appState.activeTabID = tab.id
                            }
                            HapticsManager.shared.select()
                        }
                    }

                    Button {
                        _ = appState.createNewTab()
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: 26, height: 26)
                            .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(NVSpringButtonStyle())
                }
                .padding(.horizontal, 8)
                .padding(.top, 4)
                .padding(.bottom, 4)
            }

            NVDivider()

            // Row 2: Compact Desktop Navigation & Tools Toolbar
            HStack(spacing: 6) {
                Button { webManager.goBack() } label: {
                    Image(systemName: "chevron.backward")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .foregroundStyle(webManager.canGoBack ? Color.primary : Color.secondary.opacity(0.35))
                }
                .disabled(!webManager.canGoBack)

                Button { webManager.goForward() } label: {
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .foregroundStyle(webManager.canGoForward ? Color.primary : Color.secondary.opacity(0.35))
                }
                .disabled(!webManager.canGoForward)

                Button {
                    if webManager.isLoading { webManager.stopLoading() } else { webManager.reload() }
                } label: {
                    Image(systemName: webManager.isLoading ? "xmark" : "arrow.clockwise")
                        .font(.system(size: 12.5, weight: .semibold))
                        .frame(width: 28, height: 28)
                }

                // Desktop Omnibox Address Bar
                HStack(spacing: 6) {
                    Button { appState.activeSheet = .adBlock } label: {
                        HStack(spacing: 3) {
                            Image(systemName: appState.settings.adBlockEnabled ? "shield.lefthalf.filled" : "shield.slash")
                                .font(.system(size: 11.5, weight: .semibold))
                            if appState.adBlock.totalBlockedCount > 0 {
                                Text("\(appState.adBlock.totalBlockedCount)")
                                    .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                            }
                        }
                        .foregroundStyle(appState.settings.adBlockEnabled ? appState.settings.accent.color : Color.secondary)
                    }
                    .buttonStyle(.plain)

                    Button {
                        appState.addressBarTargetTabID = appState.activeTabID
                        appState.activeCover = .addressOverlay
                    } label: {
                        HStack(spacing: 4) {
                            if let active = appState.activeTab, !active.isStartPage {
                                Image(systemName: webManager.currentTLS.isSecure ? "lock.fill" : "exclamationmark.triangle.fill")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(webManager.currentTLS.isSecure ? Color.secondary : Color.orange)
                            }
                            Text(appState.activeTab?.isStartPage == false ? (appState.activeTab?.host.isEmpty == false ? (appState.activeTab?.host ?? "") : (appState.activeTab?.urlString ?? "")) : L10n.t("search_placeholder", lang: lang))
                                .font(.system(size: 12.5))
                                .foregroundStyle(appState.activeTab?.isStartPage == true ? Color.secondary : Color.primary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    // Quick Zoom Pill
                    Button {
                        appState.activeSheet = .pageMenu
                    } label: {
                        Text("\(zoomPercent)%")
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.14), in: Capsule())
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 9)
                .frame(height: 30)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                // Quick Desktop Tool Buttons
                if let tab = appState.activeTab {
                    Button {
                        appState.popOutToFloatingBubble(tabID: tab.id)
                    } label: {
                        Image(systemName: "bubble.left.and.bubble.right")
                            .font(.system(size: 12.5, weight: .semibold))
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(NVSpringButtonStyle())
                }

                Button {
                    withAnimation(NVSpring.bouncy) {
                        appState.secondaryTabID = appState.visibleTabs.first(where: { $0.id != appState.activeTabID })?.id ?? appState.createNewTab(inBackground: true).id
                        appState.isSplitViewEnabled = true
                    }
                } label: {
                    Image(systemName: "rectangle.split.2x1")
                        .font(.system(size: 12.5, weight: .semibold))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(NVSpringButtonStyle())

                Button {
                    appState.activeSheet = .pageMenu
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(NVSpringButtonStyle())
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
        }
    }
}

// MARK: - Interactive Redirect / Popup Notice Banner (from v12_0_0.js UX)

private struct RedirectPromptBannerView: View {
    let request: RedirectPromptRequest
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    private var lang: AppLanguage { appState.settings.language }
    private func tr(_ key: String) -> String { L10n.t(key, lang: lang) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: request.kind == "popup" ? "rectangle.badge.xmark" : "arrow.uturn.right.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)

                VStack(alignment: .leading, spacing: 1) {
                    Text(request.kind == "popup" ? tr("blocked_popup") : tr("blocked_redirect"))
                        .font(.caption.weight(.bold))
                    Text(request.targetURL.host ?? request.targetURL.absoluteString)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Button {
                    withAnimation(NVSpring.snappy) {
                        appState.activeRedirectPrompt = nil
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 26, height: 26)
                        .background(Color.secondary.opacity(0.14), in: Circle())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                Button {
                    let target = request.targetURL
                    let isPriv = appState.tabs.first(where: { $0.id == request.tabID })?.isPrivate ?? appState.isPrivateMode
                    withAnimation(NVSpring.snappy) {
                        appState.activeRedirectPrompt = nil
                    }
                    let newTab = appState.createNewTab(urlString: target.absoluteString, isPrivate: isPriv)
                    webManager.load(url: target, in: newTab.id)
                } label: {
                    Text(tr("open_link"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(appState.settings.accent.color, in: Capsule())
                }
                .buttonStyle(NVSpringButtonStyle())

                if !request.sourceHost.isEmpty {
                    Button {
                        let target = request.targetURL
                        let isPriv = appState.tabs.first(where: { $0.id == request.tabID })?.isPrivate ?? appState.isPrivateMode
                        appState.allowRedirectHost(request.sourceHost)
                        let newTab = appState.createNewTab(urlString: target.absoluteString, isPrivate: isPriv)
                        webManager.load(url: target, in: newTab.id)
                    } label: {
                        Text(tr("allow_host"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.secondary.opacity(0.15), in: Capsule())
                    }
                    .buttonStyle(NVSpringButtonStyle())
                }
                Spacer()
            }
        }
        .padding(12)
        .nvGlassCard(cornerRadius: 16, interactive: true)
    }
}
