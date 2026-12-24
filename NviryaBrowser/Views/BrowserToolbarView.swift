import SwiftUI

/// Fixed, uniform Chrome iOS bottom toolbar:
/// - Start Page: symmetric 5-slot bar (`←` `→` `+` `[N]` `⋯`) — never shifts width.
/// - Web Page: fixed back + address pill (swipe to switch tabs / open switcher) + `[N]` + `⋯`.
struct BrowserToolbarView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    let onShare: ([Any]) -> Void

    private var lang: AppLanguage { appState.settings.language }
    private var isStartPage: Bool { appState.activeTab?.isStartPage != false }
    private var isPriv: Bool { appState.activeTab?.isPrivate == true || appState.isPrivateMode }

    var body: some View {
        Group {
            if isStartPage {
                startPageFiveSlotBar
            } else {
                webPageBar
            }
        }
        .frame(height: 50)
    }

    // MARK: - Symmetric 5-Slot Chrome Bar (Start Page)

    private var startPageFiveSlotBar: some View {
        HStack(spacing: 0) {
            Button { webManager.goBack() } label: {
                Image(systemName: "arrow.backward")
                    .font(.system(size: 19, weight: .regular))
                    .foregroundStyle(webManager.canGoBack ? (isPriv ? Color.white : Color.primary) : Color.secondary.opacity(0.35))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .disabled(!webManager.canGoBack)

            Button { webManager.goForward() } label: {
                Image(systemName: "arrow.forward")
                    .font(.system(size: 19, weight: .regular))
                    .foregroundStyle(webManager.canGoForward ? (isPriv ? Color.white : Color.primary) : Color.secondary.opacity(0.35))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .disabled(!webManager.canGoForward)

            // Center prominent circular `+` button (exact Chrome iOS feel)
            Button {
                appState.addressBarTargetTabID = appState.activeTabID
                appState.activeCover = .addressOverlay
                HapticsManager.shared.tap()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(isPriv ? Color.white : Color.primary)
                    .frame(width: 40, height: 40)
                    .background(isPriv ? Color.white.opacity(0.12) : NVColor.pill, in: Circle())
            }
            .buttonStyle(NVSpringButtonStyle())
            .frame(maxWidth: .infinity)

            Button {
                if let id = appState.activeTabID { webManager.captureThumbnail(for: id) }
                appState.activeCover = .tabSwitcher
            } label: {
                tabCountBadge
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(NVSpringButtonStyle())

            Button {
                appState.activeSheet = .pageMenu
                HapticsManager.shared.tap()
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(isPriv ? Color.white : Color.primary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(NVSpringButtonStyle())
        }
        .padding(.horizontal, 6)
    }

    // MARK: - Web Page Fixed Bar (Zero Layout Jump)

    private var webPageBar: some View {
        HStack(spacing: 8) {
            Button { webManager.goBack() } label: {
                Image(systemName: "chevron.backward")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(webManager.canGoBack ? Color.primary : Color.secondary.opacity(0.32))
                    .frame(width: 34, height: 40)
            }
            .buttonStyle(NVSpringButtonStyle())
            .disabled(!webManager.canGoBack)

            // Address Pill with one-hand gestures
            HStack(spacing: 8) {
                Button {
                    appState.activeSheet = .adBlock
                } label: {
                    Image(systemName: appState.settings.adBlockEnabled ? "shield.lefthalf.filled" : "shield.slash")
                        .font(.system(size: 14, weight: .medium))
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
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(webManager.currentTLS.isSecure ? Color.secondary : Color.orange)
                        }
                        Text(appState.activeTab?.host.isEmpty == false ? (appState.activeTab?.host ?? "") : (appState.activeTab?.urlString ?? ""))
                            .font(.subheadline)
                            .foregroundStyle(.primary)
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
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(NVSpringButtonStyle())
                } else {
                    Menu {
                        Button(L10n.t("reload", lang: lang), systemImage: "arrow.clockwise") { webManager.reload(bypassCache: false) }
                        Button("Reload Without Cache", systemImage: "arrow.triangle.2.circlepath") { webManager.reload(bypassCache: true) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                    } primaryAction: {
                        webManager.reload(bypassCache: false)
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(NVColor.pill.opacity(0.92), in: Capsule())
            .highPriorityGesture(
                DragGesture(minimumDistance: 26)
                    .onEnded { val in
                        let dx = val.translation.width
                        let dy = val.translation.height
                        if abs(dy) > abs(dx) * 1.3 && abs(dy) > 34 {
                            if let id = appState.activeTabID { webManager.captureThumbnail(for: id) }
                            appState.activeCover = .tabSwitcher
                            HapticsManager.shared.pop()
                            return
                        }
                        guard abs(dx) > abs(dy) * 1.4 else { return }
                        let list = appState.visibleTabs
                        guard list.count > 1,
                              let currIdx = list.firstIndex(where: { $0.id == appState.activeTabID }) else { return }
                        if dx < -32, currIdx + 1 < list.count {
                            withAnimation(NVSpring.bouncy) { appState.activeTabID = list[currIdx + 1].id }
                            HapticsManager.shared.select()
                        } else if dx > 32, currIdx - 1 >= 0 {
                            withAnimation(NVSpring.bouncy) { appState.activeTabID = list[currIdx - 1].id }
                            HapticsManager.shared.select()
                        }
                    }
            )

            Button {
                if let id = appState.activeTabID { webManager.captureThumbnail(for: id) }
                appState.activeCover = .tabSwitcher
            } label: {
                tabCountBadge
                    .frame(width: 34, height: 40)
            }
            .buttonStyle(NVSpringButtonStyle())

            Button {
                appState.activeSheet = .pageMenu
                HapticsManager.shared.tap()
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 34, height: 40)
            }
            .buttonStyle(NVSpringButtonStyle())
        }
        .padding(.horizontal, 10)
    }

    private var tabCountBadge: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(isPriv ? Color.white.opacity(0.88) : Color.primary.opacity(0.82), lineWidth: 1.6)
                .frame(width: 21, height: 21)
            Text("\(appState.visibleTabs.count)")
                .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(isPriv ? Color.white : Color.primary)
        }
    }
}

// MARK: - Compact Domain Strip (Scrolled Down)

struct CompactDomainStripView: View {
    let isTop: Bool
    var backgroundColor: Color = NVColor.bar
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    var body: some View {
        Button {
            withAnimation(NVSpring.bouncy) {
                webManager.isToolbarHiddenByScroll = false
            }
            HapticsManager.shared.tap()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: webManager.currentTLS.isSecure ? "lock.fill" : "globe")
                    .font(.system(size: 10, weight: .medium))
                Text(appState.activeTab?.host.isEmpty == false ? (appState.activeTab?.host ?? "Nvism") : "Nvism")
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.top, isTop ? 6 : 7)
            .padding(.bottom, isTop ? 6 : 4)
            .contentShape(Rectangle())
            .background(backgroundColor.ignoresSafeArea(edges: isTop ? .top : .bottom))
            .overlay(alignment: isTop ? .bottom : .top) { NVDivider() }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Element Picker Bar

struct ElementPickerBarView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                NVRowIcon(symbol: "eyedropper", tint: appState.settings.accent.color, size: 15, boxWidth: 20)
                Text(webManager.pickerSelectedSelector.isEmpty ? "Tap an element" : webManager.pickerSelectedSelector)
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
                .background(NVColor.pill, in: Capsule())

                Spacer(minLength: 4)

                Button(L10n.t("cancel", lang: appState.settings.language)) { webManager.stopElementPicker() }
                    .font(.subheadline)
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
        .nvGlassCard(cornerRadius: NVRadius.card)
    }
}

// MARK: - Optional Floating Action Buttons

struct FloatingButtonsOverlayView: View {
    @EnvironmentObject var appState: AppState
    @State private var fabExpanded = false

    var body: some View {
        VStack {
            Spacer()
            HStack {
                if appState.settings.showDevToolsFloatingButton {
                    Button { appState.activeSheet = .devTools } label: {
                        Image(systemName: "hammer")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .frame(width: 38, height: 38)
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
                                Image(systemName: "command").font(.subheadline).foregroundStyle(.primary).frame(width: 38, height: 38).nvGlassCapsule()
                            }
                            .buttonStyle(NVSpringButtonStyle())

                            Button {
                                fabExpanded = false
                                _ = appState.createNewTab()
                            } label: {
                                Image(systemName: "plus").font(.subheadline).foregroundStyle(.primary).frame(width: 38, height: 38).nvGlassCapsule()
                            }
                            .buttonStyle(NVSpringButtonStyle())
                        }
                        Button {
                            withAnimation(NVSpring.bouncy) { fabExpanded.toggle() }
                        } label: {
                            Image(systemName: fabExpanded ? "xmark" : "command")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(width: 42, height: 42)
                                .background(appState.settings.accent.color, in: Circle())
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

// MARK: - Native Desktop Chrome Bar

struct PCBrowserChromeBarView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    private var lang: AppLanguage { appState.settings.language }
    private var zoomPercent: Int { Int((appState.currentZoom(for: appState.activeTab) * 100).rounded()) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(appState.visibleTabs) { tab in
                        let isActive = tab.id == appState.activeTabID
                        HStack(spacing: 6) {
                            if tab.isStartPage {
                                Image(systemName: tab.isPrivate ? "hand.raised" : "safari")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            } else {
                                WebsiteFaviconView(urlString: tab.urlString, size: 13, tint: .secondary)
                            }
                            Text(tab.title.isEmpty ? L10n.t("start_page", lang: lang) : tab.title)
                                .font(.system(size: 11.5, weight: isActive ? .semibold : .regular))
                                .lineLimit(1)
                                .frame(maxWidth: 120, alignment: .leading)

                            Button {
                                webManager.removeWebView(for: tab.id)
                                appState.closeTab(id: tab.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 18, height: 18)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            isActive ? NVColor.card : Color.secondary.opacity(0.08),
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                        .onTapGesture {
                            withAnimation(NVSpring.snappy) { appState.activeTabID = tab.id }
                            HapticsManager.shared.select()
                        }
                    }

                    Button { _ = appState.createNewTab() } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
            }

            NVDivider()

            HStack(spacing: 6) {
                Button { webManager.goBack() } label: {
                    Image(systemName: "chevron.backward").font(.system(size: 13)).frame(width: 28, height: 28)
                        .foregroundStyle(webManager.canGoBack ? Color.primary : Color.secondary.opacity(0.35))
                }
                .disabled(!webManager.canGoBack)

                Button { webManager.goForward() } label: {
                    Image(systemName: "chevron.forward").font(.system(size: 13)).frame(width: 28, height: 28)
                        .foregroundStyle(webManager.canGoForward ? Color.primary : Color.secondary.opacity(0.35))
                }
                .disabled(!webManager.canGoForward)

                Button {
                    if webManager.isLoading { webManager.stopLoading() } else { webManager.reload() }
                } label: {
                    Image(systemName: webManager.isLoading ? "xmark" : "arrow.clockwise")
                        .font(.system(size: 12)).frame(width: 28, height: 28).foregroundStyle(.primary)
                }

                HStack(spacing: 6) {
                    Button { appState.activeSheet = .adBlock } label: {
                        Image(systemName: appState.settings.adBlockEnabled ? "shield.lefthalf.filled" : "shield.slash")
                            .font(.system(size: 11.5)).foregroundStyle(appState.settings.accent.color)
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
                            Text(appState.activeTab?.isStartPage == false ? (appState.activeTab?.host ?? "") : L10n.t("search_or_url", lang: lang))
                                .font(.system(size: 12.5))
                                .foregroundStyle(appState.activeTab?.isStartPage == true ? Color.secondary : Color.primary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Button { appState.activeSheet = .pageMenu } label: {
                        Text("\(zoomPercent)%")
                            .font(.system(size: 10, weight: .medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 9)
                .frame(height: 30)
                .background(NVColor.pill, in: Capsule())

                if let tab = appState.activeTab {
                    Button { appState.popOutToFloatingBubble(tabID: tab.id) } label: {
                        Image(systemName: "bubble.left").font(.system(size: 12.5)).frame(width: 28, height: 28).foregroundStyle(.primary)
                    }
                }

                Button {
                    withAnimation(NVSpring.bouncy) {
                        appState.secondaryTabID = appState.visibleTabs.first(where: { $0.id != appState.activeTabID })?.id ?? appState.createNewTab(inBackground: true).id
                        appState.isSplitViewEnabled = true
                    }
                } label: {
                    Image(systemName: "rectangle.split.2x1").font(.system(size: 12.5)).frame(width: 28, height: 28).foregroundStyle(.primary)
                }

                Button { appState.activeSheet = .pageMenu } label: {
                    Image(systemName: "ellipsis.circle").font(.system(size: 15)).frame(width: 28, height: 28).foregroundStyle(.primary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
        }
    }
}

// MARK: - Redirect / Popup Prompt Banner

struct RedirectPromptBannerView: View {
    let request: RedirectPromptRequest
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    private var lang: AppLanguage { appState.settings.language }
    private func tr(_ key: String) -> String { L10n.t(key, lang: lang) }

    var body: some View {
        HStack(spacing: 10) {
            NVRowIcon(symbol: request.kind == "popup" ? "rectangle.badge.xmark" : "arrow.uturn.right", tint: .orange, size: 15, boxWidth: 20)

            VStack(alignment: .leading, spacing: 1) {
                Text(request.kind == "popup" ? tr("blocked_popup") : tr("blocked_redirect"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(request.targetURL.host ?? request.targetURL.absoluteString)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if !request.sourceHost.isEmpty {
                Button(tr("allow_host")) {
                    let target = request.targetURL
                    let isPriv = appState.tabs.first(where: { $0.id == request.tabID })?.isPrivate ?? appState.isPrivateMode
                    appState.allowRedirectHost(request.sourceHost)
                    let newTab = appState.createNewTab(urlString: target.absoluteString, isPrivate: isPriv)
                    webManager.load(url: target, in: newTab.id)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(NVColor.pill, in: Capsule())
            }

            Button(tr("open_link")) {
                let target = request.targetURL
                let isPriv = appState.tabs.first(where: { $0.id == request.tabID })?.isPrivate ?? appState.isPrivateMode
                withAnimation(NVSpring.snappy) { appState.activeRedirectPrompt = nil }
                let newTab = appState.createNewTab(urlString: target.absoluteString, isPrivate: isPriv)
                webManager.load(url: target, in: newTab.id)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(appState.settings.accent.color, in: Capsule())

            Button {
                withAnimation(NVSpring.snappy) { appState.activeRedirectPrompt = nil }
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .nvGlassCard(cornerRadius: NVRadius.md, interactive: true)
    }
}
