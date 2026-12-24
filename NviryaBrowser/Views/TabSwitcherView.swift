import SwiftUI

/// Chrome iOS-inspired Tab Switcher:
/// - Top bar: Search (left) · 3-segment pill (`Incognito` | `[N]` | `Groups`) · Menu `⋯` (right)
/// - 2-column grid (3 in landscape) with integrated favicon+title+`×` header inside each card
/// - Active card highlighted with a single clean accent border
/// - Bottom bar: centered circular accent `+` button and `Done` on the right
struct TabSwitcherView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    @State private var searchQuery = ""
    @State private var showSearchBar = false
    @State private var showGroupsStrip = false
    @State private var showNewGroupAlert = false
    @State private var newGroupName = ""
    @Namespace private var segmentNS

    private var lang: AppLanguage { appState.settings.language }
    private func tr(_ key: String) -> String { L10n.t(key, lang: lang) }
    private var accent: Color { appState.settings.accent.color }

    private var filteredTabs: [BrowserTab] {
        let base = appState.visibleTabs
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return base }
        return base.filter {
            $0.title.lowercased().contains(q) || $0.urlString.lowercased().contains(q)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: isLandscape ? 3 : 2)
            let canvas = appState.isPrivateMode ? NVColor.privateCanvas : NVColor.canvas

            ZStack {
                canvas.ignoresSafeArea()

                VStack(spacing: 0) {
                    // Top Bar (exact Chrome iOS rhythm)
                    HStack(spacing: 10) {
                        Button {
                            withAnimation(NVSpring.snappy) {
                                showSearchBar.toggle()
                                if !showSearchBar { searchQuery = "" }
                            }
                            HapticsManager.shared.tap()
                        } label: {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(appState.isPrivateMode ? .white : .primary)
                                .frame(width: 40, height: 40)
                        }
                        .buttonStyle(NVSpringButtonStyle())

                        Spacer(minLength: 4)

                        // Centered 3-segment mode pill (Incognito | [N] | Groups)
                        HStack(spacing: 2) {
                            segmentButton(isSelected: appState.isPrivateMode) {
                                withAnimation(NVSpring.snappy) {
                                    appState.isPrivateMode = true
                                    showGroupsStrip = false
                                    if appState.visibleTabs.isEmpty {
                                        _ = appState.createNewTab(isPrivate: true)
                                    }
                                }
                                HapticsManager.shared.select()
                            } label: {
                                Image(systemName: "eyeglasses")
                                    .font(.system(size: 16, weight: .medium))
                            }

                            segmentButton(isSelected: !appState.isPrivateMode && !showGroupsStrip) {
                                withAnimation(NVSpring.snappy) {
                                    appState.isPrivateMode = false
                                    showGroupsStrip = false
                                }
                                HapticsManager.shared.select()
                            } label: {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .strokeBorder(lineWidth: 1.6)
                                        .frame(width: 19, height: 19)
                                    Text("\(appState.tabs.filter { !$0.isPrivate }.count)")
                                        .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                                }
                            }

                            segmentButton(isSelected: showGroupsStrip) {
                                withAnimation(NVSpring.snappy) {
                                    appState.isPrivateMode = false
                                    showGroupsStrip.toggle()
                                }
                                HapticsManager.shared.select()
                            } label: {
                                Image(systemName: "square.grid.2x2")
                                    .font(.system(size: 15, weight: .medium))
                            }
                        }
                        .padding(3)
                        .background(
                            appState.isPrivateMode ? Color.white.opacity(0.12) : NVColor.pill,
                            in: Capsule()
                        )

                        Spacer(minLength: 4)

                        // Overflow Menu `⋯`
                        Menu {
                            Button(tr("new_tab_group"), systemImage: "folder.badge.plus") {
                                showNewGroupAlert = true
                            }
                            if !appState.recentlyClosedTabs.isEmpty {
                                Menu("Recently Closed", systemImage: "clock.arrow.circlepath") {
                                    ForEach(appState.recentlyClosedTabs.prefix(8)) { closed in
                                        Button(closed.title) {
                                            var copy = closed
                                            copy.id = UUID()
                                            appState.tabs.append(copy)
                                            appState.activeTabID = copy.id
                                            appState.recentlyClosedTabs.removeAll { $0.id == closed.id }
                                            dismiss()
                                        }
                                    }
                                }
                            }
                            Divider()
                            Button(tr("close_all_tabs"), systemImage: "xmark", role: .destructive) {
                                let toClose = filteredTabs
                                for t in toClose {
                                    webManager.removeWebView(for: t.id)
                                    appState.closeTab(id: t.id)
                                }
                                if appState.visibleTabs.isEmpty {
                                    _ = appState.createNewTab(isPrivate: appState.isPrivateMode)
                                }
                            }
                            if filteredTabs.count > 1, let activeID = appState.activeTabID {
                                Button(tr("close_other_tabs"), systemImage: "xmark.square", role: .destructive) {
                                    let others = filteredTabs.filter { $0.id != activeID }
                                    for o in others {
                                        webManager.removeWebView(for: o.id)
                                        appState.closeTab(id: o.id)
                                    }
                                }
                            }
                            Button(tr("clear_browsing_data"), systemImage: "trash", role: .destructive) {
                                Task {
                                    await appState.privacy.clearAllWebsiteData()
                                    appState.history.removeAll()
                                    webManager.thumbnails.removeAll()
                                    appState.saveState()
                                    appState.showToast(tr("cache_cleared_toast"))
                                }
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(appState.isPrivateMode ? .white : .primary)
                                .frame(width: 40, height: 40)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .padding(.bottom, 8)

                    // Optional expandable Search Bar
                    if showSearchBar {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            TextField(tr("search_open_tabs"), text: $searchQuery)
                                .font(.subheadline)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                            if !searchQuery.isEmpty {
                                Button { searchQuery = "" } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 38)
                        .background(appState.isPrivateMode ? Color.white.opacity(0.10) : NVColor.card, in: Capsule())
                        .padding(.horizontal, 16)
                        .padding(.bottom, 10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    // Optional Tab Groups Strip
                    if showGroupsStrip {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(appState.tabGroups) { group in
                                    let selected = !appState.isPrivateMode && appState.selectedGroupID == group.id
                                    Button {
                                        withAnimation(NVSpring.snappy) {
                                            appState.isPrivateMode = false
                                            appState.selectedGroupID = group.id
                                        }
                                        HapticsManager.shared.select()
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: group.icon).font(.caption)
                                            Text(group.name).font(.caption.weight(.medium))
                                        }
                                        .padding(.horizontal, 12)
                                        .frame(height: 32)
                                        .background(selected ? accent : NVColor.card, in: Capsule())
                                        .foregroundStyle(selected ? Color.white : Color.primary)
                                    }
                                    .buttonStyle(NVSpringButtonStyle())
                                }
                                Button { showNewGroupAlert = true } label: {
                                    Image(systemName: "plus")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .frame(width: 32, height: 32)
                                        .background(NVColor.card, in: Circle())
                                }
                                .buttonStyle(NVSpringButtonStyle())
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, 10)
                        }
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    // Main Grid or Private Face ID Vault
                    if appState.isPrivateMode && appState.settings.lockPrivateTabsWithFaceID && !appState.privacy.isPrivateBrowsingUnlocked {
                        Spacer()
                        privateLockGateView
                        Spacer()
                    } else {
                        ScrollView(showsIndicators: false) {
                            LazyVGrid(columns: columns, spacing: 12) {
                                ForEach(filteredTabs) { tab in
                                    ChromeTabCardView(
                                        tab: tab,
                                        isActive: tab.id == appState.activeTabID,
                                        isPrivateMode: appState.isPrivateMode,
                                        accent: accent,
                                        otherTabsCount: filteredTabs.count - 1,
                                        onSelect: {
                                            withAnimation(NVSpring.snappy) {
                                                appState.activeTabID = tab.id
                                            }
                                            HapticsManager.shared.tap()
                                            dismiss()
                                        },
                                        onClose: {
                                            withAnimation(NVSpring.snappy) {
                                                webManager.removeWebView(for: tab.id)
                                                appState.closeTab(id: tab.id)
                                            }
                                        },
                                        onCloseOthers: {
                                            let others = filteredTabs.filter { $0.id != tab.id }
                                            withAnimation(NVSpring.snappy) {
                                                for o in others {
                                                    webManager.removeWebView(for: o.id)
                                                    appState.closeTab(id: o.id)
                                                }
                                                appState.activeTabID = tab.id
                                            }
                                            HapticsManager.shared.success()
                                        },
                                        onDismissSheet: { dismiss() }
                                    )
                                    .transition(.scale(scale: 0.92).combined(with: .opacity))
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.top, 4)
                            .padding(.bottom, 86)
                            .animation(NVSpring.snappy, value: filteredTabs.map(\.id))
                        }
                    }
                }

                // Bottom Bar: centered circular accent `+` & `Done` on right (exact Chrome iOS!)
                VStack {
                    Spacer()
                    ZStack {
                        HStack {
                            Spacer()
                            Button { dismiss() } label: {
                                Text(tr("done"))
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(appState.isPrivateMode ? .white : .primary)
                                    .padding(.horizontal, 12)
                                    .frame(height: 44)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 12)

                        Button {
                            _ = appState.createNewTab()
                            dismiss()
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 22, weight: .medium))
                                .foregroundStyle(.white)
                                .frame(width: 46, height: 46)
                                .background(accent, in: Circle())
                        }
                        .buttonStyle(NVSpringButtonStyle())
                    }
                    .padding(.vertical, 8)
                    .background(canvas.opacity(0.94).ignoresSafeArea(edges: .bottom))
                }
            }
        }
        .alert(tr("new_tab_group"), isPresented: $showNewGroupAlert) {
            TextField("Name", text: $newGroupName)
            Button("Create") {
                let trimmed = newGroupName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    let g = TabGroup(name: trimmed, icon: "folder", accent: appState.settings.accent)
                    appState.tabGroups.append(g)
                    appState.selectedGroupID = g.id
                    appState.isPrivateMode = false
                    appState.saveState()
                }
                newGroupName = ""
            }
            Button(tr("cancel"), role: .cancel) { newGroupName = "" }
        }
    }

    private func segmentButton<Label: View>(isSelected: Bool, action: @escaping () -> Void, @ViewBuilder label: () -> Label) -> some View {
        Button(action: action) {
            label()
                .foregroundStyle(
                    isSelected
                        ? (appState.isPrivateMode ? Color.black : Color.primary)
                        : (appState.isPrivateMode ? Color.white.opacity(0.75) : Color.primary.opacity(0.72))
                )
                .frame(width: 52, height: 34)
                .background {
                    if isSelected {
                        Capsule()
                            .fill(appState.isPrivateMode ? Color.white : NVColor.card)
                            .matchedGeometryEffect(id: "activeTabSegment", in: segmentNS)
                    }
                }
        }
        .buttonStyle(.plain)
        .animation(NVSpring.bouncy, value: isSelected)
    }

    private var privateLockGateView: some View {
        VStack(spacing: 14) {
            Image(systemName: "faceid")
                .font(.system(size: 44))
                .foregroundStyle(.white.opacity(0.9))
            Text(tr("private_vault_title"))
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
            Button(tr("private_vault_unlock")) {
                Task { _ = await appState.privacy.authenticatePrivateBrowsing() }
            }
            .buttonStyle(.borderedProminent)
            .tint(accent)
        }
    }
}

