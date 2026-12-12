import SwiftUI
import UIKit

struct MainBrowserView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    @State private var shareItems: [Any] = []
    @State private var showShareSheet: Bool = false
    @State private var fabExpanded: Bool = false

    var body: some View {
        ZStack {
            // Main Browser Canvas
            VStack(spacing: 0) {
                if appState.settings.toolbarPosition == .top {
                    browserChromeBar
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                // Active Web Content or Split View (#124)
                ZStack {
                    if appState.isSplitViewEnabled,
                       let primary = appState.activeTab,
                       let secID = appState.secondaryTabID,
                       let secondary = appState.tabs.first(where: { $0.id == secID }) {
                        HStack(spacing: 1) {
                            tabContentView(for: primary)
                            Rectangle().fill(Color.primary.opacity(0.12)).frame(width: 1)
                            tabContentView(for: secondary)
                        }
                    } else if let active = appState.activeTab {
                        tabContentView(for: active)
                    }

                    // Thin spring progress bar
                    if webManager.isLoading && webManager.estimatedProgress < 1.0 {
                        VStack {
                            GeometryReader { geo in
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(appState.settings.accent.color)
                                    .frame(width: geo.size.width * max(0.05, webManager.estimatedProgress), height: 2.5)
                                    .animation(NVSpring.smooth, value: webManager.estimatedProgress)
                            }
                            .frame(height: 2.5)
                            Spacer()
                        }
                        .allowsHitTesting(false)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if appState.settings.toolbarPosition == .bottom && !webManager.isToolbarHiddenByScroll {
                    browserChromeBar
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(NVSpring.smooth, value: webManager.isToolbarHiddenByScroll)
            .animation(NVSpring.smooth, value: appState.settings.toolbarPosition)

            // Compact Pill to restore hidden toolbar
            if webManager.isToolbarHiddenByScroll && appState.settings.toolbarPosition == .bottom {
                VStack {
                    Spacer()
                    Button {
                        withAnimation(NVSpring.bouncy) {
                            webManager.isToolbarHiddenByScroll = false
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: webManager.currentTLS.isSecure ? "lock.fill" : "globe")
                                .font(.caption2)
                            Text(appState.activeTab?.host.isEmpty == false ? (appState.activeTab?.host ?? "") : "Nvirya")
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .nvGlassCapsule()
                    }
                    .buttonStyle(NVSpringButtonStyle())
                    .padding(.bottom, 8)
                }
                .transition(.scale(scale: 0.85).combined(with: .opacity))
            }

            // Element Picker Control Bar (#26)
            if webManager.isElementPickerActive {
                VStack {
                    Spacer()
                    elementPickerBar
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Optional Floating Action Button (#110) & DevTools Floating Button (#56)
            floatingButtonsOverlay

            // Spring Toast Banner
            if let toast = appState.toastMessage {
                VStack {
                    Text(toast)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .nvGlassCapsule(interactive: false)
                        .padding(.top, 12)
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
        // Safe Browsing Warning (#71)
        .alert(
            "Safe Browsing Warning",
            isPresented: Binding(
                get: { webManager.safeBrowsingWarning != nil },
                set: { if !$0 { webManager.safeBrowsingWarning = nil } }
            ),
            presenting: webManager.safeBrowsingWarning
        ) { warning in
            Button("Go Back", role: .cancel) {
                webManager.safeBrowsingWarning = nil
            }
            Button("Proceed Anyway", role: .destructive) {
                appState.settings.safeBrowsingEnabled = false
                webManager.load(url: warning.url, in: warning.tabID)
                appState.settings.safeBrowsingEnabled = true
                webManager.safeBrowsingWarning = nil
            }
        } message: { warning in
            Text("\(warning.url.host ?? warning.url.absoluteString)\n\(warning.reason)")
        }
        // Risky Download Warning (#72)
        .alert(
            "Potentially Unsafe Download",
            isPresented: Binding(
                get: { appState.downloads.pendingRiskyDownload != nil },
                set: { if !$0 { appState.downloads.pendingRiskyDownload = nil } }
            ),
            presenting: appState.downloads.pendingRiskyDownload
        ) { item in
            Button("Cancel", role: .cancel) {
                appState.downloads.pendingRiskyDownload = nil
            }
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

    // MARK: - Tab Content or Start Page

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
                VStack(alignment: .leading, spacing: 24) {
                    // Header
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(tab.isPrivate ? "Private Browsing" : "Nvirya")
                                .font(.largeTitle.bold())
                            Text(tab.isPrivate ? "History and cookies are not persisted" : "Fast, shielded native browsing")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            appState.showSettingsSheet = true
                        } label: {
                            Image(systemName: "gearshape.fill")
                                .font(.title3)
                                .frame(width: 40, height: 40)
                                .nvGlassCapsule()
                        }
                        .buttonStyle(NVSpringButtonStyle())
                    }
                    .padding(.top, 16)

                    // Privacy Summary Pill
                    Button {
                        appState.showAdBlockSheet = true
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "shield.lefthalf.filled")
                                .font(.title2)
                                .foregroundStyle(appState.settings.accent.color)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Nvirya Shield Active")
                                    .font(.headline)
                                Text("\(appState.adBlock.blockedNetworkCount + appState.adBlock.hiddenCosmeticCount) ads & trackers blocked · \(appState.adBlock.cleanedTrackingURLCount) links cleaned")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(16)
                        .nvGlassCard(cornerRadius: 20, interactive: true)
                    }
                    .buttonStyle(NVSpringButtonStyle(scale: 0.97))

                    // Quick Website Shortcuts (#113)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Favorites")
                            .font(.headline)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 14) {
                            ForEach(appState.shortcuts) { item in
                                Button {
                                    if let url = URL(string: item.urlString) {
                                        webManager.load(url: url, in: tab.id)
                                    }
                                } label: {
                                    VStack(spacing: 8) {
                                        Image(systemName: item.systemImage)
                                            .font(.title2)
                                            .foregroundStyle(appState.settings.accent.color)
                                            .frame(width: 54, height: 54)
                                            .nvGlassCard(cornerRadius: 16, interactive: true)
                                        Text(item.title)
                                            .font(.caption)
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                    }
                                }
                                .buttonStyle(NVSpringButtonStyle(scale: 0.9))
                            }
                        }
                    }

                    // Quick Tools Grid
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Workspace")
                            .font(.headline)
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            startToolCard(title: "Bookmarks", subtitle: "\(appState.bookmarks.count) saved", icon: "book.fill") {
                                appState.showBookmarksSheet = true
                            }
                            startToolCard(title: "Reading List", subtitle: "\(appState.readingList.count) articles", icon: "eyeglasses") {
                                appState.showReaderSheet = true
                            }
                            startToolCard(title: "Downloads", subtitle: "\(appState.downloads.downloads.count) files", icon: "arrow.down.circle.fill") {
                                appState.showDownloadsSheet = true
                            }
                            startToolCard(title: "Command Palette", subtitle: "Quick actions", icon: "command") {
                                appState.showCommandPalette = true
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
        }
    }

    private func startToolCard(title: String, subtitle: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(appState.settings.accent.color)
                    .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(12)
            .nvGlassCard(cornerRadius: 16, interactive: true)
        }
        .buttonStyle(NVSpringButtonStyle(scale: 0.96))
    }

    // MARK: - Smart Address Bar & Customizable Toolbar

    private var browserChromeBar: some View {
        VStack(spacing: 8) {
            // Address Capsule
            HStack(spacing: 10) {
                // HTTPS / Shield Button
                Button {
                    appState.showAdBlockSheet = true
                } label: {
                    Image(systemName: appState.settings.adBlockEnabled ? "shield.lefthalf.filled" : "shield.slash")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(appState.settings.adBlockEnabled ? appState.settings.accent.color : Color.secondary)
                }
                .buttonStyle(NVSpringButtonStyle())

                // Address Display -> Opens Smart Overlay
                Button {
                    appState.showAddressOverlay = true
                    HapticsManager.shared.tap()
                } label: {
                    HStack(spacing: 6) {
                        if let active = appState.activeTab, !active.isStartPage {
                            Image(systemName: webManager.currentTLS.isSecure ? "lock.fill" : "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(webManager.currentTLS.isSecure ? Color.secondary : Color.orange)
                        } else if appState.isPrivateMode {
                            Image(systemName: "hand.raised.fill")
                                .font(.caption2)
                                .foregroundStyle(.purple)
                        }
                        Text(addressDisplayText)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(appState.activeTab?.isStartPage == true ? .secondary : .primary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                // Reload / Stop with Cache-Bypass Menu (#104)
                if webManager.isLoading {
                    Button { webManager.stopLoading() } label: {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(NVSpringButtonStyle())
                } else if appState.activeTab?.isStartPage == false {
                    Menu {
                        Button("Reload", systemImage: "arrow.clockwise") { webManager.reload(bypassCache: false) }
                        Button("Reload Without Cache", systemImage: "arrow.triangle.2.circlepath") { webManager.reload(bypassCache: true) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.subheadline.weight(.semibold))
                    } primaryAction: {
                        webManager.reload(bypassCache: false)
                    }
                }

                // Page Actions Menu (Full Utility Hub)
                pageActionsMenu
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .nvGlassCapsule()
            .padding(.horizontal, 12)

            // Customizable Action Toolbar (#108)
            HStack {
                ForEach(appState.settings.toolbarItems) { item in
                    Spacer(minLength: 0)
                    toolbarButton(for: item)
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 4)
        }
        .padding(.top, 6)
        .background(.ultraThinMaterial)
    }

    private var addressDisplayText: String {
        guard let tab = appState.activeTab else { return "Search or enter website" }
        if tab.isStartPage {
            return tab.isPrivate ? "Private Search or URL" : "Search or enter website"
        }
        return tab.host.isEmpty ? tab.urlString : tab.host
    }

    @ViewBuilder
    private func toolbarButton(for item: ToolbarActionItem) -> some View {
        Button {
            performToolbarAction(item)
        } label: {
            ZStack {
                if item == .tabs {
                    ZStack {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(Color.primary, lineWidth: 1.6)
                            .frame(width: 21, height: 21)
                        Text("\(appState.visibleTabs.count)")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                    }
                } else {
                    Image(systemName: item.systemImage)
                        .font(.system(size: 18, weight: .medium))
                }
            }
            .frame(width: 42, height: 34)
            .foregroundStyle(toolbarIconColor(for: item))
        }
        .buttonStyle(NVSpringButtonStyle())
        .disabled((item == .back && !webManager.canGoBack) || (item == .forward && !webManager.canGoForward))
    }

    private func toolbarIconColor(for item: ToolbarActionItem) -> Color {
        if item == .back && !webManager.canGoBack { return .secondary.opacity(0.35) }
        if item == .forward && !webManager.canGoForward { return .secondary.opacity(0.35) }
        if item == .adblock && appState.settings.adBlockEnabled { return appState.settings.accent.color }
        return .primary
    }

    private func performToolbarAction(_ item: ToolbarActionItem) {
        switch item {
        case .back: webManager.goBack()
        case .forward: webManager.goForward()
        case .adblock: appState.showAdBlockSheet = true
        case .newTab: _ = appState.createNewTab()
        case .tabs:
            if let id = appState.activeTabID { webManager.captureThumbnail(for: id) }
            appState.showTabSwitcher = true
        case .bookmarks: appState.showBookmarksSheet = true
        case .devtools: appState.showDevToolsSheet = true
        case .reader: openReaderMode()
        case .share: shareCurrentPage()
        case .commandPalette: appState.showCommandPalette = true
        }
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

                Section("Share & Copy") {
                    Button("Share Page", systemImage: "square.and.arrow.up") { shareCurrentPage() }
                    Button("Copy Clean URL", systemImage: "link") {
                        if let url = tab.url {
                            let cleaned = appState.adBlock.cleanURL(url).url.absoluteString
                            appState.copyToClipboard(cleaned, sourceHost: tab.host)
                            appState.showToast("Clean URL copied")
                        }
                    }
                    Button("Generate QR Code", systemImage: "qrcode") {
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

                Section("Mode & Utilities") {
                    Button(tab.devicePreset.isDesktop ? "Force Mobile Mode" : "Force Desktop Mode",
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

            Section("Browser") {
                Button("Developer Tools", systemImage: "hammer") { appState.showDevToolsSheet = true }
                Button("Downloads", systemImage: "arrow.down.circle") { appState.showDownloadsSheet = true }
                Button("Bookmarks & History", systemImage: "book") { appState.showBookmarksSheet = true }
                Button("Userscripts", systemImage: "scroll") { appState.showUserscriptsSheet = true }
                Button("Clipboard Helper", systemImage: "doc.on.clipboard") { appState.showClipboardHelper = true }
                Button(appState.isSplitViewEnabled ? "Exit Split View" : "Split View", systemImage: "rectangle.split.2x1") {
                    toggleSplitView()
                }
                Button("Settings", systemImage: "gearshape") { appState.showSettingsSheet = true }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.title3)
                .foregroundStyle(.primary)
        }
    }

    // MARK: - Element Picker Bar (#26)

    private var elementPickerBar: some View {
        VStack(spacing: 10) {
            HStack {
                Image(systemName: "eyedropper")
                    .foregroundStyle(appState.settings.accent.color)
                Text(webManager.pickerSelectedSelector.isEmpty ? "Tap any element on page to select" : webManager.pickerSelectedSelector)
                    .font(.caption.monospaced())
                    .lineLimit(2)
                Spacer()
            }
            HStack(spacing: 10) {
                Button { webManager.stepPickerDepth(-1) } label: {
                    Label("Narrow", systemImage: "minus")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .nvGlassCapsule()
                }
                .buttonStyle(NVSpringButtonStyle())

                Button { webManager.stepPickerDepth(1) } label: {
                    Label("Widen (\(webManager.pickerDepth))", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .nvGlassCapsule()
                }
                .buttonStyle(NVSpringButtonStyle())

                Spacer()

                Button("Cancel") {
                    webManager.stopElementPicker()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

                Button("Hide") {
                    webManager.confirmPickerRule()
                }
                .font(.caption.weight(.bold))
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(appState.settings.accent.color, in: Capsule())
                .foregroundStyle(.white)
                .disabled(webManager.pickerSelectedSelector.isEmpty)
            }
        }
        .padding(14)
        .nvGlassCard(cornerRadius: 20)
    }

    // MARK: - Floating Action Buttons (#56, #110)

    private var floatingButtonsOverlay: some View {
        VStack {
            Spacer()
            HStack {
                if appState.settings.showDevToolsFloatingButton {
                    Button {
                        appState.showDevToolsSheet = true
                    } label: {
                        Image(systemName: "hammer.fill")
                            .font(.body.weight(.semibold))
                            .frame(width: 44, height: 44)
                            .nvGlassCapsule()
                    }
                    .buttonStyle(NVSpringButtonStyle())
                }
                Spacer()
                if appState.settings.showFloatingActionButton {
                    VStack(spacing: 10) {
                        if fabExpanded {
                            Button {
                                fabExpanded = false
                                appState.showCommandPalette = true
                            } label: {
                                Image(systemName: "command")
                                    .frame(width: 40, height: 40).nvGlassCapsule()
                            }
                            .buttonStyle(NVSpringButtonStyle())
                            .transition(.scale.combined(with: .opacity))

                            Button {
                                fabExpanded = false
                                _ = appState.createNewTab()
                            } label: {
                                Image(systemName: "plus")
                                    .frame(width: 40, height: 40).nvGlassCapsule()
                            }
                            .buttonStyle(NVSpringButtonStyle())
                            .transition(.scale.combined(with: .opacity))
                        }
                        Button {
                            withAnimation(NVSpring.bouncy) { fabExpanded.toggle() }
                        } label: {
                            Image(systemName: fabExpanded ? "xmark" : "sparkles")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(width: 48, height: 48)
                                .background(appState.settings.accent.color, in: Circle())
                                .shadow(color: appState.settings.accent.color.opacity(0.35), radius: 10, y: 4)
                        }
                        .buttonStyle(NVSpringButtonStyle())
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, appState.settings.toolbarPosition == .bottom ? 116 : 24)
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

// MARK: - Small Identifiable & Share Helpers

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
