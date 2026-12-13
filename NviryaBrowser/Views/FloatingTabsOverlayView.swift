import SwiftUI

/// Authentic Zalo / Messenger Chat Head Floating Tabs Overlay (up to 5 tabs).
/// - Collapsed: All floating tabs group into ONE draggable circular bubble with 1:1 global finger tracking
///   (zero teleport!) and a count badge when > 1 tab.
/// - Expanded: Tapping the bubble springs all floating tabs into a top horizontal avatar strip,
///   with a tall (~80% height) floating mini-browser popup directly underneath and zero overlap.
struct FloatingTabsOverlayView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    @State private var bubblePosition: CGPoint = CGPoint(x: 340, y: 260)
    @State private var dragStartPosition: CGPoint? = nil
    @State private var hasInitializedPosition: Bool = false

    private var floatingTabs: [BrowserTab] {
        appState.floatingTabIDs.compactMap { id in
            appState.tabs.first(where: { $0.id == id })
        }
    }

    private var isExpanded: Bool {
        appState.expandedFloatingTabID != nil
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if isExpanded,
                   let expID = appState.expandedFloatingTabID,
                   let activeFloating = floatingTabs.first(where: { $0.id == expID }) ?? floatingTabs.first {
                    // Dimmed Backdrop — tap outside to collapse back into 1 edge bubble
                    Color.black.opacity(0.32)
                        .ignoresSafeArea()
                        .onTapGesture {
                            withAnimation(NVSpring.bouncy) {
                                appState.expandedFloatingTabID = nil
                            }
                            HapticsManager.shared.tap()
                        }

                    // Expanded Zalo/Messenger Layout: Top Horizontal Bubble Strip + Tall Popup Window Below
                    VStack(spacing: 10) {
                        topBubbleStrip(selectedID: activeFloating.id)
                            .padding(.top, 8)
                            .transition(.move(edge: .top).combined(with: .opacity))

                        floatingPopupWindow(for: activeFloating, containerSize: geo.size)
                            .transition(.scale(scale: 0.90, anchor: .top).combined(with: .opacity))

                        Spacer(minLength: 6)
                    }
                    .padding(.horizontal, 10)
                    .zIndex(70)
                } else if let leadTab = floatingTabs.last {
                    // Collapsed State: ONE Unified Draggable Chat Head Bubble (1:1 Global Drag Tracking)
                    collapsedStackBubble(leadTab: leadTab, count: floatingTabs.count)
                        .position(
                            x: min(max(34, bubblePosition.x), max(36, geo.size.width - 34)),
                            y: min(max(86, bubblePosition.y), max(110, geo.size.height - 120))
                        )
                        .gesture(
                            DragGesture(minimumDistance: 2, coordinateSpace: .named("floatingCanvas"))
                                .onChanged { value in
                                    if dragStartPosition == nil {
                                        dragStartPosition = bubblePosition
                                    }
                                    let start = dragStartPosition ?? bubblePosition
                                    let nx = start.x + value.translation.width
                                    let ny = start.y + value.translation.height
                                    bubblePosition = CGPoint(
                                        x: min(max(30, nx), max(34, geo.size.width - 30)),
                                        y: min(max(82, ny), max(106, geo.size.height - 115))
                                    )
                                }
                                .onEnded { value in
                                    let start = dragStartPosition ?? bubblePosition
                                    dragStartPosition = nil
                                    let rawX = start.x + value.predictedEndTranslation.width
                                    let rawY = start.y + value.translation.height
                                    let snapX: CGFloat = rawX >= geo.size.width / 2 ? (geo.size.width - 34) : 34
                                    let snapY = min(max(86, rawY), max(110, geo.size.height - 120))
                                    withAnimation(NVSpring.bouncy) {
                                        bubblePosition = CGPoint(x: snapX, y: snapY)
                                    }
                                    HapticsManager.shared.tap()
                                }
                        )
                        .simultaneousGesture(
                            TapGesture().onEnded {
                                withAnimation(NVSpring.bouncy) {
                                    appState.expandedFloatingTabID = leadTab.id
                                }
                                HapticsManager.shared.pop()
                            }
                        )
                        .zIndex(70)
                }
            }
            .coordinateSpace(name: "floatingCanvas")
            .onAppear {
                if !hasInitializedPosition {
                    bubblePosition = CGPoint(x: max(36, geo.size.width - 34), y: min(260, geo.size.height * 0.36))
                    hasInitializedPosition = true
                }
            }
        }
    }

    // MARK: - Collapsed Single Stack Bubble

    private func collapsedStackBubble(leadTab: BrowserTab, count: Int) -> some View {
        ZStack(alignment: .topTrailing) {
            // Stacked backing ring when holding multiple tabs
            if count > 1 {
                Circle()
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
                    .frame(width: 52, height: 52)
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
                    .offset(x: -4, y: 4)
            }

            ZStack {
                Circle()
                    .fill(Color(uiColor: .systemBackground))
                    .frame(width: 54, height: 54)
                    .overlay(
                        Circle()
                            .strokeBorder(appState.settings.accent.color, lineWidth: 2.2)
                    )
                    .shadow(color: Color.black.opacity(0.24), radius: 10, y: 5)

                if leadTab.isStartPage {
                    Image("LaunchLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 30, height: 30)
                } else {
                    WebsiteFaviconView(
                        urlString: leadTab.urlString,
                        fallbackSymbol: "globe",
                        size: 30,
                        tint: appState.settings.accent.color
                    )
                }
            }

            if count > 1 {
                Text("\(count)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(appState.settings.accent.color, in: Circle())
                    .overlay(Circle().strokeBorder(Color(uiColor: .systemBackground), lineWidth: 1.5))
                    .offset(x: 4, y: -4)
            }
        }
        .contextMenu {
            Button {
                appState.expandFloatingBubbleToFullTab(leadTab.id)
            } label: {
                Label(L10n.t("expand_tab", lang: appState.settings.language), systemImage: "arrow.up.left.and.arrow.down.right")
            }
            Button(role: .destructive) {
                for id in appState.floatingTabIDs {
                    webManager.removeWebView(for: id)
                    appState.dismissFloatingBubble(id, closeUnderlyingTab: true)
                }
            } label: {
                Label("Close All Bubbles", systemImage: "xmark.circle")
            }
        }
    }

    // MARK: - Expanded Top Horizontal Zalo/Messenger Bubble Strip

    private func topBubbleStrip(selectedID: UUID) -> some View {
        HStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(floatingTabs) { tab in
                        let isSelected = tab.id == selectedID
                        ZStack(alignment: .topTrailing) {
                            Button {
                                withAnimation(NVSpring.snappy) {
                                    appState.expandedFloatingTabID = tab.id
                                }
                                HapticsManager.shared.select()
                            } label: {
                                ZStack {
                                    Circle()
                                        .fill(Color(uiColor: .systemBackground))
                                        .frame(width: 48, height: 48)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(
                                                    isSelected ? appState.settings.accent.color : Color.primary.opacity(0.16),
                                                    lineWidth: isSelected ? 2.6 : 1
                                                )
                                        )
                                        .scaleEffect(isSelected ? 1.04 : 0.94)

                                    if tab.isStartPage {
                                        Image("LaunchLogo")
                                            .resizable()
                                            .scaledToFit()
                                            .frame(width: 26, height: 26)
                                    } else {
                                        WebsiteFaviconView(
                                            urlString: tab.urlString,
                                            fallbackSymbol: "globe",
                                            size: 26,
                                            tint: appState.settings.accent.color
                                        )
                                    }
                                }
                            }
                            .buttonStyle(.plain)

                            // Quick close badge on the active bubble
                            if isSelected {
                                Button {
                                    closeFloatingTab(tab.id)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 18, height: 18)
                                        .background(Color.red, in: Circle())
                                        .overlay(Circle().strokeBorder(Color(uiColor: .systemBackground), lineWidth: 1.5))
                                }
                                .buttonStyle(.plain)
                                .offset(x: 4, y: -4)
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    // Add new floating tab directly (up to 5)
                    if floatingTabs.count < 5 {
                        Button {
                            let newTab = appState.createNewTab(urlString: "", inBackground: true, isPrivate: appState.isPrivateMode)
                            withAnimation(NVSpring.bouncy) {
                                appState.floatingTabIDs.append(newTab.id)
                                appState.expandedFloatingTabID = newTab.id
                            }
                            HapticsManager.shared.pop()
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.primary)
                                .frame(width: 44, height: 44)
                                .background(Color(uiColor: .secondarySystemGroupedBackground), in: Circle())
                                .overlay(Circle().strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
                        }
                        .buttonStyle(NVSpringButtonStyle())
                    }
                }
                .padding(.horizontal, 12)
            }

            // Collapse all back into 1 bubble
            Button {
                withAnimation(NVSpring.bouncy) {
                    appState.expandedFloatingTabID = nil
                }
                HapticsManager.shared.tap()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.primary)
                    .frame(width: 36, height: 36)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: Circle())
            }
            .buttonStyle(NVSpringButtonStyle())
            .padding(.trailing, 8)
        }
        .padding(.vertical, 6)
        .background(.ultraThinMaterial, in: Capsule())
        .shadow(color: Color.black.opacity(0.18), radius: 12, y: 4)
    }

    // MARK: - Tall Floating Mini-Browser Popup Window (~80% height)

    private func floatingPopupWindow(for tab: BrowserTab, containerSize: CGSize) -> some View {
        let popupWidth = min(containerSize.width - 16, 520)
        let popupHeight = max(360, containerSize.height * 0.80)

        return VStack(spacing: 0) {
            // Compact Header
            HStack(spacing: 8) {
                Button {
                    appState.addressBarTargetTabID = tab.id
                    appState.activeCover = .addressOverlay
                } label: {
                    HStack(spacing: 6) {
                        WebsiteFaviconView(
                            urlString: tab.urlString,
                            fallbackSymbol: "globe",
                            size: 18,
                            tint: appState.settings.accent.color
                        )
                        Text(tab.host.isEmpty ? (tab.title.isEmpty ? L10n.t("search_placeholder", lang: appState.settings.language) : tab.title) : tab.host)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Color.secondary.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 4)

                Button { webManager.goBack(tabID: tab.id) } label: {
                    Image(systemName: "chevron.backward")
                        .font(.caption.weight(.semibold))
                        .frame(width: 28, height: 28)
                }
                .disabled(!webManager.canGoBack(tabID: tab.id))

                Button { webManager.reload(tabID: tab.id) } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                        .frame(width: 28, height: 28)
                }

                Button {
                    appState.expandFloatingBubbleToFullTab(tab.id)
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.caption.weight(.semibold))
                        .frame(width: 28, height: 28)
                }

                Button {
                    withAnimation(NVSpring.bouncy) {
                        appState.expandedFloatingTabID = nil
                    }
                } label: {
                    Image(systemName: "minus")
                        .font(.caption.weight(.bold))
                        .frame(width: 28, height: 28)
                }

                Button {
                    closeFloatingTab(tab.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.red)
                        .frame(width: 28, height: 28)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial)

            NVDivider()

            // Live WebView or Quick Search
            if tab.isStartPage {
                VStack(spacing: 14) {
                    Image("LaunchLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 48, height: 48)
                    Button {
                        appState.addressBarTargetTabID = tab.id
                        appState.activeCover = .addressOverlay
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                            Text(L10n.t("search_placeholder", lang: appState.settings.language))
                        }
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 11)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
                    }
                    .buttonStyle(NVSpringButtonStyle())
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(uiColor: .systemGroupedBackground))
            } else {
                WebViewRepresentable(tab: tab, manager: webManager)
                    .id(tab.id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: popupWidth, height: popupHeight)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.8)
        )
        .shadow(color: Color.black.opacity(0.28), radius: 22, y: 10)
    }

    private func closeFloatingTab(_ id: UUID) {
        let remaining = floatingTabs.filter { $0.id != id }
        webManager.removeWebView(for: id)
        withAnimation(NVSpring.snappy) {
            appState.dismissFloatingBubble(id, closeUnderlyingTab: true)
            appState.expandedFloatingTabID = remaining.last?.id
        }
    }
}
