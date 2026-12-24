import SwiftUI

/// Chrome iOS-inspired Start Page for Nvism:
/// - Higher prism-gradient wordmark
/// - Top-right Google/Nvism Account Avatar
/// - Soft pill search bar + dual quick pills (`Lá chắn · N` | `Ẩn danh`)
/// - Favorites circular card + 4-tile uniform Shortcuts card + Recent card
/// - Chrome-style pull-down 3-action indicator (`+` New Tab · `↻` Reload · `×` Close Tab)
struct StartPageView: View {
    let tab: BrowserTab
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    @State private var showAddShortcutAlert = false
    @State private var newShortcutTitle = ""
    @State private var newShortcutURL = ""
    @State private var pullOffset: CGFloat = 0

    private var lang: AppLanguage { appState.settings.language }
    private func tr(_ key: String) -> String { L10n.t(key, lang: lang) }
    private var isPC: Bool { appState.settings.isDesktopWindowMode }
    private var isPriv: Bool { tab.isPrivate }
    private var accent: Color { appState.settings.accent.color }

    private var hasWallpaper: Bool {
        appState.homeBackgroundImage != nil && !isPriv
    }

    private var canvasColor: Color {
        isPriv ? NVColor.privateCanvas : NVColor.canvas
    }

    private var cardColor: Color {
        if hasWallpaper {
            return NVColor.card.opacity(0.92)
        }
        return isPriv ? NVColor.privateCard : NVColor.card
    }

    private var pillColor: Color {
        if hasWallpaper {
            return Color.white.opacity(0.86)
        }
        return isPriv ? Color.white.opacity(0.10) : NVColor.pill
    }

    private var isAccountSignedIn: Bool {
        !appState.settings.accountName.isEmpty || !appState.settings.accountEmail.isEmpty || !appState.settings.accountAvatarURL.isEmpty
    }

