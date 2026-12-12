import SwiftUI
import UIKit

struct MainBrowserView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    @State private var shareItems: [Any] = []
    @State private var showShareSheet: Bool = false
    @State private var fabExpanded: Bool = false

    private var shouldHideFloatingButtons: Bool {
        webManager.isElementPickerActive || (appState.activeTab?.isStartPage == true)
    }

    var body: some View {
        ZStack {
            // Main Browser Canvas
            VStack(spacing: 0) {
                if appState.settings.toolbarPosition == .top && !appState.isSplitViewEnabled {
                    unifiedCompactBar
                        .padding(.top, 4)
                        .padding(.bottom, 6)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                // Active Web Content or Dual-Pane Split View
                ZStack {
                    if appState.isSplitViewEnabled,
                       let primary = appState.activeTab,
                       let secID = appState.secondaryTabID,
                       let secondary = appState.tabs.first(where: { $0.id == secID }) {
                        splitViewWorkspace(primary: primary, secondary: secondary)
                    } else if let active = appState.activeTab {
                        tabContentView(for: active)
                    }

                    // Thin spring progress indicator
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
            }

            // Floating Bottom Compact Bar (when Bottom position & not Split View & not Picker)
            if appState.settings.toolbarPosition == .bottom && !appState.isSplitViewEnabled && !webManager.isElementPickerActive {
                VStack {
                    Spacer()
                    if webManager.isToolbarHiddenByScroll {
                        compactRestorerPill
                            .padding(.bottom, 6)
                            .transition(.scale(scale: 0.85).combined(with: .opacity))
                    } else {
                        unifiedCompactBar
                            .padding(.bottom, 6)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(NVSpring.smooth, value: webManager.isToolbarHiddenByScroll)
            }

            // Element Picker Floating Bar (hides FABs, zero text wrapping)
            if webManager.isElementPickerActive {
                VStack {
                    Spacer()
                    elementPickerBar
                        .padding(.horizontal, 14)
                        .padding(.bottom, 10)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(30)
            }

            // Optional Floating Action Buttons (never overlap Picker or Start Page)
            if !shouldHideFloatingButtons {
                floatingButtonsOverlay
            }

            // Spring Toast Banner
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
        // MARK: - Sheets & FullScreen Covers
        .fullScreenCover(isPresented: $appState.showTabSwitcher) {
            TabSwitcherView()
        }
        .fullScreenCover(isPresented: $appState.showAddressOverlay) {
            AddressBarOverlayView()
        }
        .sheet(isPresented: $appState.showAdBlockSheet) {
            AdBlockShieldView()
        }
        .sheet(isPresented: $appState.showDevToolsSheet) {
            DevToolsSheetView()
        }
        .sheet(isPresented: $appState.showReaderSheet) {
            ReaderModeView()
        }
        .sheet(isPresented: $appState.showDownloadsSheet) {
            DownloadsView()
        }
        .sheet(isPresented: $appState.showBookmarksSheet) {
            BookmarksHistoryView()
        }
        .sheet(isPresented: $appState.showSettingsSheet) {
            SettingsView()
        }
        .sheet(isPresented: $appState.showCommandPalette) {
            CommandPaletteView()
        }
        .sheet(isPresented: $appState.showWebsiteInspector) {
            WebsiteInspectorView()
        }
        .sheet(isPresented: $appState.showClipboardHelper) {
            ClipboardHelperView()
        }
        .sheet(isPresented: $appState.showSiteNotesSheet) {
            SiteNotesView()
        }
        .sheet(isPresented: $appState.showSiteProfilesSheet) {
            SiteProfilesView()
        }
        .sheet(isPresented: $appState.showUserscriptsSheet) {
            UserscriptManagerView()
        }
        .sheet(isPresented: $appState.showMediaPanelSheet) {
            MediaControlPanelView()
        }
        .sheet(item: Binding(
            get: { appState.showQRGeneratorURL.map { IdentifiableString(value: $0) } },
            set: { appState.showQRGeneratorURL = $0?.value }
        )) { item in
            QRCodeGeneratorSheet(urlString: item.value)
        }
        .sheet(item: Binding(
            get: { appState.showImageViewerURL.map { IdentifiableURL(url: $0) } },
            set: { appState.showImageViewerURL = $0?.url }
        )) { item in
            ImageViewerSheet(imageURL: item.url)
        }
        .sheet(item: Binding(
            get: { appState.showTranslateText.map { IdentifiableString(value: $0) } },
            set: { appState.showTranslateText = $0?.value }
        )) { item in
            QuickTranslateSheet(sourceText: item.value)
        }
        .sheet(isPresented: $showShareSheet) {
            ActivityShareSheet(items: shareItems)
        }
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

    // MARK: - Unified Compact Floating Liquid Glass Bar (Single Row — Safari iOS 18/26)

    private var unifiedCompactBar: some View {
        HStack(spacing: 8) {
            // Back / Forward compact pill (shown when navigable)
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

            // Central Smart Address Capsule
            HStack(spacing: 8) {
                Button {
                    appState.showAdBlockSheet = true
                } label: {
                    Image(systemName: appState.settings.adBlockEnabled ? "shield.lefthalf.filled" : "shield.slash")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(appState.settings.adBlockEnabled ? appState.settings.accent.color : Color.secondary)
                }
                .buttonStyle(NVSpringButtonStyle())

                Button {
                    appState.addressBarTargetTabID = appState.activeTabID
                    appState.showAddressOverlay = true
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
            .frame(height: 42)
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

            // Right Compact Actions Pill: Tabs + Menu
            HStack(spacing: 2) {
                Button {
                    if let id = appState.activeTabID { webManager.captureThumbnail(for: id) }
                    appState.showTabSwitcher = true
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

                pageActionsMenu
                    .frame(width: 34, height: 38)
            }
            .padding(.horizontal, 4)
            .nvGlassCapsule()
        }
        .padding(.horizontal, 12)
        .animation(NVSpring.snappy, value: webManager.canGoBack)
    }

    private var compactRestorerPill: some View {
        Button {
            withAnimation(NVSpring.bouncy) {
                webManager.isToolbarHiddenByScroll = false
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: webManager.currentTLS.isSecure ? "lock.fill" : "globe")
                    .font(.caption2)
                Text(addressDisplayText)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .nvGlassCapsule()
        }
        .buttonStyle(NVSpringButtonStyle())
    }

    // MARK: - Dual-Pane Split View Workspace (Independent Address Bars on Both Panes!)

    private func splitViewWorkspace(primary: BrowserTab, secondary: BrowserTab) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                splitPaneColumn(tab: primary, isPrimary: true)
                Rectangle()
                    .fill(Color.primary.opacity(0.14))
                    .frame(width: 1.5)
                splitPaneColumn(tab: secondary, isPrimary: false)
            }

            // Sleek Bottom Split Control Dock
            HStack(spacing: 12) {
                Button {
                    appState.toggleDesktopWindowMode()
                } label: {
                    Label(appState.settings.isDesktopWindowMode ? "Landscape Locked" : "Desktop Landscape",
                          systemImage: "ipad.landscape")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(appState.settings.isDesktopWindowMode ? appState.settings.accent.color : Color.secondary.opacity(0.15), in: Capsule())
                        .foregroundStyle(appState.settings.isDesktopWindowMode ? Color.white : Color.primary)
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
                    Label("Swap", systemImage: "arrow.left.arrow.right")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .nvGlassCapsule()
                }
                .buttonStyle(NVSpringButtonStyle())

                Spacer()

                Button {
                    if let id = appState.activeTabID { webManager.captureThumbnail(for: id) }
                    appState.showTabSwitcher = true
                } label: {
                    Image(systemName: "square.on.square")
                        .font(.caption.weight(.semibold))
                        .frame(width: 34, height: 32)
                        .nvGlassCapsule()
                }
                .buttonStyle(NVSpringButtonStyle())

                Button {
                    withAnimation(NVSpring.bouncy) {
                        appState.isSplitViewEnabled = false
                    }
                } label: {
                    Label("Exit Split", systemImage: "xmark")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(Color.red.opacity(0.15), in: Capsule())
                        .foregroundStyle(Color.red)
                }
                .buttonStyle(NVSpringButtonStyle())
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial)
        }
    }

    private func splitPaneColumn(tab: BrowserTab, isPrimary: Bool) -> some View {
        VStack(spacing: 0) {
            // Independent Mini Address Bar for THIS Pane
            HStack(spacing: 6) {
                Button {
                    webManager.goBack(tabID: tab.id)
                } label: {
                    Image(systemName: "chevron.backward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(webManager.canGoBack(tabID: tab.id) ? Color.primary : Color.secondary.opacity(0.35))
                        .frame(width: 24, height: 28)
                }
                .buttonStyle(.plain)

                Button {
                    appState.addressBarTargetTabID = tab.id
                    appState.showAddressOverlay = true
                    HapticsManager.shared.tap()
                } label: {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(isPrimary ? appState.settings.accent.color : Color.secondary.opacity(0.4))
                            .frame(width: 6, height: 6)
                        Text(tab.isStartPage ? "Search or URL" : (tab.host.isEmpty ? tab.urlString : tab.host))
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
                    Button {
                        webManager.reload(tabID: tab.id)
                    } label: {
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
            .background(.ultraThinMaterial)

            tabContentView(for: tab)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Elevated Start Page (Zero Wrapping, Zero Overlap)

    @ViewBuilder
    private func tabContentView(for tab: BrowserTab) -> some View {
        if tab.isStartPage {
            startPageView(for: tab)
        } else {
            WebViewRepresentable(tab: tab, manager: webManager)
        }
    }

    private func startPageView(for tab: BrowserTab) -> some View {
        ZStack {
            if let bg = appState.homeBackgroundImage {
                Image(uiImage: bg)
                    .resizable()
                    .scaledToFill()
                    .ignoresSafeArea()
                    .overlay(Color.black.opacity(0.28).ignoresSafeArea())
            } else {
                Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
            }

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    // Peak Editorial Brand Header with Nvirya Emblem
                    HStack(alignment: .center, spacing: 12) {
                        Image("LaunchLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 40, height: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tab.isPrivate ? "Private" : "Nvirya")
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                            Text(tab.isPrivate ? "Non-persistent session" : "Native iOS Browser")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            Button {
                                appState.toggleDesktopWindowMode()
                            } label: {
                                Image(systemName: appState.settings.isDesktopWindowMode ? "ipad.landscape" : "iphone")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(appState.settings.isDesktopWindowMode ? appState.settings.accent.color : Color.primary)
                                    .frame(width: 38, height: 38)
                                    .nvGlassCapsule()
                            }
                            .buttonStyle(NVSpringButtonStyle())

                            Button {
                                appState.showSettingsSheet = true
                            } label: {
                                Image(systemName: "gearshape.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(width: 38, height: 38)
                                    .nvGlassCapsule()
                            }
                            .buttonStyle(NVSpringButtonStyle())
                        }
                    }
                    .padding(.top, 12)

                    // Compact Single-Line Shield Pill
                    Button {
                        appState.showAdBlockSheet = true
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "shield.lefthalf.filled")
                                .font(.title3)
                                .foregroundStyle(appState.settings.accent.color)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Nvirya Shield")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text("\(appState.adBlock.blockedNetworkCount + appState.adBlock.hiddenCosmeticCount) blocked · \(appState.adBlock.cleanedTrackingURLCount) links cleaned")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .nvGlassCard(cornerRadius: 18, interactive: true)
                    }
                    .buttonStyle(NVSpringButtonStyle(scale: 0.98))

                    // Favorites Grid
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Favorites")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 4), spacing: 16) {
                            ForEach(appState.shortcuts) { item in
                                Button {
                                    if let url = URL(string: item.urlString) {
                                        webManager.load(url: url, in: tab.id)
                                    }
                                } label: {
                                    VStack(spacing: 7) {
                                        Image(systemName: item.systemImage)
                                            .font(.title3)
                                            .foregroundStyle(appState.settings.accent.color)
                                            .frame(width: 56, height: 56)
                                            .nvGlassCard(cornerRadius: 16, interactive: true)
                                        Text(item.title)
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                    }
                                }
                                .buttonStyle(NVSpringButtonStyle(scale: 0.9))
                            }
                        }
                    }

                    // Clean Horizontal Quick Access Strip (No awkward card wrapping!)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Quick Access")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                quickAccessPill(title: "Bookmarks", count: appState.bookmarks.count, icon: "book.fill") {
                                    appState.showBookmarksSheet = true
                                }
                                quickAccessPill(title: "Reading List", count: appState.readingList.count, icon: "eyeglasses") {
                                    appState.showReaderSheet = true
                                }
                                quickAccessPill(title: "Downloads", count: appState.downloads.downloads.count, icon: "arrow.down.circle.fill") {
                                    appState.showDownloadsSheet = true
                                }
                                quickAccessPill(title: "Commands", count: nil, icon: "command") {
                                    appState.showCommandPalette = true
                                }
                                quickAccessPill(title: "Split View", count: nil, icon: "rectangle.split.2x1") {
                                    toggleSplitView()
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 96)
            }
        }
    }

    private func quickAccessPill(title: String, count: Int?, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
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
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .nvGlassCapsule()
        }
        .buttonStyle(NVSpringButtonStyle(scale: 0.95))
    }

    private var addressDisplayText: String {
        guard let tab = appState.activeTab else { return "Search or website" }
        if tab.isStartPage {
            return tab.isPrivate ? "Private Search" : "Search or website"
        }
        return tab.host.isEmpty ? tab.urlString : tab.host
    }

    // MARK: - Rich Native Page Actions Menu

    private var pageActionsMenu: some View {
        Menu {
            if let tab = appState.activeTab, !tab.isStartPage {
                Section {
                    Button(appState.isBookmarked(tab.urlString) ? "Remove Bookmark" : "Add Bookmark",
                           systemImage: appState.isBookmarked(tab.urlString) ? "bookmark.fill" : "bookmark") {
                        appState.toggleBookmarkForActiveTab()
                    }
                    Button("Add to Reading List", systemImage: "eyeglasses") {
                        Task {
                            let art = await webManager.extractReaderArticle()
                            let txt = art?.blocks.map(\.text).joined(separator: "\n\n")
                            appState.addToReadingList(title: tab.title, urlString: tab.urlString, offlineText: txt)
                        }
                    }
                    Button("Reader Mode", systemImage: "doc.plaintext") { openReaderMode() }
                    Button(tab.isDarkModeInjected ? "Disable Dark Mode" : "Dark Mode Injection", systemImage: "moon.stars") {
                        webManager.toggleDarkModeInjection(for: tab.id)
                    }
                }

                Section("Share & QR") {
                    Button("Share Page", systemImage: "square.and.arrow.up") { shareCurrentPage() }
                    Button("Copy Clean URL", systemImage: "link") {
                        if let url = tab.url {
                            let cleaned = appState.adBlock.cleanURL(url).url.absoluteString
                            appState.copyToClipboard(cleaned, sourceHost: tab.host)
                            appState.showToast("Clean URL copied")
                        }
                    }
                    Button("Page QR Code", systemImage: "qrcode") {
                        appState.showQRGeneratorURL = tab.urlString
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
                            appState.showTranslateText = sel.isEmpty ? tab.title : sel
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
                                shareItems = [fileURL]
                                showShareSheet = true
                            }
                        }
                    }
                    Button("Export Web Archive", systemImage: "archivebox") {
                        Task {
                            if let url = await webManager.exportWebArchive() {
                                shareItems = [url]
                                showShareSheet = true
                            }
                        }
                    }
                }

                Section("Tools") {
                    Button(tab.devicePreset.isDesktop ? "Force Mobile Site" : "Force Desktop Site",
                           systemImage: tab.devicePreset.isDesktop ? "iphone" : "desktopcomputer") {
                        webManager.applyDevicePreset(tab.devicePreset.isDesktop ? .iPhoneSafari : .macSafari, for: tab.id)
                    }
                    Button("Element Picker", systemImage: "eyedropper") {
                        webManager.startElementPicker()
                    }
                    Button("Media & Images", systemImage: "play.square.stack") {
                        Task { await webManager.refreshDevToolsSnapshot() }
                        appState.showMediaPanelSheet = true
                    }
                    Button("Website Inspector", systemImage: "magnifyingglass.circle") {
                        appState.showWebsiteInspector = true
                    }
                    Button("Site Notes", systemImage: "note.text") {
                        appState.showSiteNotesSheet = true
                    }
                    Button("Site Profile", systemImage: "slider.horizontal.3") {
                        appState.showSiteProfilesSheet = true
                    }
                }
            }

            Section("Workspace & Window") {
                Button(appState.settings.isDesktopWindowMode ? "Exit Desktop Landscape" : "Browser Desktop Mode (Landscape)",
                       systemImage: "ipad.landscape") {
                    appState.toggleDesktopWindowMode()
                }
                Button(appState.isSplitViewEnabled ? "Exit Split View" : "Split View", systemImage: "rectangle.split.2x1") {
                    toggleSplitView()
                }
                Button("Command Palette", systemImage: "command") { appState.showCommandPalette = true }
                Button("Developer Tools", systemImage: "hammer") { appState.showDevToolsSheet = true }
                Button("Downloads", systemImage: "arrow.down.circle") { appState.showDownloadsSheet = true }
                Button("Bookmarks & History", systemImage: "book") { appState.showBookmarksSheet = true }
                Button("Userscripts", systemImage: "scroll") { appState.showUserscriptsSheet = true }
                Button("Clipboard Helper", systemImage: "doc.on.clipboard") { appState.showClipboardHelper = true }
                Button("Settings", systemImage: "gearshape") { appState.showSettingsSheet = true }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.primary)
        }
    }

    // MARK: - Clean Non-Wrapping Element Picker Bar

    private var elementPickerBar: some View {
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
                // Depth Stepper (Icon-only minus/plus so it NEVER wraps!)
                HStack(spacing: 0) {
                    Button { webManager.stepPickerDepth(-1) } label: {
                        Image(systemName: "minus")
                            .font(.caption.bold())
                            .frame(width: 34, height: 32)
                    }
                    .buttonStyle(NVSpringButtonStyle())

                    Text("L\(webManager.pickerDepth)")
                        .font(.caption2.bold().monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 24)

                    Button { webManager.stepPickerDepth(1) } label: {
                        Image(systemName: "plus")
                            .font(.caption.bold())
                            .frame(width: 34, height: 32)
                    }
                    .buttonStyle(NVSpringButtonStyle())
                }
                .background(Color.secondary.opacity(0.14), in: Capsule())

                Spacer(minLength: 4)

                Button("Cancel") {
                    webManager.stopElementPicker()
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .frame(height: 34)

                Button("Hide") {
                    webManager.confirmPickerRule()
                }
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

    // MARK: - Optional Floating Buttons (Tucked cleanly above bar)

    private var floatingButtonsOverlay: some View {
        VStack {
            Spacer()
            HStack {
                if appState.settings.showDevToolsFloatingButton {
                    Button {
                        appState.showDevToolsSheet = true
                    } label: {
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
                                appState.showCommandPalette = true
                            } label: {
                                Image(systemName: "command")
                                    .font(.subheadline)
                                    .frame(width: 38, height: 38).nvGlassCapsule()
                            }
                            .buttonStyle(NVSpringButtonStyle())
                            .transition(.scale.combined(with: .opacity))

                            Button {
                                fabExpanded = false
                                _ = appState.createNewTab()
                            } label: {
                                Image(systemName: "plus")
                                    .font(.subheadline)
                                    .frame(width: 38, height: 38).nvGlassCapsule()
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
            .padding(.bottom, appState.settings.toolbarPosition == .bottom ? 62 : 16)
        }
    }

    // MARK: - Helpers

    private func openReaderMode() {
        Task {
            _ = await webManager.extractReaderArticle()
            appState.showReaderSheet = true
        }
    }

    private func shareCurrentPage() {
        guard let tab = appState.activeTab else { return }
        if let url = tab.url {
            shareItems = [tab.title, url]
            showShareSheet = true
        }
    }

    private func toggleSplitView() {
        withAnimation(NVSpring.bouncy) {
            if appState.isSplitViewEnabled {
                appState.isSplitViewEnabled = false
            } else {
                if let other = appState.visibleTabs.first(where: { $0.id != appState.activeTabID }) {
                    appState.secondaryTabID = other.id
                } else {
                    let created = appState.createNewTab(inBackground: true)
                    appState.secondaryTabID = created.id
                }
                appState.isSplitViewEnabled = true
            }
        }
    }
}

struct IdentifiableString: Identifiable {
    let value: String
    var id: String { value }
}

struct IdentifiableURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
