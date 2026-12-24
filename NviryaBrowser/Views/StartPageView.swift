import SwiftUI

/// Chrome iOS-inspired Start Page for Nvism:
/// - 5-color prism wordmark (`N` `v` `i` `s` `m`)
/// - Top-right Google/Nvism Account Avatar with clean concentric ring
/// - Elastic Ink-Drop Pull-Down gesture (`↻` rotates 0°→45° → `+` / `×` emerge → pill stretches like ink!)
struct StartPageView: View {
    let tab: BrowserTab
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    @State private var showAddShortcutAlert = false
    @State private var newShortcutTitle = ""
    @State private var newShortcutURL = ""

    // Chrome Ink-Drop Pull State
    @State private var pullOffset: CGFloat = 0
    @State private var pullExpanded = false
    @State private var isAtTop = true
    @State private var activePullSlot: PullSlot = .reload
    @State private var inkLeftX: CGFloat = 0
    @State private var inkRightX: CGFloat = 0

    private enum PullSlot: Int {
        case newTab = -1
        case reload = 0
        case closeTab = 1

        var offsetX: CGFloat { CGFloat(rawValue) * 96 }
    }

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
        if hasWallpaper { return NVColor.card.opacity(0.92) }
        return isPriv ? NVColor.privateCard : NVColor.card
    }

    private var pillColor: Color {
        if hasWallpaper { return Color.white.opacity(0.86) }
        return isPriv ? Color.white.opacity(0.10) : NVColor.pill
    }

    private var isAccountSignedIn: Bool {
        !appState.settings.accountName.isEmpty || !appState.settings.accountEmail.isEmpty || !appState.settings.accountAvatarURL.isEmpty
    }

    var body: some View {
        GeometryReader { geo in
            let isNarrow = geo.size.width < 280
            let hPad: CGFloat = isNarrow ? 12 : 16

            ZStack(alignment: .top) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 13) {
                        // Top breathing space when pull bar is active
                        Spacer().frame(height: pullExpanded ? 74 : min(56, pullOffset * 0.65))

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

                            Button {
                                appState.activeSheet = .account
                                HapticsManager.shared.tap()
                            } label: {
                                NvismAccountAvatarView(
                                    avatarURLString: appState.settings.accountAvatarURL,
                                    name: appState.settings.accountName,
                                    size: 34,
                                    showRing: isAccountSignedIn,
                                    gapColor: hasWallpaper ? Color.black.opacity(0.25) : canvasColor
                                )
                            }
                            .buttonStyle(NVSpringButtonStyle())
                        }
                        .padding(.horizontal, hPad)
                        .padding(.top, isPC ? 6 : 8)

                        // 2. Elevated 5-Color Chrome-Style Wordmark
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

                        // 4. Dual Equal Pill Quick Actions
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
                                            .background(isPriv ? Color.white.opacity(0.08) : NVColor.canvas, in: Circle())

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
                                            .background(isPriv ? Color.white.opacity(0.08) : NVColor.canvas, in: Circle())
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

                        // 6. Shortcuts Card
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
                    geo.contentOffset.y + geo.contentInsets.top
                } action: { _, offset in
                    isAtTop = offset <= 2
                    if !pullExpanded {
                        let pulled = max(0, -offset)
                        pullOffset = pulled
                        if pulled > 66 {
                            activatePullExpansion()
                        }
                    }
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 12)
                        .onChanged { value in
                            guard pullExpanded || (isAtTop && value.translation.height > 18) else { return }
                            if pullExpanded {
                                let dx = value.translation.width
                                let next: PullSlot = dx < -42 ? .newTab : (dx > 42 ? .closeTab : .reload)
                                if next != activePullSlot {
                                    moveInkDrop(to: next)
                                }
                            } else if value.translation.height > 66 {
                                activatePullExpansion()
                            }
                        }
                        .onEnded { _ in
                            if pullExpanded {
                                executePullAction(activePullSlot)
                                resetPullGesture()
                            }
                        }
                )

                // Floating Chrome Ink-Drop Pull-Down Overlay
                if pullOffset > 10 || pullExpanded {
                    chromeInkPullBar
                        .padding(.top, 10)
                        .allowsHitTesting(false)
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

    // MARK: - 5-Color Chrome-Style Nvism Wordmark

    @ViewBuilder
    private func wordmarkView(isNarrow: Bool) -> some View {
        let fontSize: CGFloat = isNarrow ? 28 : (isPC ? 36 : 42)
        if isPriv || hasWallpaper {
            Text(isPriv ? tr("private_mode") : "Nvism")
                .font(.system(size: fontSize, weight: .bold, design: .rounded))
                .tracking(-0.5)
                .foregroundStyle(.white)
        } else {
            HStack(spacing: -0.6) {
                Text("N").foregroundStyle(Color(red: 0.145, green: 0.388, blue: 0.922)) // #2563EB
                Text("v").foregroundStyle(Color(red: 0.024, green: 0.714, blue: 0.831)) // #06B6D4
                Text("i").foregroundStyle(Color(red: 0.388, green: 0.400, blue: 0.945)) // #6366F1
                Text("s").foregroundStyle(Color(red: 0.925, green: 0.286, blue: 0.600)) // #EC4899
                Text("m").foregroundStyle(Color(red: 0.976, green: 0.451, blue: 0.086)) // #F97316
            }
            .font(.system(size: fontSize, weight: .bold, design: .rounded))
        }
    }

    // MARK: - Elastic Chrome Ink-Drop Pull Bar

    private var chromeInkPullBar: some View {
        let rotateProgress = min(1.0, max(0.0, pullOffset / 60.0))
        let angle = pullExpanded ? 45.0 : Double(rotateProgress * 45.0)
        let inkBaseSize: CGFloat = 56
        let inkWidth = max(inkBaseSize, inkBaseSize + (inkRightX - inkLeftX))
        let inkCenterX = (inkLeftX + inkRightX) / 2.0

        return VStack(spacing: 6) {
            ZStack {
                // Elastic Ink-Drop Pill (dual-spring stretching droplet!)
                if pullExpanded {
                    Capsule()
                        .fill(isPriv ? Color.white.opacity(0.18) : NVColor.pill)
                        .frame(width: inkWidth, height: inkBaseSize)
                        .offset(x: inkCenterX)
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                }

                // Left: New Tab `+` (emerges from center & fades in)
                Image(systemName: "plus")
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(isPriv ? .white : .primary)
                    .frame(width: 56, height: 56)
                    .offset(x: pullExpanded ? PullSlot.newTab.offsetX : 0)
                    .opacity(pullExpanded ? (activePullSlot == .newTab ? 1.0 : 0.72) : 0)
                    .scaleEffect(pullExpanded ? (activePullSlot == .newTab ? 1.08 : 0.95) : 0.4)

                // Center: Reload `↻` (rotates 0° → 45°)
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(isPriv ? .white : (pullExpanded && activePullSlot == .reload ? Color.primary : Color.primary.opacity(0.8)))
                    .rotationEffect(.degrees(angle))
                    .frame(width: 56, height: 56)
                    .opacity(pullExpanded ? (activePullSlot == .reload ? 1.0 : 0.72) : min(1.0, Double(rotateProgress)))
                    .scaleEffect(pullExpanded && activePullSlot == .reload ? 1.08 : 1.0)

                // Right: Close Tab `×` (emerges from center & fades in)
                Image(systemName: "xmark")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(isPriv ? .white : .primary)
                    .frame(width: 56, height: 56)
                    .offset(x: pullExpanded ? PullSlot.closeTab.offsetX : 0)
                    .opacity(pullExpanded ? (activePullSlot == .closeTab ? 1.0 : 0.72) : 0)
                    .scaleEffect(pullExpanded ? (activePullSlot == .closeTab ? 1.08 : 0.95) : 0.4)
            }
            .frame(height: 58)

            // Dynamic caption underneath active slot
            if pullExpanded {
                Text(slotLabel(activePullSlot))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(isPriv ? Color.white.opacity(0.8) : .secondary)
                    .offset(x: activePullSlot.offsetX)
                    .animation(NVSpring.snappy, value: activePullSlot)
                    .transition(.opacity)
            }
        }
    }

    private func slotLabel(_ slot: PullSlot) -> String {
        switch slot {
        case .newTab: return tr("pull_new_tab")
        case .reload: return tr("pull_reload")
        case .closeTab: return tr("pull_close_tab")
        }
    }

    private func activatePullExpansion() {
        guard !pullExpanded else { return }
        HapticsManager.shared.pop()
        activePullSlot = .reload
        inkLeftX = 0
        inkRightX = 0
        withAnimation(.spring(response: 0.30, dampingFraction: 0.76)) {
            pullExpanded = true
        }
    }

    private func moveInkDrop(to target: PullSlot) {
        let goingRight = target.offsetX > activePullSlot.offsetX
        activePullSlot = target
        HapticsManager.shared.select()

        // Leading edge snaps fast, trailing edge follows slower = elastic ink droplet stretch!
        let fast = Animation.spring(response: 0.20, dampingFraction: 0.78)
        let slow = Animation.spring(response: 0.36, dampingFraction: 0.80)

        withAnimation(goingRight ? slow : fast) {
            inkLeftX = target.offsetX
        }
        withAnimation(goingRight ? fast : slow) {
            inkRightX = target.offsetX
        }
    }

    private func executePullAction(_ slot: PullSlot) {
        switch slot {
        case .newTab:
            _ = appState.createNewTab(isPrivate: isPriv)
            HapticsManager.shared.success()
        case .reload:
            Task { _ = await webManager.checkAndApplyAdGuardOTA(force: true) }
            HapticsManager.shared.tap()
        case .closeTab:
            appState.closeTab(id: tab.id)
            HapticsManager.shared.tap()
        }
    }

    private func resetPullGesture() {
        withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
            pullExpanded = false
            pullOffset = 0
            activePullSlot = .reload
            inkLeftX = 0
            inkRightX = 0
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
