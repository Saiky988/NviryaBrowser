import SwiftUI

/// Clean Safari-style Page Menu sheet:
/// - Compact site header
/// - 4-tile quick-action row (zero rainbow icon wall!)
/// - Animated `a | 100% | A` zoom pill
/// - Concise grouped list with monochrome SF Symbols and `.primary` labels
struct PageMenuSheetView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    var onShare: ([Any]) -> Void = { _ in }

    @State private var showZoomPercent = true
    @State private var zoomFadeTask: Task<Void, Never>? = nil

    private var lang: AppLanguage { appState.settings.language }
    private func tr(_ key: String) -> String { L10n.t(key, lang: lang) }

    private var activeTab: BrowserTab? { appState.activeTab }
    private var currentZoom: Double { appState.currentZoom(for: activeTab) }
    private var zoomPercent: Int { Int((currentZoom * 100).rounded()) }

    var body: some View {
        NavigationStack {
            List {
                // Header
                if let tab = activeTab {
                    Section {
                        HStack(spacing: 12) {
                            if tab.isStartPage {
                                Image("LaunchLogo")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 30, height: 30)
                            } else {
                                WebsiteFaviconView(urlString: tab.urlString, size: 30, tint: .secondary)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(tab.title.isEmpty ? tr("start_page") : tab.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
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
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .frame(width: 32, height: 32)
                                        .background(Color.secondary.opacity(0.12), in: Circle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                // Quick Action Row (4 clean monochrome tiles)
                Section {
                    HStack(spacing: 10) {
                        if let tab = activeTab, !tab.isStartPage {
                            quickTile(
                                icon: appState.isBookmarked(tab.urlString) ? "bookmark.fill" : "bookmark",
                                label: tr("add_bookmark"),
                                active: appState.isBookmarked(tab.urlString)
                            ) {
                                appState.toggleBookmarkForActiveTab()
                                dismiss()
                            }

                            quickTile(icon: "doc.plaintext", label: tr("reader_mode")) {
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                                    Task {
                                        _ = await webManager.extractReaderArticle()
                                        appState.activeSheet = .reader
                                    }
                                }
                            }
                        } else {
                            quickTile(icon: "book", label: tr("bookmarks")) {
                                openSheetAfterDismiss(.bookmarks)
                            }
                            quickTile(icon: "eyeglasses", label: tr("reading_list")) {
                                openSheetAfterDismiss(.bookmarks)
                            }
                        }

                        quickTile(icon: "arrow.down.circle", label: tr("downloads")) {
                            openSheetAfterDismiss(.downloads)
                        }

                        quickTile(icon: "gearshape", label: tr("settings")) {
                            openSheetAfterDismiss(.settings)
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                    .listRowBackground(Color.clear)
                }

                // Zoom Pill
                if let tab = activeTab, !tab.isStartPage {
                    Section {
                        ZStack {
                            HStack(spacing: 0) {
                                Button { stepZoom(by: -0.25, for: tab.id) } label: {
                                    Text("a")
                                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                                        .foregroundStyle(currentZoom <= 0.501 ? Color.secondary.opacity(0.35) : Color.primary)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .disabled(currentZoom <= 0.501)

                                Rectangle()
                                    .fill(Color.primary.opacity(0.12))
                                    .frame(width: 0.75, height: 20)

                                Button { stepZoom(by: 0.25, for: tab.id) } label: {
                                    Text("A")
                                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                                        .foregroundStyle(currentZoom >= 2.999 ? Color.secondary.opacity(0.35) : Color.primary)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .disabled(currentZoom >= 2.999)
                            }
                            .opacity(showZoomPercent ? 0 : 1)
                            .allowsHitTesting(!showZoomPercent)

                            Text("\(zoomPercent)%")
                                .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(abs(currentZoom - 1.0) > 0.01 ? appState.settings.accent.color : Color.primary)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .contentShape(Rectangle())
                                .opacity(showZoomPercent ? 1 : 0)
                                .onTapGesture {
                                    withAnimation(.easeInOut(duration: 0.22)) { showZoomPercent = false }
                                }
                                .allowsHitTesting(showZoomPercent)
                        }
                        .frame(height: 40)
                        .background(Color.secondary.opacity(0.10), in: Capsule())
                        .onLongPressGesture {
                            webManager.setPageZoom(1.0, for: tab.id)
                            flashZoomPercentage()
                            HapticsManager.shared.success()
                        }
                        .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                        .onAppear { flashZoomPercentage() }
                        .onDisappear { zoomFadeTask?.cancel() }
                    }
                }

                // Display & Offline
                if let tab = activeTab, !tab.isStartPage {
                    Section(tr("section_display")) {
                        menuRow(
                            icon: tab.devicePreset.isDesktop ? "iphone" : "desktopcomputer",
                            title: tab.devicePreset.isDesktop ? tr("mobile_site") : tr("desktop_site")
                        ) {
                            let next: DevicePreset = tab.devicePreset.isDesktop ? .automatic : .macSafari
                            webManager.applyDevicePreset(next, for: tab.id)
                            dismiss()
                        }

                        menuRow(
                            icon: tab.isDarkModeInjected ? "sun.max" : "moon",
                            title: tr("dark_mode")
                        ) {
                            webManager.toggleDarkModeInjection(for: tab.id)
                            dismiss()
                        }

                        menuRow(icon: "eyeglasses", title: tr("add_reading_list")) {
                            dismiss()
                            Task {
                                let art = await webManager.extractReaderArticle()
                                let txt = art?.blocks.map(\.text).joined(separator: "\n\n")
                                appState.addToReadingList(title: tab.title, urlString: tab.urlString, offlineText: txt)
                            }
                        }

                        menuRow(icon: "translate", title: tr("translate_page")) {
                            let target = tab.urlString
                            openSheetAfterDismiss(.quickTranslate(target))
                        }

                        menuRow(icon: "archivebox", title: tr("save_webarchive")) {
                            dismiss()
                            Task {
                                if let url = await webManager.exportWebArchive() {
                                    appState.showToast(tr("saved_offline_toast"))
                                    onShare([url])
                                }
                            }
                        }

                        menuRow(icon: "doc.richtext", title: tr("save_pdf")) {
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

                        menuRow(icon: "link", title: tr("copy_url")) {
                            if let u = tab.url {
                                let clean = appState.adBlock.cleanURL(u).url.absoluteString
                                appState.copyToClipboard(clean, sourceHost: tab.host)
                                appState.showToast(tr("copied_clean_url"))
                            }
                            dismiss()
                        }

                        menuRow(icon: "qrcode", title: tr("qr_code")) {
                            openSheetAfterDismiss(.qrGenerator(tab.urlString))
                        }
                    }
                }

                // Multitasking
                Section(tr("section_multitask")) {
                    if let tab = activeTab {
                        menuRow(icon: "bubble.left", title: tr("popout_bubble")) {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                                appState.popOutToFloatingBubble(tabID: tab.id)
                            }
                        }
                    }

                    menuRow(
                        icon: "rectangle.split.2x1",
                        title: appState.isSplitViewEnabled ? tr("exit_split") : tr("open_split_view")
                    ) {
                        toggleSplitView()
                        dismiss()
                    }

                    menuRow(
                        icon: "macbook",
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

                // Privacy, DevTools & Utilities (all monochrome, clean hierarchy)
                Section(tr("section_tools")) {
                    menuRow(
                        icon: "shield.lefthalf.filled",
                        title: tr("shield_full_title"),
                        trailing: "\(appState.adBlock.totalBlockedCount)"
                    ) {
                        openSheetAfterDismiss(.adBlock)
                    }

                    if activeTab?.isStartPage == false {
                        menuRow(icon: "eyedropper", title: tr("element_picker")) {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                                webManager.startElementPicker()
                            }
                        }
                    }

                    menuRow(icon: "hammer", title: tr("devtools")) {
                        openSheetAfterDismiss(.devTools)
                    }

                    menuRow(icon: "lock.shield", title: tr("website_inspector")) {
                        openSheetAfterDismiss(.websiteInspector)
                    }

                    menuRow(icon: "book", title: tr("bookmarks")) {
                        openSheetAfterDismiss(.bookmarks)
                    }

                    menuRow(icon: "note.text", title: tr("site_notes")) {
                        openSheetAfterDismiss(.siteNotes)
                    }

                    menuRow(icon: "doc.on.clipboard", title: tr("clipboard_helper")) {
                        openSheetAfterDismiss(.clipboardHelper)
                    }

                    menuRow(icon: "play.rectangle", title: tr("media_controls")) {
                        openSheetAfterDismiss(.mediaPanel)
                    }

                    menuRow(icon: "scroll", title: tr("userscripts_nav")) {
                        openSheetAfterDismiss(.userscripts)
                    }

                    menuRow(icon: "command", title: tr("commands")) {
                        openSheetAfterDismiss(.commandPalette)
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

    private func quickTile(icon: String, label: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(active ? appState.settings.accent.color : Color.primary)
                Text(label)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: NVRadius.md, style: .continuous))
        }
        .buttonStyle(NVSpringButtonStyle(scale: 0.95))
    }

    private func menuRow(icon: String, title: String, trailing: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                NVRowIcon(symbol: icon, tint: .secondary)
                Text(title)
                    .foregroundStyle(Color.primary)
                Spacer()
                if let trailing {
                    Text(trailing)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func stepZoom(by delta: Double, for tabID: UUID) {
        let raw = currentZoom + delta
        let snapped = (raw * 4.0).rounded() / 4.0
        let clamped = min(3.0, max(0.5, snapped))
        webManager.setPageZoom(clamped, for: tabID)
        flashZoomPercentage()
    }

    private func flashZoomPercentage() {
        zoomFadeTask?.cancel()
        withAnimation(.easeInOut(duration: 0.18)) { showZoomPercent = true }
        zoomFadeTask = Task {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.28)) { showZoomPercent = false }
            }
        }
    }

    private func openSheetAfterDismiss(_ sheet: AppState.ActiveSheet) {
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
