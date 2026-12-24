import SwiftUI

/// Chrome iOS-style Overflow Menu for Nvism:
/// - Top horizontal icon carousel (uniform accent-colored monochrome tiles)
/// - Grouped flat white cards with TEXT on the LEFT and trailing monochrome SF Symbol on the RIGHT
struct PageMenuSheetView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    var onShare: ([Any]) -> Void = { _ in }

    @State private var showZoomControls = false

    private var lang: AppLanguage { appState.settings.language }
    private func tr(_ key: String) -> String { L10n.t(key, lang: lang) }
    private var accent: Color { appState.settings.accent.color }

    private var activeTab: BrowserTab? { appState.activeTab }
    private var onWebPage: Bool { activeTab?.isStartPage == false }
    private var currentZoom: Double { appState.currentZoom(for: activeTab) }
    private var zoomPercent: Int { Int((currentZoom * 100).rounded()) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                // 1. Top Horizontal Quick-Action Carousel (uniform accent icons on white tiles)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) {
                        carouselTile(icon: "gearshape", title: tr("settings")) {
                            openSheet(.settings)
                        }
                        carouselTile(icon: "clock.arrow.circlepath", title: tr("history")) {
                            appState.preferredLibrarySection = 2
                            openSheet(.bookmarks)
                        }
                        carouselTile(icon: "list.bullet.rectangle", title: tr("reading_list")) {
                            appState.preferredLibrarySection = 1
                            openSheet(.bookmarks)
                        }
                        carouselTile(icon: "shield.lefthalf.filled", title: tr("shield_title")) {
                            openSheet(.adBlock)
                        }
                        carouselTile(icon: "star", title: tr("bookmarks")) {
                            appState.preferredLibrarySection = 0
                            openSheet(.bookmarks)
                        }
                        carouselTile(icon: "arrow.down.circle", title: tr("downloads")) {
                            openSheet(.downloads)
                        }
                        carouselTile(icon: "hammer", title: tr("devtools")) {
                            openSheet(.devTools)
                        }
                        carouselTile(icon: "scroll", title: tr("userscripts_nav")) {
                            openSheet(.userscripts)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 20)
                    .padding(.bottom, 6)
                }

                // 2. Navigation Card
                menuCard {
                    menuRow(title: tr("reload"), icon: "arrow.clockwise", disabled: !onWebPage) {
                        webManager.reload()
                        dismiss()
                    }
                    cardDivider
                    menuRow(title: tr("new_tab"), icon: "plus.circle") {
                        _ = appState.createNewTab(isPrivate: false)
                        appState.isPrivateMode = false
                        dismiss()
                    }
                    cardDivider
                    menuRow(title: tr("new_private_tab"), icon: "hand.raised") {
                        appState.isPrivateMode = true
                        _ = appState.createNewTab(isPrivate: true)
                        dismiss()
                    }
                }

                // 3. Save & Privacy Card
                menuCard {
                    let bookmarked = activeTab.map { appState.isBookmarked($0.urlString) } ?? false
                    menuRow(
                        title: bookmarked ? tr("remove_bookmark") : tr("add_to_bookmarks"),
                        icon: bookmarked ? "star.fill" : "star",
                        disabled: !onWebPage
                    ) {
                        appState.toggleBookmarkForActiveTab()
                        dismiss()
                    }
                    cardDivider
                    menuRow(title: tr("add_to_reading_list"), icon: "text.badge.plus", disabled: !onWebPage) {
                        guard let tab = activeTab else { return }
                        dismiss()
                        Task {
                            let art = await webManager.extractReaderArticle()
                            let txt = art?.blocks.map(\.text).joined(separator: "\n\n")
                            appState.addToReadingList(title: tab.title, urlString: tab.urlString, offlineText: txt)
                        }
                    }
                    cardDivider
                    menuRow(title: tr("clear_browsing_data"), icon: "trash") {
                        openSheet(.settings)
                    }
                }

                // 4. Page Tools Card
                menuCard {
                    menuRow(title: tr("translate_page"), icon: "translate", disabled: !onWebPage) {
                        guard let tab = activeTab else { return }
                        openSheet(.quickTranslate(tab.urlString))
                    }
                    cardDivider
                    menuRow(
                        title: activeTab?.devicePreset.isDesktop == true ? tr("mobile_site") : tr("desktop_site"),
                        icon: activeTab?.devicePreset.isDesktop == true ? "iphone" : "desktopcomputer",
                        disabled: !onWebPage
                    ) {
                        guard let tab = activeTab else { return }
                        let next: DevicePreset = tab.devicePreset.isDesktop ? .automatic : .macSafari
                        webManager.applyDevicePreset(next, for: tab.id)
                        dismiss()
                    }
                    cardDivider
                    menuRow(
                        title: tr("zoom_text"),
                        icon: "plus.magnifyingglass",
                        trailingText: onWebPage ? "\(zoomPercent)%" : nil,
                        disabled: !onWebPage
                    ) {
                        withAnimation(NVSpring.snappy) { showZoomControls.toggle() }
                    }

                    if showZoomControls, let tab = activeTab, onWebPage {
                        HStack(spacing: 0) {
                            Button { stepZoom(by: -0.25, for: tab.id) } label: {
                                Text("a")
                                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                                    .foregroundStyle(currentZoom <= 0.501 ? Color.secondary.opacity(0.35) : Color.primary)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                            .buttonStyle(.plain)
                            .disabled(currentZoom <= 0.501)

                            Rectangle().fill(NVColor.hairline).frame(width: 1, height: 22)

                            Button {
                                webManager.setPageZoom(1.0, for: tab.id)
                                HapticsManager.shared.success()
                            } label: {
                                Text("\(zoomPercent)%")
                                    .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(abs(currentZoom - 1.0) > 0.01 ? accent : Color.primary)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                            .buttonStyle(.plain)

                            Rectangle().fill(NVColor.hairline).frame(width: 1, height: 22)

                            Button { stepZoom(by: 0.25, for: tab.id) } label: {
                                Text("A")
                                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                                    .foregroundStyle(currentZoom >= 2.999 ? Color.secondary.opacity(0.35) : Color.primary)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                            .buttonStyle(.plain)
                            .disabled(currentZoom >= 2.999)
                        }
                        .frame(height: 40)
                        .background(NVColor.pill, in: Capsule())
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                    }

                    cardDivider
                    menuRow(title: tr("reader_mode"), icon: "doc.plaintext", disabled: !onWebPage) {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                            Task {
                                _ = await webManager.extractReaderArticle()
                                appState.activeSheet = .reader
                            }
                        }
                    }
                    cardDivider
                    menuRow(title: tr("dark_mode"), icon: activeTab?.isDarkModeInjected == true ? "sun.max" : "moon", disabled: !onWebPage) {
                        guard let tab = activeTab else { return }
                        webManager.toggleDarkModeInjection(for: tab.id)
                        dismiss()
                    }
                    cardDivider
                    menuRow(title: tr("save_webarchive"), icon: "archivebox", disabled: !onWebPage) {
                        dismiss()
                        Task {
                            if let url = await webManager.exportWebArchive() {
                                appState.showToast(tr("saved_offline_toast"))
                                onShare([url])
                            }
                        }
                    }
                    cardDivider
                    menuRow(title: tr("save_pdf"), icon: "doc.richtext", disabled: !onWebPage) {
                        guard let tab = activeTab else { return }
                        dismiss()
                        Task {
                            if let data = await webManager.captureFullPagePDFData(),
                               let url = appState.downloads.saveExportedData(
                                   data,
                                   filename: "\(tab.host.isEmpty ? "page" : tab.host).pdf",
                                   mime: "application/pdf"
                               ) {
                                onShare([url])
                            }
                        }
                    }
                    cardDivider
                    menuRow(title: appState.isSplitViewEnabled ? tr("exit_split") : tr("open_split_view"), icon: "rectangle.split.2x1") {
                        toggleSplitView()
                        dismiss()
                    }
                    cardDivider
                    menuRow(title: tr("popout_bubble"), icon: "bubble.left") {
                        guard let tab = activeTab else { return }
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                            appState.popOutToFloatingBubble(tabID: tab.id)
                        }
                    }
                    cardDivider
                    menuRow(title: tr("element_picker"), icon: "eyedropper", disabled: !onWebPage) {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                            webManager.startElementPicker()
                        }
                    }
                    cardDivider
                    menuRow(title: tr("qr_code"), icon: "qrcode", disabled: !onWebPage) {
                        guard let tab = activeTab else { return }
                        openSheet(.qrGenerator(tab.urlString))
                    }
                }

                // 5. Centered Customize Menu Action Card (matches Chrome!)
                Button {
                    openSheet(.settings)
                } label: {
                    Text(tr("customize_menu"))
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(accent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.md, style: .continuous))
                }
                .buttonStyle(NVSpringButtonStyle(scale: 0.985))
                .padding(.horizontal, 16)

                // 6. Utilities & Share Card
                menuCard {
                    menuRow(title: tr("website_inspector"), icon: "lock.shield") {
                        openSheet(.websiteInspector)
                    }
                    cardDivider
                    menuRow(title: tr("site_notes"), icon: "note.text") {
                        openSheet(.siteNotes)
                    }
                    cardDivider
                    menuRow(title: tr("clipboard_helper"), icon: "doc.on.clipboard") {
                        openSheet(.clipboardHelper)
                    }
                    cardDivider
                    menuRow(title: tr("media_controls"), icon: "play.rectangle") {
                        openSheet(.mediaPanel)
                    }
                    cardDivider
                    menuRow(title: tr("commands"), icon: "command") {
                        openSheet(.commandPalette)
                    }
                    cardDivider
                    menuRow(title: tr("copy_url"), icon: "link", disabled: !onWebPage) {
                        if let u = activeTab?.url {
                            let clean = appState.adBlock.cleanURL(u).url.absoluteString
                            appState.copyToClipboard(clean, sourceHost: activeTab?.host ?? "")
                            appState.showToast(tr("copied_clean_url"))
                        }
                        dismiss()
                    }
                    cardDivider
                    menuRow(title: tr("share_app"), icon: "square.and.arrow.up") {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            if let url = activeTab?.url {
                                onShare([url])
                            } else {
                                onShare(["https://nvirya.com"])
                            }
                        }
                    }
                }
            }
            .padding(.bottom, 26)
        }
        .background(NVColor.canvas.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - Components

    private func carouselTile(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(accent)
                    .frame(width: 56, height: 56)
                    .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.tile, style: .continuous))

                Text(title)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .frame(width: 64)
            }
        }
        .buttonStyle(NVSpringButtonStyle(scale: 0.93))
    }

    private func menuCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            content()
        }
        .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.md, style: .continuous))
        .padding(.horizontal, 16)
    }

    private var cardDivider: some View {
        NVDivider().padding(.leading, 18)
    }

    private func menuRow(title: String, icon: String, trailingText: String? = nil, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(title)
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(disabled ? Color.secondary.opacity(0.45) : Color.primary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                if let trailingText {
                    Text(trailingText)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Image(systemName: icon)
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(disabled ? Color.secondary.opacity(0.35) : Color.primary.opacity(0.85))
                    .frame(width: 24, alignment: .center)
            }
            .padding(.horizontal, 18)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    private func stepZoom(by delta: Double, for tabID: UUID) {
        let raw = currentZoom + delta
        let snapped = (raw * 4.0).rounded() / 4.0
        webManager.setPageZoom(min(3.0, max(0.5, snapped)), for: tabID)
    }

    private func openSheet(_ sheet: AppState.ActiveSheet) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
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
