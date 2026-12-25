import SwiftUI
import UIKit

/// Chrome iOS-inspired Start Page for Nvism with a true 3-layer Pull-to-Refresh gesture:
/// 1. Magnetic detent (~65% threshold) + elastic rubber-band pill stretch
/// 2. Armed state (visibly swelled pill + medium haptic signaling ready-to-fire)
/// 3. Commit expansion & fade ripple on release (or smooth retract when cancelled / unarmed)
struct StartPageView: View {
    let tab: BrowserTab
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    @State private var showAddShortcutAlert = false
    @State private var newShortcutTitle = ""
    @State private var newShortcutURL = ""

    // 3-Layer Chrome Pull Gesture State
    @State private var pullDepth: CGFloat = 0          // vertical pull amount (pt)
    @State private var isDraggingPull = false          // tracks active finger drag (1:1 response)
    @State private var pullVisible = false             // tray open
    @State private var isArmed = false                 // passed vertical commit threshold
    @State private var isCommitting = false            // Layer 3 ripple animation playing
    @State private var commitScale: CGFloat = 1.0
    @State private var commitOpacity: Double = 1.0
    @State private var pullLocked = false              // prevents double-trigger during cooldown
    @State private var pullStartedAt: Date?            // guards against accidental instant flicks
    @State private var armedAt: Date?                  // requires brief dwell or deep pull
    @State private var fingerX: CGFloat = 0            // continuous finger X relative to center
    @State private var activePullSlot: PullSlot = .reload

    private let slotSpacing: CGFloat = 94
    private let snapThreshold: CGFloat = 61            // ~65% of slotSpacing (magnetic detent)
    private let openThreshold: CGFloat = 14            // responsive fade-in starts early
    private let revealStart: CGFloat = 38              // side icons emerge after initial spin
    private let armThreshold: CGFloat = 94             // deliberate pull required to arm action

    private enum PullSlot: Int {
        case newTab = -1
        case reload = 0
        case closeTab = 1

        func centerX(spacing: CGFloat) -> CGFloat { CGFloat(rawValue) * spacing }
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
            let contentShiftY: CGFloat = (pullVisible && !isCommitting) ? min(104, max(0, pullDepth * 0.76)) : 0
            let continuousTrayOpacity: Double = isCommitting
                ? commitOpacity
                : min(1.0, max(0.0, Double((pullDepth - openThreshold) / 28.0)))

