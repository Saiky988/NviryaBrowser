import SwiftUI

struct TabSwitcherView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    @State private var searchQuery: String = ""
    @State private var showNewGroupAlert: Bool = false
    @State private var newGroupName: String = ""

    private func t(_ key: String) -> String {
        L10n.t(key, lang: appState.settings.language)
    }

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
            let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: isLandscape ? 3 : 2)

            ZStack {
                Color(uiColor: .systemGroupedBackground).ignoresSafeArea()

                VStack(spacing: 0) {
                    // Clean Top Group Switcher + Inline Search
                    VStack(spacing: 10) {
                        tabGroupsBar

                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            TextField(t("search_open_tabs"), text: $searchQuery)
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
                        .padding(.vertical, 9)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .padding(.horizontal, 16)
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 10)

                    // Body: Private Face ID Gate or Responsive Tab Grid
                    if appState.isPrivateMode && appState.settings.lockPrivateTabsWithFaceID && !appState.privacy.isPrivateBrowsingUnlocked {
                        Spacer()
                        privateLockGateView
                        Spacer()
                    } else {
                        ScrollView(showsIndicators: false) {
                            LazyVGrid(columns: columns, spacing: 14) {
                                ForEach(filteredTabs) { tab in
                                    SwipeableTabCardView(
                                    tab: tab,
                                    isActive: tab.id == appState.activeTabID,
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
                            .padding(.horizontal, 16)
                            .padding(.top, 4)
                            .padding(.bottom, 92)
                            .animation(NVSpring.bouncy, value: filteredTabs.map(\.id))
                        }
                    }
                }

                // Bottom Floating Liquid Glass Control Dock (One-Handed Safari iOS 18/26 Ergonomics)
                VStack {
                    Spacer()
                    HStack(spacing: 12) {
                        Button {
                            _ = appState.createNewTab()
                            dismiss()
                        } label: {
                            Image(systemName: "plus")
                                .font(.title3.weight(.semibold))
                                .frame(width: 46, height: 46)
                                .nvGlassCapsule()
                        }
                        .buttonStyle(NVSpringButtonStyle())

                        Spacer()

                        // Center Pill: Tab Count & Recently Closed Menu
                        HStack(spacing: 10) {
                            Text("\(filteredTabs.count) \(appState.isPrivateMode ? t("private") : t("tabs"))")
                                .font(.subheadline.weight(.semibold))
                            if !appState.recentlyClosedTabs.isEmpty {
                                Menu {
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
                                } label: {
                                    Image(systemName: "clock.arrow.circlepath")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(appState.settings.accent.color)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .frame(height: 46)
                        .nvGlassCapsule()

                        Spacer()

                        Button {
                            dismiss()
                        } label: {
                            Text(t("done"))
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 18)
                                .frame(height: 46)
                                .nvGlassCapsule()
                        }
                        .buttonStyle(NVSpringButtonStyle())
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
                }
            }
        }
        .alert("New Tab Group", isPresented: $showNewGroupAlert) {
            TextField("Group name", text: $newGroupName)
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
            Button(t("cancel"), role: .cancel) { newGroupName = "" }
        }
    }

    private var tabGroupsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                // Private Mode Pill
                Button {
                    withAnimation(NVSpring.bouncy) {
                        appState.isPrivateMode = true
                        if appState.visibleTabs.isEmpty {
                            _ = appState.createNewTab(isPrivate: true)
                        }
                    }
                    HapticsManager.shared.select()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "hand.raised.fill").font(.caption)
                        Text(t("private")).font(.caption.weight(.semibold))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(appState.isPrivateMode ? Color.purple : Color.secondary.opacity(0.14), in: Capsule())
                    .foregroundStyle(appState.isPrivateMode ? Color.white : Color.primary)
                }
                .buttonStyle(NVSpringButtonStyle())

                ForEach(appState.tabGroups) { group in
                    let selected = !appState.isPrivateMode && appState.selectedGroupID == group.id
                    Button {
                        withAnimation(NVSpring.bouncy) {
                            appState.isPrivateMode = false
                            appState.selectedGroupID = group.id
                        }
                        HapticsManager.shared.select()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: group.icon).font(.caption)
                            Text(group.name).font(.caption.weight(.semibold))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(selected ? group.accent.color : Color.secondary.opacity(0.14), in: Capsule())
                        .foregroundStyle(selected ? Color.white : Color.primary)
                    }
                    .buttonStyle(NVSpringButtonStyle())
                }

                Button {
                    showNewGroupAlert = true
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .frame(width: 30, height: 30)
                        .background(Color.secondary.opacity(0.14), in: Circle())
                }
                .buttonStyle(NVSpringButtonStyle())
            }
            .padding(.horizontal, 16)
        }
    }

    private var privateLockGateView: some View {
        VStack(spacing: 14) {
            Image(systemName: "faceid")
                .font(.system(size: 46))
                .foregroundStyle(appState.settings.accent.color)
            Text("Private Tabs Locked")
                .font(.title3.bold())
            Text("Authenticate to view your private session.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("Unlock") {
                Task { _ = await appState.privacy.authenticatePrivateBrowsing() }
            }
            .buttonStyle(.borderedProminent)
        }
    }
}

