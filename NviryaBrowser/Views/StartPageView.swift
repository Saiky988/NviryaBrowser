import SwiftUI

/// Chrome iOS-inspired Start Page for Nvism:
/// - Sharp editorial wordmark (`Nvism.`) — no rounded/rainbow font
/// - Non-overlapping Pull-Down header with true squish-and-stretch ink droplet (`↻` 0°→45° → `+` / `×`)
/// - Strictly resets on scroll-back / release (never sticks or double-triggers!)
struct StartPageView: View {
    let tab: BrowserTab
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    @State private var showAddShortcutAlert = false
    @State private var newShortcutTitle = ""
    @State private var newShortcutURL = ""

    // Strict Chrome Pull-Down State (Single Source of Truth)
    @State private var pullOffset: CGFloat = 0
    @State private var pullExpanded = false
    @State private var pullLockedUntilTop = false
    @State private var isAtTop = true
    @State private var activePullSlot: PullSlot = .reload
    @State private var dragStretchX: CGFloat = 0 // continuous horizontal drag delta while expanded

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

            ScrollView(showsIndicators: false) {
                VStack(spacing: 13) {
                    // Non-overlapping Pull-Down Slot (pushes content down cleanly, NEVER covers Nvism!)
                    if pullOffset > 8 || pullExpanded {
                        chromeInkPullBar
                            .frame(height: pullExpanded ? 78 : min(72, pullOffset * 0.95))
                            .transition(.move(edge: .top).combined(with: .scale(scale: 0.90)))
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
                    .padding(.top, pullExpanded ? 2 : (isPC ? 6 : 8))

                    // 2. Sharp Editorial Wordmark (`Nvism.`) — zero rounded/rainbow childish style
                    VStack(spacing: 4) {
                        if isPriv {
                            Image(systemName: "eyeglasses")
                                .font(.system(size: 36, weight: .light))
                                .foregroundStyle(.white.opacity(0.9))
                        }
                        wordmarkView(isNarrow: isNarrow)
                    }
                    .padding(.top, isPC ? 2 : 6)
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
                                .buttonStyle(NVSpringButtonStyle(scale: 0.92))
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
                            .buttonStyle(NVSpringButtonStyle(scale: 0.92))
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
                                .buttonStyle(NVSpringButtonStyle(scale: 0.985))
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
                // Strict release reset when scrolling away from top
                if offset > 8 {
                    if pullExpanded || pullOffset > 0 {
                        resetPullGesture()
                    }
                    pullLockedUntilTop = false
                    return
                }
                if !pullExpanded && !pullLockedUntilTop {
                    let pulled = max(0, -offset)
                    pullOffset = pulled
                    if pulled > 68 {
                        activatePullExpansion()
                    }
                }
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 10)
                    .onChanged { value in
                        // If user drags back up sharply while expanded, dismiss cleanly without triggering!
                        if pullExpanded {
                            if value.translation.height < -30 {
                                resetPullGesture()
                                pullLockedUntilTop = true
                                return
                            }
                            let clampedX = max(-108, min(108, value.translation.width))
                            dragStretchX = clampedX
                            let next: PullSlot = clampedX < -46 ? .newTab : (clampedX > 46 ? .closeTab : .reload)
                            if next != activePullSlot {
                                activePullSlot = next
                                HapticsManager.shared.select()
                            }
                        } else if isAtTop && !pullLockedUntilTop && value.translation.height > 12 {
                            pullOffset = max(pullOffset, value.translation.height * 0.72)
                            if value.translation.height > 92 {
                                activatePullExpansion()
                            }
                        }
                    }
                    .onEnded { value in
                        if pullExpanded {
                            // Only execute if user didn't cancel by sliding upward
                            if value.translation.height >= -20 {
                                executePullAction(activePullSlot)
                            }
                            resetPullGesture()
                            pullLockedUntilTop = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                pullLockedUntilTop = false
                            }
                        } else if pullOffset > 0 {
                            resetPullGesture()
                        }
                    }
            )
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

    // MARK: - Sharp Editorial Wordmark (`Nvism.` — zero rounded/rainbow vibe)