    var body: some View {
        GeometryReader { geo in
            let isNarrow = geo.size.width < 280
            let hPad: CGFloat = isNarrow ? 12 : 16

            ScrollView(showsIndicators: false) {
                VStack(spacing: 13) {
                    // Overscroll Pull-Down Chrome Actions (`+` / `↻` / `×`)
                    if pullOffset > 14 {
                        pullActionHeader
                            .padding(.top, 4)
                            .transition(.opacity.combined(with: .scale(scale: 0.92)))
                    }

                    // 1. Top utility bar: Customize (left) + Account Avatar (right)
                    HStack {
                        Button { appState.activeSheet = .settings } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(hasWallpaper ? Color.black.opacity(0.8) : (isPriv ? Color.white.opacity(0.85) : accent))
                                .frame(width: 36, height: 36)
                                .background(pillColor.opacity(0.88), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }
                        .buttonStyle(NVSpringButtonStyle())

                        Spacer()

                        // Top-right Account Avatar (matches Chrome iOS)
                        Button {
                            appState.activeSheet = .account
                            HapticsManager.shared.tap()
                        } label: {
                            NvismAccountAvatarView(
                                avatarURLString: appState.settings.accountAvatarURL,
                                name: appState.settings.accountName,
                                size: 34,
                                showRing: isAccountSignedIn
                            )
                        }
                        .buttonStyle(NVSpringButtonStyle())
                    }
                    .padding(.horizontal, hPad)
                    .padding(.top, isPC ? 6 : 8)

                    // 2. Elevated Prism-Gradient Brand Wordmark
                    VStack(spacing: 4) {
                        if isPriv {
                            Image(systemName: "eyeglasses")
                                .font(.system(size: 36, weight: .light))
                                .foregroundStyle(.white.opacity(0.9))
                        }
                        wordmarkView(isNarrow: isNarrow)
                    }
                    .padding(.top, isPC ? 2 : 4)
                    .padding(.bottom, 4)

                    // 3. Soft Pill Search Bar
                    Button {
                        appState.addressBarTargetTabID = tab.id
                        appState.activeCover = .addressOverlay
                        HapticsManager.shared.tap()
                    } label: {
                        HStack(spacing: 10) {
                            Image("LaunchLogo")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 24, height: 24)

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

                    // 4. Dual Equal Pill Quick Actions (Lá chắn · count | Ẩn danh)
                    if !isNarrow {
                        HStack(spacing: 10) {
                            Button { appState.activeSheet = .adBlock } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: appState.settings.adBlockEnabled ? "shield.lefthalf.filled" : "shield.slash")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundStyle(appState.settings.adBlockEnabled ? accent : .secondary)
                                    Text(tr("shield_title"))
                                        .font(.subheadline.weight(.medium))
                                        .lineLimit(1)
                                    if appState.adBlock.totalBlockedCount > 0 {
                                        Text("\(appState.adBlock.totalBlockedCount)")
                                            .font(.caption.weight(.semibold).monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .foregroundStyle(isPriv ? Color.white.opacity(0.88) : Color.primary.opacity(0.86))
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
                                .foregroundStyle(isPriv ? Color.white.opacity(0.88) : Color.primary.opacity(0.86))
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(pillColor, in: Capsule())
                            }
                            .buttonStyle(NVSpringButtonStyle(scale: 0.97))
                        }
                        .padding(.horizontal, hPad)
                    }

                    // 5. Favorites Card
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

                    // 6. Shortcuts Card (4 uniform accent tiles)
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

                    // 7. Recent Card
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

                    // Subtle OTA version footer
                    Button { appState.activeSheet = .adBlock } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.shield")
                                .font(.caption2)
                            Text("AdGuard Lite v\(appState.adGuardUpdater.activeVersion)")
                                .font(.caption2.monospacedDigit())
                        }
                        .foregroundStyle(hasWallpaper ? Color.white.opacity(0.75) : (isPriv ? Color.white.opacity(0.42) : Color.secondary.opacity(0.65)))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                }
                .frame(maxWidth: isPC ? 640 : .infinity)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 24)
            }
            .onScrollGeometryChange(for: CGFloat.self) { geo in
                max(0, -(geo.contentOffset.y + geo.contentInsets.top))
            } action: { _, newPull in
                withAnimation(.easeOut(duration: 0.14)) {
                    pullOffset = newPull
                }
            }
            .background {
                if let bg = appState.homeBackgroundImage, !isPriv {
                    GeometryReader { bgGeo in
                        Image(uiImage: bg)
                            .resizable()
                            .scaledToFill()
                            .frame(width: bgGeo.size.width, height: bgGeo.size.height)
                            .clipped()
                            .overlay(Color.black.opacity(appState.settings.homeBackgroundDim))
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

    // MARK: - Stylized Prism-Gradient Wordmark

    @ViewBuilder
    private func wordmarkView(isNarrow: Bool) -> some View {
        let fontSize: CGFloat = isNarrow ? 28 : (isPC ? 36 : 42)
        let title = isPriv ? tr("private_mode") : "Nvism"
        if isPriv || hasWallpaper {
            Text(title)
                .font(.system(size: fontSize, weight: .bold, design: .rounded))
                .tracking(-0.5)
                .foregroundStyle(.white)
        } else {
            Text(title)
                .font(.system(size: fontSize, weight: .bold, design: .rounded))
                .tracking(-0.5)
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            Color(red: 0.02, green: 0.66, blue: 0.94),
                            Color(red: 0.10, green: 0.45, blue: 0.91),
                            Color(red: 0.48, green: 0.34, blue: 0.95)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
        }
    }

    // MARK: - Chrome Pull-Down 3-Action Strip

    private var pullActionHeader: some View {
        HStack(spacing: 28) {
            Button {
                _ = appState.createNewTab(isPrivate: isPriv)
                HapticsManager.shared.pop()
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 40, height: 40)
                        .background(pillColor, in: Circle())
                    Text(tr("pull_new_tab")).font(.caption2).foregroundStyle(.secondary)
                }
                .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)

            Button {
                Task { _ = await webManager.checkAndApplyAdGuardOTA(force: true) }
                HapticsManager.shared.tap()
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 40, height: 40)
                        .background(pillColor, in: Circle())
                    Text(tr("pull_reload")).font(.caption2).foregroundStyle(.secondary)
                }
                .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)

            Button {
                appState.closeTab(id: tab.id)
                HapticsManager.shared.tap()
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 40, height: 40)
                        .background(pillColor, in: Circle())
                    Text(tr("pull_close_tab")).font(.caption2).foregroundStyle(.secondary)
                }
                .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
        }
        .opacity(min(1.0, Double(pullOffset - 14) / 36.0))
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
