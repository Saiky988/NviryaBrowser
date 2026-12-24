import SwiftUI

/// Chrome iOS-inspired Start Page for Nvism:
/// uniform two-layer surface hierarchy, single accent color, zero clutter.
struct StartPageView: View {
    let tab: BrowserTab
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    @State private var showAddShortcutAlert = false
    @State private var newShortcutTitle = ""
    @State private var newShortcutURL = ""

    private var lang: AppLanguage { appState.settings.language }
    private func tr(_ key: String) -> String { L10n.t(key, lang: lang) }
    private var isPC: Bool { appState.settings.isDesktopWindowMode }
    private var isPriv: Bool { tab.isPrivate }
    private var accent: Color { appState.settings.accent.color }

    private var canvasColor: Color {
        isPriv ? NVColor.privateCanvas : NVColor.canvas
    }

    private var cardColor: Color {
        if appState.homeBackgroundImage != nil {
            return (isPriv ? NVColor.privateCard : NVColor.card).opacity(0.90)
        }
        return isPriv ? NVColor.privateCard : NVColor.card
    }

    private var pillColor: Color {
        isPriv ? Color.white.opacity(0.10) : NVColor.pill
    }

    var body: some View {
        GeometryReader { geo in
            let isNarrow = geo.size.width < 280
            let hPad: CGFloat = isNarrow ? 12 : 16

            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    // 1. Top utility bar: Customize (left) + Shield status circle (right)
                    HStack {
                        Button { appState.activeSheet = .settings } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(isPriv ? Color.white.opacity(0.85) : accent)
                                .frame(width: 36, height: 36)
                                .background(pillColor.opacity(0.8), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }
                        .buttonStyle(NVSpringButtonStyle())

                        Spacer()

                        Button { appState.activeSheet = .adBlock } label: {
                            HStack(spacing: 5) {
                                Image(systemName: appState.settings.adBlockEnabled ? "shield.lefthalf.filled" : "shield.slash")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(isPriv ? Color.white : Color.primary)
                                Text("\(appState.adBlock.totalBlockedCount)")
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(isPriv ? Color.white.opacity(0.9) : Color.primary)
                            }
                            .padding(.horizontal, 11)
                            .frame(height: 36)
                            .background(cardColor, in: Capsule())
                        }
                        .buttonStyle(NVSpringButtonStyle())
                    }
                    .padding(.horizontal, hPad)
                    .padding(.top, isPC ? 10 : 12)

                    // 2. Centered brand wordmark
                    VStack(spacing: 6) {
                        if isPriv {
                            Image(systemName: "eyeglasses")
                                .font(.system(size: 38, weight: .light))
                                .foregroundStyle(.white.opacity(0.9))
                                .padding(.top, 8)
                        }
                        Text(isPriv ? tr("private_mode") : "Nvism")
                            .font(.system(size: isNarrow ? 26 : (isPC ? 34 : 40), weight: .semibold, design: .default))
                            .tracking(-0.8)
                            .foregroundStyle(isPriv ? .white : .primary)
                    }
                    .padding(.top, isPC ? 6 : 16)
                    .padding(.bottom, 6)

                    // 3. Soft Pill Search Bar (Chrome rhythm)
                    Button {
                        appState.addressBarTargetTabID = tab.id
                        appState.activeCover = .addressOverlay
                        HapticsManager.shared.tap()
                    } label: {
                        HStack(spacing: 10) {
                            Image("LaunchLogo")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 22, height: 22)

                            Text(isPriv ? tr("private_search") : tr("search_or_url"))
                                .font(.system(size: 16, weight: .regular))
                                .foregroundStyle(isPriv ? Color.white.opacity(0.62) : Color.secondary)
                                .lineLimit(1)

                            Spacer(minLength: 4)

                            Image(systemName: "qrcode.viewfinder")
                                .font(.system(size: 17, weight: .regular))
                                .foregroundStyle(isPriv ? Color.white.opacity(0.75) : Color.primary.opacity(0.78))
                        }
                        .padding(.horizontal, 16)
                        .frame(height: 52)
                        .background(pillColor, in: Capsule())
                    }
                    .buttonStyle(NVSpringButtonStyle(scale: 0.985))
                    .padding(.horizontal, hPad)

                    // 4. Dual Equal Pill Quick Actions (matches Chrome AI | Incognito row)
                    if !isNarrow {
                        HStack(spacing: 10) {
                            Button { appState.activeSheet = .adBlock } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: appState.settings.adBlockEnabled ? "shield.lefthalf.filled" : "shield.slash")
                                        .font(.system(size: 14, weight: .medium))
                                    Text(tr("shield_title"))
                                        .font(.subheadline.weight(.medium))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(isPriv ? Color.white.opacity(0.88) : Color.primary.opacity(0.82))
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(pillColor, in: Capsule())
                            }
                            .buttonStyle(NVSpringButtonStyle(scale: 0.97))

                            Button {
                                withAnimation(NVSpring.bouncy) {
                                    if isPriv {
                                        appState.isPrivateMode = false
                                        if let normal = appState.tabs.first(where: { !$0.isPrivate }) {
                                            appState.activeTabID = normal.id
                                        } else {
                                            _ = appState.createNewTab(isPrivate: false)
                                        }
                                    } else {
                                        appState.isPrivateMode = true
                                        _ = appState.createNewTab(isPrivate: true)
                                    }
                                }
                                HapticsManager.shared.select()
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: isPriv ? "safari" : "hand.raised")
                                        .font(.system(size: 14, weight: .medium))
                                    Text(isPriv ? tr("start_page") : tr("private_mode"))
                                        .font(.subheadline.weight(.medium))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(isPriv ? Color.white.opacity(0.88) : Color.primary.opacity(0.82))
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(pillColor, in: Capsule())
                            }
                            .buttonStyle(NVSpringButtonStyle(scale: 0.97))
                        }
                        .padding(.horizontal, hPad)
                    }

                    // 5. Favorites Card (Horizontal circular favicons + Add button)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 14) {
                            ForEach(appState.shortcuts) { item in
                                Button {
                                    if let url = URL(string: item.urlString) {
                                        webManager.load(url: url, in: tab.id)
                                    }
                                } label: {
                                    VStack(spacing: 8) {
                                        WebsiteFaviconView(
                                            urlString: item.urlString,
                                            fallbackSymbol: item.systemImage,
                                            size: 26,
                                            tint: isPriv ? .white.opacity(0.8) : accent
                                        )
                                        .frame(width: 48, height: 48)
                                        .background(
                                            isPriv ? Color.white.opacity(0.08) : NVColor.canvas,
                                            in: Circle()
                                        )

                                        Text(item.title)
                                            .font(.caption2)
                                            .foregroundStyle(isPriv ? Color.white.opacity(0.85) : Color.primary)
                                            .lineLimit(1)
                                            .frame(width: 60)
                                    }
                                }
                                .buttonStyle(NVSpringButtonStyle(scale: 0.93))
                                .contextMenu {
                                    Button {
                                        if let url = URL(string: item.urlString) {
                                            let nt = appState.createNewTab(urlString: url.absoluteString, inBackground: false, isPrivate: isPriv)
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

                            // Add shortcut circle
                            Button { showAddShortcutAlert = true } label: {
                                VStack(spacing: 8) {
                                    Image(systemName: "plus")
                                        .font(.system(size: 20, weight: .regular))
                                        .foregroundStyle(isPriv ? Color.white.opacity(0.8) : accent)
                                        .frame(width: 48, height: 48)
                                        .background(
                                            isPriv ? Color.white.opacity(0.08) : NVColor.canvas,
                                            in: Circle()
                                        )
                                    Text(tr("add_favorite"))
                                        .font(.caption2)
                                        .foregroundStyle(isPriv ? Color.white.opacity(0.75) : Color.secondary)
                                        .lineLimit(1)
                                        .frame(width: 60)
                                }
                            }
                            .buttonStyle(NVSpringButtonStyle(scale: 0.93))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 14)
                    }
                    .background(cardColor, in: RoundedRectangle(cornerRadius: NVRadius.card, style: .continuous))
                    .padding(.horizontal, hPad)
                    .padding(.top, 2)

                    // 6. Shortcuts Card (4 uniform accent-blue tiles — exact Chrome rhythm)
                    if !isNarrow {
                        VStack(alignment: .leading, spacing: 14) {
                            Text(tr("shortcuts"))
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(isPriv ? .white : .primary)

                            HStack(alignment: .top, spacing: 8) {
                                shortcutTile(symbol: "star", title: tr("bookmarks")) {
                                    appState.preferredLibrarySection = 0
                                    appState.activeSheet = .bookmarks
                                }
                                shortcutTile(symbol: "list.bullet.rectangle", title: tr("reading_list")) {
                                    appState.preferredLibrarySection = 1
                                    appState.activeSheet = .bookmarks
                                }
                                shortcutTile(symbol: "arrow.down.circle", title: tr("downloads")) {
                                    appState.activeSheet = .downloads
                                }
                                shortcutTile(symbol: "clock.arrow.circlepath", title: tr("history")) {
                                    appState.preferredLibrarySection = 2
                                    appState.activeSheet = .bookmarks
                                }
                            }
                        }
                        .padding(16)
                        .background(cardColor, in: RoundedRectangle(cornerRadius: NVRadius.card, style: .continuous))
                        .padding(.horizontal, hPad)
                    }

                    // 7. Recent Card (Hidden in private mode or when empty)
                    if !isPriv && !appState.history.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(tr("recently_visited"))
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(.primary)
                                Spacer()
                                Button {
                                    appState.preferredLibrarySection = 2
                                    appState.activeSheet = .bookmarks
                                } label: {
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 14)
                            .padding(.bottom, 4)

                            ForEach(Array(appState.history.prefix(5).enumerated()), id: \.element.id) { idx, item in
                                Button {
                                    if let url = URL(string: item.urlString) {
                                        webManager.load(url: url, in: tab.id)
                                    }
                                } label: {
                                    HStack(spacing: 12) {
                                        WebsiteFaviconView(urlString: item.urlString, size: 22, tint: accent)
                                            .frame(width: 28, height: 28)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(item.title)
                                                .font(.subheadline)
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
                                    .padding(.horizontal, 16)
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
                                        appState.showToast(tr("copied_clean_url"))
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
                            Spacer().frame(height: 6)
                        }
                        .background(cardColor, in: RoundedRectangle(cornerRadius: NVRadius.card, style: .continuous))
                        .padding(.horizontal, hPad)
                    }

                    // Quiet OTA status footer
                    Button { appState.activeSheet = .adBlock } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.shield")
                                .font(.caption2)
                            Text("AdGuard Lite v\(appState.adGuardUpdater.activeVersion)")
                                .font(.caption2.monospacedDigit())
                        }
                        .foregroundStyle(isPriv ? Color.white.opacity(0.42) : Color.secondary.opacity(0.65))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
                .frame(maxWidth: isPC ? 640 : .infinity)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 24)
            }
            .background {
                if let bg = appState.homeBackgroundImage, !isPriv {
                    GeometryReader { bgGeo in
                        Image(uiImage: bg)
                            .resizable()
                            .scaledToFill()
                            .frame(width: bgGeo.size.width, height: bgGeo.size.height)
                            .clipped()
                            .overlay(canvasColor.opacity(0.45))
                    }
                    .ignoresSafeArea()
                } else {
                    canvasColor.ignoresSafeArea()
                }
            }
        }
        .alert(tr("add_favorite"), isPresented: $showAddShortcutAlert) {
            TextField("Title", text: $newShortcutTitle)
            TextField("https://...", text: $newShortcutURL)
            Button(tr("add_favorite")) {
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

    private func shortcutTile(symbol: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 21, weight: .regular))
                    .foregroundStyle(isPriv ? .white : accent)
                    .frame(width: 52, height: 52)
                    .background(
                        isPriv ? Color.white.opacity(0.08) : NVColor.canvas,
                        in: RoundedRectangle(cornerRadius: NVRadius.tile, style: .continuous)
                    )
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(isPriv ? Color.white.opacity(0.85) : Color.primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(NVSpringButtonStyle(scale: 0.94))
    }
}
