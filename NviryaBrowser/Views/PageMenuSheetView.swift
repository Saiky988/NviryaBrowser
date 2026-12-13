import SwiftUI

/// Native Safari iOS 18-style Bottom Page Menu Sheet with animated `( 100% )` -> 1s -> `( a | A )`
/// ±25% Zoom Pill (50%–300%), full PC Mode density support, and zero scroll-reset.
struct PageMenuSheetView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    var onShare: ([Any]) -> Void = { _ in }

    @State private var showZoomPercent: Bool = true
    @State private var zoomFadeTask: Task<Void, Never>? = nil

    private var lang: AppLanguage { appState.settings.language }
    private func tr(_ key: String) -> String { L10n.t(key, lang: lang) }

    private var activeTab: BrowserTab? { appState.activeTab }
    private var currentZoom: Double { appState.currentZoom(for: activeTab) }
    private var zoomPercent: Int { Int((currentZoom * 100).rounded()) }

    var body: some View {
        NavigationStack {
            List {
                // Header: Real Website Favicon + Title + Host + Share
                if let tab = activeTab {
                    Section {
                        HStack(spacing: 12) {
                            if tab.isStartPage {
                                Image("LaunchLogo")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 34, height: 34)
                            } else {
                                WebsiteFaviconView(
                                    urlString: tab.urlString,
                                    fallbackSymbol: "globe",
                                    size: 34,
                                    tint: appState.settings.accent.color
                                )
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(tab.title.isEmpty ? tr("start_page") : tab.title)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                                Text(tab.host.isEmpty ? "Nvirya Browser" : tab.host)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()

                            if let url = tab.url {
                                Button {
                                    dismiss()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                        onShare([url])
                                    }
                                } label: {
                                    Image(systemName: "square.and.arrow.up")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(width: 34, height: 34)
                                        .background(Color.secondary.opacity(0.14), in: Circle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                // Animated Zoom Pill: Shows ( 100% ) on open/tap -> fades after 1s into ( a | A ), ±25% per tap
                if let tab = activeTab, !tab.isStartPage {
                    Section(tr("page_zoom")) {
                        ZStack {
                            // Split ( a | A ) Controls
                            HStack(spacing: 0) {
                                Button {
                                    stepZoom(by: -0.25, for: tab.id)
                                } label: {
                                    Text("a")
                                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                                        .foregroundStyle(currentZoom <= 0.501 ? Color.secondary.opacity(0.35) : Color.primary)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .disabled(currentZoom <= 0.501)

                                Rectangle()
                                    .fill(Color.primary.opacity(0.14))
                                    .frame(width: 1, height: 22)

                                Button {
                                    stepZoom(by: 0.25, for: tab.id)
                                } label: {
                                    Text("A")
                                        .font(.system(size: 21, weight: .semibold, design: .rounded))
                                        .foregroundStyle(currentZoom >= 2.999 ? Color.secondary.opacity(0.35) : Color.primary)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .disabled(currentZoom >= 2.999)
                            }
                            .opacity(showZoomPercent ? 0 : 1)
                            .allowsHitTesting(!showZoomPercent)

                            // Centered ( 100% ) Indicator
                            Text("\(zoomPercent)%")
                                .font(.system(size: 17, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(abs(currentZoom - 1.0) > 0.01 ? appState.settings.accent.color : Color.primary)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .contentShape(Rectangle())
                                .opacity(showZoomPercent ? 1 : 0)
                                .onTapGesture {
                                    withAnimation(.easeInOut(duration: 0.24)) {
                                        showZoomPercent = false
                                    }
                                }
                                .allowsHitTesting(showZoomPercent)
                        }
                        .frame(height: 44)
                        .background(Color.secondary.opacity(0.11), in: Capsule())
                        .onLongPressGesture {
                            webManager.setPageZoom(1.0, for: tab.id)
                            flashZoomPercentage()
                            HapticsManager.shared.success()
                        }
                        .listRowInsets(EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14))
                        .onAppear {
                            flashZoomPercentage()
                        }
                        .onDisappear {
                            zoomFadeTask?.cancel()
                        }
                    }
                }

                // Core Page & Display Actions
                if let tab = activeTab, !tab.isStartPage {
                    Section {
                        menuRow(
                            icon: appState.isBookmarked(tab.urlString) ? "bookmark.fill" : "bookmark",
                            color: .orange,
                            title: appState.isBookmarked(tab.urlString) ? tr("remove_bookmark") : tr("add_bookmark")
                        ) {
                            appState.toggleBookmarkForActiveTab()
                            dismiss()
                        }

                        menuRow(icon: "eyeglasses", color: .blue, title: tr("add_reading_list")) {
                            appState.addToReadingList(title: tab.title, urlString: tab.urlString)
                            dismiss()
                        }

                        menuRow(icon: "doc.plaintext", color: .teal, title: tr("reader_mode")) {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                                appState.activeSheet = .reader
                            }
                        }

                        menuRow(
                            icon: tab.devicePreset.isDesktop ? "iphone" : "desktopcomputer",
                            color: .indigo,
                            title: tab.devicePreset.isDesktop ? tr("mobile_site") : tr("desktop_site")
                        ) {
                            let next: DevicePreset = tab.devicePreset.isDesktop ? .automatic : .macSafari
                            webManager.applyDevicePreset(next, for: tab.id)
                            dismiss()
                        }

                        menuRow(
                            icon: tab.isDarkModeInjected ? "sun.max.fill" : "moon.fill",
                            color: .purple,
                            title: tr("dark_mode")
                        ) {
                            webManager.toggleDarkModeInjection(for: tab.id)
                            dismiss()
                        }

                        menuRow(icon: "translate", color: .cyan, title: tr("translate_page")) {
                            let target = tab.urlString
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                                appState.activeSheet = .quickTranslate(target)
                            }
                        }

                        menuRow(icon: "link", color: .green, title: tr("copy_url")) {
                            if let u = tab.url {
                                let clean = appState.adBlock.cleanURL(u).url.absoluteString
                                appState.copyToClipboard(clean, sourceHost: tab.host)
                                appState.showToast("Copied Clean URL")
                            }
                            dismiss()
                        }

                        menuRow(icon: "qrcode", color: .gray, title: tr("qr_code")) {
                            let url = tab.urlString
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                                appState.activeSheet = .qrGenerator(url)
                            }
                        }
                    }
                }

                // Multitasking: Floating Bubbles (Zalo-style), Split View, PC Mode
                Section {
                    if let tab = activeTab {
                        menuRow(icon: "bubble.left.and.bubble.right.fill", color: .blue, title: tr("popout_bubble")) {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                appState.popOutToFloatingBubble(tabID: tab.id)
                            }
                        }
                    }

                    menuRow(
                        icon: "rectangle.split.2x1.fill",
                        color: .mint,
                        title: appState.isSplitViewEnabled ? tr("exit_split") : tr("open_split_view")
                    ) {
                        toggleSplitView()
                        dismiss()
                    }

                    menuRow(
                        icon: "macbook",
                        color: .cyan,
                        title: appState.settings.isDesktopWindowMode ? tr("pc_mode_on") : tr("desktop_mode")
                    ) {
                        let next = !appState.settings.isDesktopWindowMode
                        appState.settings.isDesktopWindowMode = next
                        OrientationManager.applyDesktopMode(next)
                        webManager.applyDesktopViewportScale(enabled: next, zoom: appState.settings.desktopPageZoom)
                        appState.saveState()
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                            appState.restartInterfaceForPCMode()
                        }
                    }
                }

                // Shield, DevTools & Advanced Utilities
                Section {
                    menuRow(icon: "shield.lefthalf.filled", color: .green, title: tr("shield_title")) {
                        openSheetAfterDismiss(.adBlock)
                    }

                    if activeTab?.isStartPage == false {
                        menuRow(icon: "eyedropper", color: .pink, title: tr("element_picker")) {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                                webManager.startElementPicker()
                            }
                        }
                    }

                    menuRow(icon: "hammer.fill", color: .orange, title: tr("devtools")) {
                        openSheetAfterDismiss(.devTools)
                    }

                    menuRow(icon: "lock.shield.fill", color: .teal, title: tr("website_inspector")) {
                        openSheetAfterDismiss(.websiteInspector)
                    }

                    menuRow(icon: "arrow.down.circle.fill", color: .blue, title: tr("downloads")) {
                        openSheetAfterDismiss(.downloads)
                    }

                    menuRow(icon: "book.fill", color: .indigo, title: tr("bookmarks")) {
                        openSheetAfterDismiss(.bookmarks)
                    }

                    menuRow(icon: "note.text", color: .yellow, title: tr("site_notes")) {
                        openSheetAfterDismiss(.siteNotes)
                    }

                    menuRow(icon: "doc.on.clipboard", color: .gray, title: tr("clipboard_helper")) {
                        openSheetAfterDismiss(.clipboardHelper)
                    }

                    menuRow(icon: "play.rectangle.fill", color: .red, title: tr("media_controls")) {
                        openSheetAfterDismiss(.mediaPanel)
                    }

                    menuRow(icon: "gearshape.fill", color: .gray, title: tr("settings")) {
                        openSheetAfterDismiss(.settings)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(tr("page_menu"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(tr("done")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func stepZoom(by delta: Double, for tabID: UUID) {
        // Snap cleanly to 25% increments between 50% and 300%
        let raw = currentZoom + delta
        let snapped = (raw * 4.0).rounded() / 4.0
        let clamped = min(3.0, max(0.5, snapped))
        webManager.setPageZoom(clamped, for: tabID)
        flashZoomPercentage()
    }

    private func flashZoomPercentage() {
        zoomFadeTask?.cancel()
        withAnimation(.easeInOut(duration: 0.20)) {
            showZoomPercent = true
        }
        zoomFadeTask = Task {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.30)) {
                    showZoomPercent = false
                }
            }
        }
    }

    private func menuRow(icon: String, color: Color, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                NVSettingsIcon(symbol: icon, color: color)
                Text(title)
                    .foregroundStyle(.primary)
                Spacer()
            }
        }
    }

    private func openSheetAfterDismiss(_ sheet: AppState.ActiveSheet) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            appState.activeSheet = sheet
        }
    }

    private func toggleSplitView() {
        withAnimation(NVSpring.bouncy) {
            if appState.isSplitViewEnabled {
                appState.isSplitViewEnabled = false
                appState.secondaryTabID = nil
            } else {
                if let other = appState.visibleTabs.first(where: { $0.id != appState.activeTabID && !appState.floatingTabIDs.contains($0.id) }) {
                    appState.secondaryTabID = other.id
                } else {
                    let sec = appState.createNewTab(inBackground: true)
                    appState.secondaryTabID = sec.id
                }
                appState.isSplitViewEnabled = true
            }
        }
        HapticsManager.shared.pop()
    }
}