// MARK: - Chrome-Style Tab Card (Integrated Header Row + Full-Bleed Preview)

private struct ChromeTabCardView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    let tab: BrowserTab
    let isActive: Bool
    let isPrivateMode: Bool
    let accent: Color
    let otherTabsCount: Int
    let onSelect: () -> Void
    let onClose: () -> Void
    let onCloseOthers: () -> Void
    let onDismissSheet: () -> Void

    @State private var dragOffsetX: CGFloat = 0
    @State private var isSwipingHorizontally = false

    private func tr(_ key: String) -> String { L10n.t(key, lang: appState.settings.language) }

    var body: some View {
        let cardBG = isPrivateMode ? NVColor.privateCard : NVColor.card
        VStack(spacing: 0) {
            // Integrated Header Row: Favicon + Title + Close X
            HStack(spacing: 6) {
                if tab.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(accent)
                } else if tab.isStartPage {
                    Image(systemName: tab.isPrivate ? "eyeglasses" : "safari")
                        .font(.system(size: 12))
                        .foregroundStyle(isPrivateMode ? Color.white.opacity(0.75) : accent)
                } else {
                    WebsiteFaviconView(urlString: tab.urlString, size: 14, tint: .secondary)
                }

                Text(tab.title.isEmpty ? tr("start_page") : tab.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isPrivateMode ? .white : .primary)
                    .lineLimit(1)

                Spacer(minLength: 2)

                Button {
                    HapticsManager.shared.tap()
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(isPrivateMode ? Color.white.opacity(0.75) : Color.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(cardBG)

            // Preview area
            GeometryReader { thumbGeo in
                if let thumb = webManager.thumbnails[tab.id] {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFill()
                        .frame(width: thumbGeo.size.width, height: thumbGeo.size.height, alignment: .top)
                        .clipped()
                } else {
                    VStack(spacing: 6) {
                        if tab.isStartPage {
                            Image("LaunchLogo")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 34, height: 34)
                                .opacity(0.85)
                        } else {
                            WebsiteFaviconView(urlString: tab.urlString, size: 28, tint: .secondary)
                        }
                        Text(tab.host.isEmpty ? tr("new_tab") : tab.host)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(isPrivateMode ? Color.black.opacity(0.24) : NVColor.canvas.opacity(0.6))
                }
            }
            .frame(height: 168)
            .clipped()
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isActive ? accent : NVColor.hairline, lineWidth: isActive ? 2.5 : 0.75)
        )
        .offset(x: dragOffsetX)
        .opacity(max(0.25, 1.0 - Double(-dragOffsetX) / 220.0))
        .onTapGesture { onSelect() }
        .simultaneousGesture(
            DragGesture(minimumDistance: 16, coordinateSpace: .local)
                .onChanged { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    if !isSwipingHorizontally {
                        if abs(dx) > abs(dy) * 1.35 && dx < 0 {
                            isSwipingHorizontally = true
                        } else {
                            return
                        }
                    }
                    dragOffsetX = min(0, dx)
                }
                .onEnded { value in
                    guard isSwipingHorizontally else { return }
                    isSwipingHorizontally = false
                    let shouldClose = value.translation.width < -82 || value.predictedEndTranslation.width < -145
                    if shouldClose {
                        HapticsManager.shared.tap()
                        withAnimation(.easeOut(duration: 0.16)) { dragOffsetX = -320 }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { onClose() }
                    } else {
                        withAnimation(NVSpring.bouncy) { dragOffsetX = 0 }
                    }
                }
        )
        .contextMenu {
            Button(tr("popout_bubble"), systemImage: "bubble.left") {
                onDismissSheet()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    appState.popOutToFloatingBubble(tabID: tab.id)
                }
            }
            if !tab.urlString.isEmpty {
                Button(tr("copy_url"), systemImage: "doc.on.doc") {
                    appState.copyToClipboard(tab.urlString, sourceHost: tab.host)
                    HapticsManager.shared.tap()
                    appState.showToast(tr("copied_clean_url"))
                }
            }
            Button(tab.isPinned ? "Unpin" : "Pin", systemImage: tab.isPinned ? "pin.slash" : "pin") {
                appState.togglePinTab(id: tab.id)
            }
            Button("Duplicate", systemImage: "plus.square.on.square") {
                appState.duplicateTab(id: tab.id)
            }
            Button(tr("split_view"), systemImage: "rectangle.split.2x1") {
                appState.secondaryTabID = tab.id
                appState.isSplitViewEnabled = true
                onDismissSheet()
            }
            if otherTabsCount > 0 {
                Button(tr("close_other_tabs"), systemImage: "xmark.square", role: .destructive) {
                    onCloseOthers()
                }
            }
            Button(tr("close"), systemImage: "xmark", role: .destructive) {
                onClose()
            }
        }
    }
}