    @ViewBuilder
    private func wordmarkView(isNarrow: Bool) -> some View {
        let fontSize: CGFloat = isNarrow ? 28 : (isPC ? 36 : 42)
        if isPriv || hasWallpaper {
            HStack(spacing: 0) {
                Text(isPriv ? tr("private_mode") : "Nvism")
                    .foregroundStyle(.white)
                if !isPriv {
                    Text(".")
                        .foregroundStyle(Color(red: 0.376, green: 0.647, blue: 0.980)) // #60A5FA
                }
            }
            .font(.system(size: fontSize, weight: .bold, design: .default))
            .tracking(-1.3)
        } else {
            HStack(spacing: 0) {
                Text("Nvism")
                    .foregroundStyle(Color.primary)
                Text(".")
                    .foregroundStyle(accent)
            }
            .font(.system(size: fontSize, weight: .bold, design: .default))
            .tracking(-1.4)
        }
    }

    // MARK: - True Squish & Stretch Ink-Drop Pull Bar

    private var chromeInkPullBar: some View {
        let rotateProgress = min(1.0, max(0.0, pullOffset / 60.0))
        let angle = pullExpanded ? 45.0 : Double(rotateProgress * 45.0)
        // Continuous rubber-band horizontal stretch + vertical squish!
        let stretchAmt = abs(dragStretchX)
        let normStretch = min(1.0, stretchAmt / 96.0)
        let baseSize: CGFloat = 54
        let inkWidth = pullExpanded ? (baseSize + stretchAmt * 0.96) : baseSize
        let inkHeight = pullExpanded ? (baseSize - normStretch * 10.0) : baseSize
        let inkCenterX = pullExpanded ? (dragStretchX * 0.48) : 0

        return VStack(spacing: 4) {
            ZStack {
                if pullExpanded {
                    Capsule()
                        .fill(isPriv ? Color.white.opacity(0.18) : NVColor.pill)
                        .frame(width: inkWidth, height: inkHeight)
                        .offset(x: inkCenterX)
                        .animation(.interactiveSpring(response: 0.22, dampingFraction: 0.78), value: dragStretchX)
                }

                // Left: New Tab `+`
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(isPriv ? .white : .primary)
                    .frame(width: 54, height: 54)
                    .offset(x: pullExpanded ? PullSlot.newTab.offsetX : 0)
                    .scaleEffect(pullExpanded ? (activePullSlot == .newTab ? 1.12 : 0.92) : 0.35)
                    .opacity(pullExpanded ? (activePullSlot == .newTab ? 1.0 : 0.65) : 0)

                // Center: Reload `↻` (rotates 0° → 45°)
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(isPriv ? .white : .primary)
                    .rotationEffect(.degrees(angle))
                    .frame(width: 54, height: 54)
                    .scaleEffect(pullExpanded && activePullSlot == .reload ? 1.10 : 1.0)
                    .opacity(pullExpanded ? (activePullSlot == .reload ? 1.0 : 0.65) : Double(rotateProgress))

                // Right: Close Tab `×`
                Image(systemName: "xmark")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(isPriv ? .white : .primary)
                    .frame(width: 54, height: 54)
                    .offset(x: pullExpanded ? PullSlot.closeTab.offsetX : 0)
                    .scaleEffect(pullExpanded ? (activePullSlot == .closeTab ? 1.12 : 0.92) : 0.35)
                    .opacity(pullExpanded ? (activePullSlot == .closeTab ? 1.0 : 0.65) : 0)
            }
            .frame(height: 54)

            if pullExpanded {
                Text(slotLabel(activePullSlot))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isPriv ? Color.white.opacity(0.8) : .secondary)
                    .offset(x: activePullSlot.offsetX)
                    .animation(NVSpring.snappy, value: activePullSlot)
            }
        }
        .padding(.top, 4)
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
        dragStretchX = 0
        withAnimation(NVSpring.bouncy) {
            pullExpanded = true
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
        withAnimation(NVSpring.snappy) {
            pullExpanded = false
            pullOffset = 0
            activePullSlot = .reload
            dragStretchX = 0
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
        .buttonStyle(NVSpringButtonStyle(scale: 0.92))
    }
}