            ZStack(alignment: .top) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 13) {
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

                    // 2. Sharp Editorial Wordmark (`Nvism.`)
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
                .background {
                    StartPagePullGestureBridge(
                        isEnabled: !isCommitting && !pullLocked,
                        onBegin: handlePullBegin,
                        onChange: handlePullChange,
                        onEnd: handlePullEnd,
                        onCancel: resetPullImmediately
                    )
                }
                .frame(maxWidth: isPC ? 640 : .infinity)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 24)
            }
            .offset(y: contentShiftY)
            .animation(isDraggingPull ? nil : .spring(response: 0.28, dampingFraction: 0.84), value: contentShiftY)

                // Full-width unclipped overlay tray inside safe area (continuous finger-driven opacity & rotation!)
                if pullVisible || isCommitting {
                    chromeThreeLayerPullBar
                        .frame(maxWidth: .infinity)
                        .padding(.top, 10)
                        .opacity(continuousTrayOpacity)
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

    // MARK: - Sharp Editorial Wordmark (`Nvism.`)

    @ViewBuilder
    private func wordmarkView(isNarrow: Bool) -> some View {
        let fontSize: CGFloat = isNarrow ? 28 : (isPC ? 36 : 42)
        if isPriv || hasWallpaper {
            HStack(spacing: 0) {
                Text(isPriv ? tr("private_mode") : "Nvism")
                    .foregroundStyle(.white)
                if !isPriv {
                    Text(".")
                        .foregroundStyle(Color(red: 0.376, green: 0.647, blue: 0.980))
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

    // MARK: - 3-Layer Chrome Pull-to-Refresh Tray

    private var chromeThreeLayerPullBar: some View {
        let anchorX = activePullSlot.centerX(spacing: slotSpacing)
        let rubberDelta = (fingerX - anchorX) * 0.42 // gentle rubber-band toward next detent
        let clampedStretch = max(-slotSpacing * 0.56, min(slotSpacing * 0.56, rubberDelta))

        // Pill base size swells clearly in Layer 2 (Armed state)
        let baseDiameter: CGFloat = isArmed ? 64 : 50
        let stretchAmt = abs(clampedStretch)
        let pillWidth = isCommitting ? baseDiameter : (baseDiameter + stretchAmt)
        let pillHeight = isCommitting ? baseDiameter : max(44, baseDiameter - stretchAmt * 0.14)
        let pillCenterX = isCommitting ? anchorX : (anchorX + clampedStretch * 0.45)

        let rotateProgress = min(1.0, max(0.0, Double((pullDepth - openThreshold) / max(1, armThreshold - openThreshold))))
        let rotateDeg = rotateProgress * 300.0
        let sideReveal = min(1.0, max(0.0, Double((pullDepth - revealStart) / 42.0)))
        let ringColor: Color = isPriv ? Color.white.opacity(isArmed ? 0.9 : 0.45) : (isArmed ? accent : Color.primary.opacity(0.32))

        return VStack(spacing: 4) {
            ZStack {
                // Elastic magnetic pill (Layer 1 stretch + Layer 2 armed swell + Layer 3 ripple expand/fade)
                Capsule()
                    .fill(isPriv ? Color.white.opacity(isArmed ? 0.24 : 0.14) : (isArmed ? NVColor.pill : NVColor.pill.opacity(0.75)))
                    .frame(width: pillWidth, height: pillHeight)
                    .offset(x: pillCenterX)
                    .scaleEffect(isCommitting ? commitScale : 1.0)
                    .opacity(isCommitting ? commitOpacity : 1.0)
                    .animation(.interactiveSpring(response: 0.20, dampingFraction: 0.78), value: fingerX)
                    .animation(.spring(response: 0.26, dampingFraction: 0.66), value: isArmed)

                // Progressive circular progress ring around center while pulling down
                if !isCommitting && activePullSlot == .reload {
                    Circle()
                        .trim(from: 0, to: CGFloat(rotateProgress))
                        .stroke(ringColor, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                        .frame(width: isArmed ? 64 : 50, height: isArmed ? 64 : 50)
                        .rotationEffect(.degrees(-90))
                        .opacity(rotateProgress > 0.05 && abs(fingerX) < 16 ? 1.0 : 0.0)
                        .animation(.spring(response: 0.24, dampingFraction: 0.72), value: isArmed)
                }

                // Left: New Tab `+` (emerges smoothly after initial spin)
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: activePullSlot == .newTab ? .semibold : .regular))
                    .foregroundStyle(isPriv ? .white : .primary)
                    .frame(width: 56, height: 56)
                    .offset(x: -slotSpacing * CGFloat(sideReveal))
                    .scaleEffect(activePullSlot == .newTab ? (isArmed ? 1.16 : 1.06) : (0.78 + 0.14 * sideReveal))
                    .opacity(sideReveal * (activePullSlot == .newTab ? 1.0 : 0.64) * (isCommitting && activePullSlot != .newTab ? 0.0 : 1.0))

                // Center: Reload `↻` (smooth continuous rotation tied to pull progress)
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 20, weight: activePullSlot == .reload ? .semibold : .regular))
                    .foregroundStyle(isPriv ? .white : (activePullSlot == .reload && isArmed ? accent : .primary))
                    .rotationEffect(.degrees(isArmed ? 360 : rotateDeg))
                    .frame(width: 56, height: 56)
                    .scaleEffect(activePullSlot == .reload ? (isArmed ? 1.14 : 1.02) : 0.92)
                    .opacity((activePullSlot == .reload ? 1.0 : 0.64) * (isCommitting && activePullSlot != .reload ? 0.0 : 1.0))
                    .animation(.spring(response: 0.24, dampingFraction: 0.74), value: isArmed)

                // Right: Close Tab `×`
                Image(systemName: "xmark")
                    .font(.system(size: 19, weight: activePullSlot == .closeTab ? .semibold : .regular))
                    .foregroundStyle(isPriv ? .white : .primary)
                    .frame(width: 56, height: 56)
                    .offset(x: slotSpacing * CGFloat(sideReveal))
                    .scaleEffect(activePullSlot == .closeTab ? (isArmed ? 1.16 : 1.06) : (0.78 + 0.14 * sideReveal))
                    .opacity(sideReveal * (activePullSlot == .closeTab ? 1.0 : 0.64) * (isCommitting && activePullSlot != .closeTab ? 0.0 : 1.0))
            }
            .frame(height: 68)

            // Caption only tracks snapped slot (never jumps prematurely!)
            Text(slotLabel(activePullSlot))
                .font(.caption2.weight(isArmed ? .semibold : .medium))
                .foregroundStyle(isPriv ? Color.white.opacity(isArmed ? 0.92 : 0.6) : (isArmed ? Color.primary.opacity(0.88) : Color.secondary))
                .offset(x: anchorX)
                .opacity(isCommitting ? 0.0 : max(0.0, sideReveal))
                .animation(.spring(response: 0.24, dampingFraction: 0.72), value: activePullSlot)
        }
    }

    private func slotLabel(_ slot: PullSlot) -> String {
        switch slot {
        case .newTab: return tr("pull_new_tab")
        case .reload: return tr("pull_reload")
        case .closeTab: return tr("pull_close_tab")
        }
    }

    private func triggerCommitAndAction(_ slot: PullSlot) {
        isDraggingPull = false
        isCommitting = true
        pullLocked = true
        commitScale = 1.0
        commitOpacity = 1.0
        HapticsManager.shared.success()

        withAnimation(.easeOut(duration: 0.24)) {
            commitScale = 2.35
            commitOpacity = 0.0
        }

        switch slot {
        case .newTab:
            _ = appState.createNewTab(isPrivate: isPriv)
        case .reload:
            Task {
                let updated = await webManager.checkAndApplyAdGuardOTA(force: true)
                if updated {
                    appState.showToast("\(tr("shield_ota_updated")) v\(appState.adGuardUpdater.activeVersion)")
                } else if appState.adGuardUpdater.lastError == nil {
                    appState.showToast(tr("shield_ota_up_to_date"))
                }
            }
        case .closeTab:
            appState.closeTab(id: tab.id)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) {
            isCommitting = false
            pullVisible = false
            isArmed = false
            pullDepth = 0
            fingerX = 0
            pullStartedAt = nil
            armedAt = nil
            activePullSlot = .reload
            commitScale = 1.0
            commitOpacity = 1.0
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                pullLocked = false
            }
        }
    }

    private func resetPullImmediately() {
        isDraggingPull = false
        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
            isArmed = false
            pullDepth = 0
            fingerX = 0
            activePullSlot = .reload
        }
        pullStartedAt = nil
        armedAt = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
            if !isCommitting && !isDraggingPull && pullDepth <= 1 {
                pullVisible = false
            }
        }
    }

    private func handlePullBegin() {
        guard !isCommitting, !pullLocked else { return }
        isDraggingPull = true
        pullStartedAt = Date()
        armedAt = nil
        activePullSlot = .reload
        fingerX = 0
        isArmed = false
        pullDepth = 0
    }

    private func handlePullChange(translation: CGPoint) {
        guard !isCommitting, !pullLocked else { return }
        if !isDraggingPull {
            isDraggingPull = true
            if pullStartedAt == nil { pullStartedAt = Date() }
        }
        let rawY = max(0, translation.y)
        // Smooth rubber-band damping across longer travel so spin & side reveal are always legible
        let dy = rawY <= 115 ? rawY * 0.78 : 89.7 + (rawY - 115) * 0.30
        pullDepth = dy

        if !pullVisible && dy >= openThreshold {
            pullVisible = true
        } else if pullVisible && dy < 6 {
            isArmed = false
            armedAt = nil
            pullVisible = false
            return
        }

        guard pullVisible else { return }

        // Layer 2: Armed State threshold with generous hysteresis
        let nextArmed = isArmed ? (dy >= armThreshold - 24) : (dy >= armThreshold)
        if nextArmed != isArmed {
            isArmed = nextArmed
            armedAt = nextArmed ? Date() : nil
            if nextArmed { HapticsManager.shared.medium() }
        }

        // Layer 1: Continuous rubber-band + Magnetic detent (~65% threshold)
        let clampedX = max(-slotSpacing * 1.15, min(slotSpacing * 1.15, translation.x))
        fingerX = clampedX

        let currentAnchor = activePullSlot.centerX(spacing: slotSpacing)
        let deltaFromAnchor = clampedX - currentAnchor
        var targetSlot = activePullSlot

        if activePullSlot == .reload {
            if deltaFromAnchor <= -snapThreshold { targetSlot = .newTab }
            else if deltaFromAnchor >= snapThreshold { targetSlot = .closeTab }
        } else if activePullSlot == .newTab {
            if deltaFromAnchor >= snapThreshold { targetSlot = .reload }
        } else if activePullSlot == .closeTab {
            if deltaFromAnchor <= -snapThreshold { targetSlot = .reload }
        }

        if targetSlot != activePullSlot {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.62)) {
                activePullSlot = targetSlot
            }
            HapticsManager.shared.select()
        }
    }

    private func handlePullEnd() {
        isDraggingPull = false
        guard !isCommitting else { return }
        guard pullVisible && isArmed else {
            resetPullImmediately()
            return
        }
        // Quick-flick guard: require intentional pull hold or deep drag before executing action
        let elapsed = Date().timeIntervalSince(pullStartedAt ?? .now)
        let dwell = Date().timeIntervalSince(armedAt ?? .now)
        let deepPull = pullDepth >= armThreshold + 18
        guard deepPull || (elapsed >= 0.16 && dwell >= 0.06) else {
            resetPullImmediately()
            return
        }
        triggerCommitAndAction(activePullSlot)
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

// MARK: - Exclusive UIKit Pan Gesture Bridge (Prevents UIScrollView fighting & premature .onEnded!)

private struct StartPagePullGestureBridge: UIViewRepresentable {
    var isEnabled: Bool
    var onBegin: () -> Void
    var onChange: (CGPoint) -> Void
    var onEnd: () -> Void
    var onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.isUserInteractionEnabled = false
        v.backgroundColor = .clear
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.parent = self
        DispatchQueue.main.async {
            context.coordinator.attachIfNeeded(from: uiView)
        }
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        coordinator.detach()
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: StartPagePullGestureBridge
        private weak var scrollView: UIScrollView?
        private var pan: UIPanGestureRecognizer?

        init(parent: StartPagePullGestureBridge) {
            self.parent = parent
        }

        func attachIfNeeded(from view: UIView) {
            guard scrollView == nil else { return }
            var current: UIView? = view.superview
            while let candidate = current {
                if let sv = candidate as? UIScrollView {
                    let g = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
                    g.name = "nvismStartPagePullPan"
                    g.delegate = self
                    g.cancelsTouchesInView = true
                    sv.addGestureRecognizer(g)
                    // ScrollView pan strictly yields whenever our vertical-at-top pull begins!
                    sv.panGestureRecognizer.require(toFail: g)
                    self.scrollView = sv
                    self.pan = g
                    break
                }
                current = candidate.superview
            }
        }

        func detach() {
            if let sv = scrollView, let g = pan {
                sv.removeGestureRecognizer(g)
            }
            scrollView = nil
            pan = nil
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            false
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard parent.isEnabled,
                  let pan = gestureRecognizer as? UIPanGestureRecognizer,
                  let sv = scrollView else { return false }

            // Allow pull reliably whenever scrolled near the top (tolerant to fractional rubber-band settle)
            let topOffset = -sv.adjustedContentInset.top
            guard sv.contentOffset.y <= topOffset + 8.0 else { return false }

            // Prefer translation vector (less noisy than velocity at initial touch), fall back to velocity.
            // Horizontal swipes inside Favorites naturally fail the vertical dominance check!
            let t = pan.translation(in: sv)
            let v = pan.velocity(in: sv)
            let dy = abs(t.y) >= 2 ? t.y : v.y
            let dx = abs(t.x) >= 2 ? t.x : v.x
            guard dy > 0 && abs(dy) > abs(dx) * 1.1 else { return false }

            return true
        }

        @objc private func handlePan(_ g: UIPanGestureRecognizer) {
            guard let sv = scrollView else { return }
            let translation = g.translation(in: sv)
            switch g.state {
            case .began:
                parent.onBegin()
                parent.onChange(translation)
            case .changed:
                parent.onChange(translation)
            case .ended:
                parent.onEnd()
            case .cancelled, .failed:
                parent.onCancel()
            default:
                break
            }
        }
    }
}