// MARK: - Swipe-Left-to-Close Interactive Tab Card

private struct SwipeableTabCardView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    let tab: BrowserTab
    let isActive: Bool
    let otherTabsCount: Int
    let onSelect: () -> Void
    let onClose: () -> Void
    let onCloseOthers: () -> Void
    let onDismissSheet: () -> Void

    @State private var dragOffsetX: CGFloat = 0
    @State private var isSwipingHorizontally: Bool = false

    private func t(_ key: String) -> String { L10n.t(key, lang: appState.settings.language) }

    var body: some View {
        ZStack(alignment: .trailing) {
            // Red Swipe-to-Close Reveal Pill behind the card
            if dragOffsetX < -10 {
                HStack {
                    Spacer()
                    VStack(spacing: 4) {
                        Image(systemName: "trash.fill")
                            .font(.system(size: 18, weight: .bold))
                        Text(t("close"))
                            .font(.caption2.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(maxHeight: .infinity)
                    .background(Color.red.opacity(min(1.0, Double(-dragOffsetX) / 85.0)), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
            }

            VStack(spacing: 0) {
                // Preview Thumbnail with Floating Easy-Tap Close Pill
                ZStack(alignment: .topTrailing) {
                    GeometryReader { thumbGeo in
                        if let thumb = webManager.thumbnails[tab.id] {
                            Image(uiImage: thumb)
                                .resizable()
                                .scaledToFill()
                                .frame(width: thumbGeo.size.width, height: thumbGeo.size.height, alignment: .top)
                                .clipped()
                        } else {
                            VStack(spacing: 8) {
                                if tab.isStartPage {
                                    Image(systemName: "safari")
                                        .font(.title2)
                                        .foregroundStyle(.secondary)
                                } else {
                                    WebsiteFaviconView(
                                        urlString: tab.urlString,
                                        fallbackSymbol: "globe",
                                        size: 30,
                                        tint: appState.settings.accent.color
                                    )
                                }
                                Text(tab.host.isEmpty ? t("start_page") : tab.host)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color(uiColor: .secondarySystemGroupedBackground))
                        }
                    }
                    .frame(height: 162)
                    .clipped()

                    Button {
                        HapticsManager.shared.tap()
                        onClose()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.primary)
                            .frame(width: 28, height: 28)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .buttonStyle(NVSpringButtonStyle())
                    .padding(8)
                }

                // Crisp Footer Title Row with Favicon
                HStack(spacing: 6) {
                    if tab.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(appState.settings.accent.color)
                    } else if !tab.isStartPage {
                        WebsiteFaviconView(
                            urlString: tab.urlString,
                            fallbackSymbol: "globe",
                            size: 14,
                            tint: .secondary
                        )
                    }
                    Text(tab.title)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(Color(uiColor: .secondarySystemGroupedBackground))
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(isActive ? appState.settings.accent.color : Color.primary.opacity(0.08), lineWidth: isActive ? 2.5 : 0.75)
            )
            .shadow(color: Color.black.opacity(0.08), radius: 10, y: 4)
            .offset(x: dragOffsetX)
            .opacity(max(0.25, 1.0 - Double(-dragOffsetX) / 220.0))
            .scaleEffect(max(0.92, 1.0 - CGFloat(-dragOffsetX) / 1400.0))
            .onTapGesture {
                onSelect()
            }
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
                            withAnimation(.easeOut(duration: 0.18)) {
                                dragOffsetX = -320
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                                onClose()
                            }
                        } else {
                            withAnimation(NVSpring.bouncy) {
                                dragOffsetX = 0
                            }
                        }
                    }
            )
            .contextMenu {
                Button(L10n.t("popout_bubble", lang: appState.settings.language), systemImage: "bubble.left.and.bubble.right") {
                    onDismissSheet()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        appState.popOutToFloatingBubble(tabID: tab.id)
                    }
                }
                if !tab.urlString.isEmpty {
                    Button(t("copy_url"), systemImage: "doc.on.doc") {
                        appState.copyToClipboard(tab.urlString, sourceHost: tab.host)
                        HapticsManager.shared.tap()
                        appState.showToast(t("copy_url"))
                    }
                }
                Button(tab.isPinned ? "Unpin Tab" : "Pin Tab", systemImage: tab.isPinned ? "pin.slash" : "pin") {
                    appState.togglePinTab(id: tab.id)
                }
                Button("Duplicate Tab", systemImage: "plus.square.on.square") {
                    appState.duplicateTab(id: tab.id)
                }
                Button(t("split_view"), systemImage: "rectangle.split.2x1") {
                    appState.secondaryTabID = tab.id
                    appState.isSplitViewEnabled = true
                    onDismissSheet()
                }
                if otherTabsCount > 0 {
                    Button("Close Other Tabs (\(otherTabsCount))", systemImage: "xmark.square", role: .destructive) {
                        onCloseOthers()
                    }
                }
                Button("Close Tab", systemImage: "xmark", role: .destructive) {
                    onClose()
                }
            }
        }
    }
}
