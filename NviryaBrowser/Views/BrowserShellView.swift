import SwiftUI
import UIKit

/// Root browser container decomposed into lean child views (`StartPageView`, `BrowserToolbarView`,
/// `PageMenuSheetView`). Keeps a single `.sheet(item:)` and `.fullScreenCover(item:)` router.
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
                .transition(.move(edge: .bottom).combined(with: .scale(scale: 0.94)))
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
                .transition(.move(edge: .bottom).combined(with: .scale(scale: 0.94)))
                .zIndex(55)
            }

            if let toast = appState.toastMessage {
                VStack {
                    Text(toast)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .nvGlassCapsule(interactive: false)
                        .padding(.top, 10)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .scale(scale: 0.92)))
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
            case .tabSwitcher: TabSwitcherView()
            case .addressOverlay: AddressBarOverlayView()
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
        case .account: AccountSheetView()
        case .privacyNotice: PrivacyNoticeDocumentView()
        case .termsOfUse: TermsOfUseDocumentView()
        }
    }
}

// MARK: - Security & Download Alerts

private struct BrowserSecurityAlertsModifier: ViewModifier {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    func body(content: Content) -> some View {
        content
            .alert(
                "Safe Browsing",
                isPresented: Binding(
                    get: { webManager.safeBrowsingWarning != nil },
                    set: { if !$0 { webManager.safeBrowsingWarning = nil } }
                ),
                presenting: webManager.safeBrowsingWarning
            ) { warning in
                Button("Back", role: .cancel) { webManager.safeBrowsingWarning = nil }
                Button("Open Anyway", role: .destructive) {
                    appState.settings.safeBrowsingEnabled = false
                    webManager.load(url: warning.url, in: warning.tabID)
                    appState.settings.safeBrowsingEnabled = true
                    webManager.safeBrowsingWarning = nil
                }
            } message: { warning in
                Text("\(warning.url.host ?? warning.url.absoluteString)\n\(warning.reason)")
            }
            .alert(
                "Download Warning",
                isPresented: Binding(
                    get: { appState.downloads.pendingRiskyDownload != nil },
                    set: { if !$0 { appState.downloads.pendingRiskyDownload = nil } }
                ),
                presenting: appState.downloads.pendingRiskyDownload
            ) { item in
                Button("Cancel", role: .cancel) { appState.downloads.pendingRiskyDownload = nil }
                Button("Download", role: .destructive) {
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

// MARK: - Main Canvas (Edge-to-Edge Adaptive Safe Zones + Docked Bars)

private struct BrowserCanvasView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.colorScheme) private var currentColorScheme
    let onShare: ([Any]) -> Void

    private var isOnWebPage: Bool {
        appState.activeTab?.isStartPage == false && !appState.isSplitViewEnabled
    }

    private var chromeBackgroundColor: Color {
        if isOnWebPage, let uiColor = webManager.activePageThemeColor {
            return Color(uiColor: uiColor)
        }
        if appState.activeTab?.isStartPage == true {
            return appState.activeTab?.isPrivate == true ? NVColor.privateCanvas : NVColor.canvas
        }
        return NVColor.bar
    }

    private var bottomChromeBackgroundColor: Color {
        if isOnWebPage, let uiColor = webManager.activePageBottomColor ?? webManager.activePageThemeColor {
            return Color(uiColor: uiColor)
        }
        if appState.activeTab?.isStartPage == true {
            return appState.activeTab?.isPrivate == true ? NVColor.privateCanvas : NVColor.bar
        }
        return NVColor.bar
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
        !appState.settings.isDesktopWindowMode
            && appState.settings.toolbarPosition == .bottom
            && !appState.isSplitViewEnabled
            && !webManager.isElementPickerActive
    }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                chromeBackgroundColor
                bottomChromeBackgroundColor
            }
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.22), value: webManager.activePageThemeColor)
            .animation(.easeInOut(duration: 0.22), value: webManager.activePageBottomColor)

            if appState.settings.backgroundKeepAliveEnabled {
                BackgroundKeepAliveHostView()
            }

            VStack(spacing: 0) {
                if appState.settings.isDesktopWindowMode && !appState.isSplitViewEnabled {
                    PCBrowserChromeBarView()
                        .background(chromeBackgroundColor.ignoresSafeArea(edges: .top))
                        .overlay(alignment: .bottom) { NVDivider() }
                        .environment(\.colorScheme, chromeColorScheme ?? currentColorScheme)
                } else if appState.settings.toolbarPosition == .top && !appState.isSplitViewEnabled {
                    if webManager.isToolbarHiddenByScroll && appState.activeTab?.isStartPage == false {
                        CompactDomainStripView(isTop: true, backgroundColor: chromeBackgroundColor)
                            .environment(\.colorScheme, chromeColorScheme ?? currentColorScheme)
                            .transition(.opacity)
                    } else {
                        BrowserToolbarView(onShare: onShare)
                            .padding(.top, 4)
                            .padding(.bottom, 6)
                            .background(chromeBackgroundColor.ignoresSafeArea(edges: .top))
                            .overlay(alignment: .bottom) { NVDivider() }
                            .environment(\.colorScheme, chromeColorScheme ?? currentColorScheme)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }

                ZStack {
                    if appState.isSplitViewEnabled,
                       let primary = appState.activeTab,
                       let secID = appState.secondaryTabID,
                       let secondary = appState.tabs.first(where: { $0.id == secID }) {
                        SplitViewWorkspaceView(primary: primary, secondary: secondary)
                    } else if let active = appState.activeTab {
                        TabContentSlotView(tab: active)
                            .id(active.id)
                            .transition(.asymmetric(
                                insertion: .move(edge: .trailing).combined(with: .scale(scale: 0.985)),
                                removal: .move(edge: .leading).combined(with: .scale(scale: 0.985))
                            ))
                            .ignoresSafeArea(edges: hasBottomDockedBar ? [] : .bottom)
                    }

                    if webManager.isLoading && webManager.estimatedProgress < 1.0 && !appState.isSplitViewEnabled {
                        VStack {
                            GeometryReader { geo in
                                Rectangle()
                                    .fill(appState.settings.accent.color)
                                    .frame(width: geo.size.width * max(0.05, webManager.estimatedProgress), height: 2)
                                    .animation(NVSpring.smooth, value: webManager.estimatedProgress)
                            }
                            .frame(height: 2)
                            Spacer()
                        }
                        .allowsHitTesting(false)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if hasBottomDockedBar {
                    if webManager.isToolbarHiddenByScroll && appState.activeTab?.isStartPage == false {
                        CompactDomainStripView(isTop: false, backgroundColor: bottomChromeBackgroundColor)
                            .environment(\.colorScheme, bottomChromeColorScheme ?? currentColorScheme)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else {
                        BrowserToolbarView(onShare: onShare)
                            .padding(.top, 4)
                            .padding(.bottom, 4)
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

// MARK: - Single Tab Slot & Background Keep-Alive

struct TabContentSlotView: View {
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

private struct BackgroundKeepAliveHostView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    private var backgroundTabs: [BrowserTab] {
        let limit = max(0, min(10, appState.settings.maxBackgroundActiveTabs))
        guard limit > 0 else { return [] }
        var excluded = Set<UUID>()
        if let active = appState.activeTabID { excluded.insert(active) }
        if appState.isSplitViewEnabled, let sec = appState.secondaryTabID { excluded.insert(sec) }
        excluded.formUnion(appState.floatingTabIDs)
        return appState.tabs
            .filter { !$0.isStartPage && !excluded.contains($0.id) }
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

// MARK: - Split View Workspace

private struct SplitViewWorkspaceView: View {
    let primary: BrowserTab
    let secondary: BrowserTab
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @State private var forceHorizontal: Bool? = nil

    private var lang: AppLanguage { appState.settings.language }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let sideBySide = forceHorizontal ?? isLandscape

            VStack(spacing: 0) {
                Group {
                    if sideBySide {
                        HStack(spacing: 0) {
                            splitPaneColumn(tab: primary, isPrimary: true)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipped()
                            Rectangle().fill(Color.primary.opacity(0.14)).frame(width: 1)
                            splitPaneColumn(tab: secondary, isPrimary: false)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipped()
                        }
                    } else {
                        VStack(spacing: 0) {
                            splitPaneColumn(tab: primary, isPrimary: true)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipped()
                            Rectangle().fill(Color.primary.opacity(0.14)).frame(height: 1)
                            splitPaneColumn(tab: secondary, isPrimary: false)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipped()
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                HStack(spacing: 10) {
                    Button {
                        withAnimation(NVSpring.bouncy) { forceHorizontal = !sideBySide }
                        HapticsManager.shared.select()
                    } label: {
                        Image(systemName: sideBySide ? "rectangle.split.1x2" : "rectangle.split.2x1")
                            .font(.subheadline)
                            .frame(width: 34, height: 32)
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
                        Label(L10n.t("swap", lang: lang), systemImage: sideBySide ? "arrow.left.arrow.right" : "arrow.up.arrow.down")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 10)
                            .frame(height: 32)
                            .background(Color.secondary.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(NVSpringButtonStyle())

                    Spacer()

                    Button {
                        withAnimation(NVSpring.bouncy) { appState.isSplitViewEnabled = false }
                    } label: {
                        Text(L10n.t("done", lang: lang))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(appState.settings.accent.color)
                            .padding(.horizontal, 8)
                            .frame(height: 32)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Color(uiColor: .systemBackground).ignoresSafeArea(edges: .bottom))
                .overlay(alignment: .top) { NVDivider() }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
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
                    HStack(spacing: 5) {
                        Circle()
                            .fill(isPrimary ? appState.settings.accent.color : Color.secondary.opacity(0.4))
                            .frame(width: 5, height: 5)
                        Text(tab.isStartPage ? L10n.t("search_placeholder", lang: lang) : (tab.host.isEmpty ? tab.urlString : tab.host))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(tab.isStartPage ? Color.secondary : Color.primary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .background(Color.secondary.opacity(0.10), in: Capsule())
                }
                .buttonStyle(.plain)

                if !tab.isStartPage {
                    Button { webManager.reload(tabID: tab.id) } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 28)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color(uiColor: .secondarySystemBackground))
            .overlay(alignment: .bottom) { NVDivider() }

            TabContentSlotView(tab: tab)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: - Shared Helper Types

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
