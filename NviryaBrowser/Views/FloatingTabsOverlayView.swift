import SwiftUI

/// Zalo-style Floating / Pop-up Tabs Overlay (supports up to 5 concurrent floating tabs).
/// Each tab docks as a draggable circular favicon bubble on the screen edge and expands
/// into an interactive floating mini-browser popup window over the active tab.
struct FloatingTabsOverlayView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    @State private var dockOnRight: Bool = true
    @State private var verticalOffset: CGFloat = 130
    @State private var dragTranslation: CGSize = .zero

    private var floatingTabs: [BrowserTab] {
        appState.floatingTabIDs.compactMap { id in
            appState.tabs.first(where: { $0.id == id })
        }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Expanded Floating Mini-Browser Popup Window
                if let expID = appState.expandedFloatingTabID,
                   let tab = floatingTabs.first(where: { $0.id == expID }) {
                    Color.black.opacity(0.28)
                        .ignoresSafeArea()
                        .onTapGesture {
                            withAnimation(NVSpring.snappy) {
                                appState.expandedFloatingTabID = nil
                            }
                        }

                    floatingPopupWindow(for: tab, containerSize: geo.size)
                        .transition(.scale(scale: 0.88).combined(with: .opacity))
                        .zIndex(65)
                }

                // Draggable Zalo-Style Edge Bubbles Stack (up to 5)
                if !floatingTabs.isEmpty {
                    let baseX: CGFloat = dockOnRight ? (geo.size.width - 36) : 36
                    let clampedY = min(max(95, verticalOffset + dragTranslation.height), max(110, geo.size.height - 150))
                    let liveX = min(max(34, baseX + dragTranslation.width), max(36, geo.size.width - 34))

                    VStack(spacing: 10) {
                        ForEach(floatingTabs) { tab in
                            bubbleButton(for: tab)
                        }
                    }
                    .position(x: liveX, y: clampedY)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                dragTranslation = value.translation
                            }
                            .onEnded { value in
                                let finalX = baseX + value.translation.width
                                let finalY = verticalOffset + value.translation.height
                                withAnimation(NVSpring.bouncy) {
                                    dockOnRight = finalX >= geo.size.width / 2
                                    verticalOffset = min(max(95, finalY), max(110, geo.size.height - 150))
                                    dragTranslation = .zero
                                }
                                HapticsManager.shared.tap()
                            }
                    )
                    .zIndex(70)
                }
            }
        }
    }

    private func bubbleButton(for tab: BrowserTab) -> some View {
        let isExpanded = appState.expandedFloatingTabID == tab.id
        return Button {
            withAnimation(NVSpring.bouncy) {
                if isExpanded {
                    appState.expandedFloatingTabID = nil
                } else {
                    appState.expandedFloatingTabID = tab.id
                }
            }
            HapticsManager.shared.pop()
        } label: {
            ZStack(alignment: .topTrailing) {
                ZStack {
                    Circle()
                        .fill(.regularMaterial)
                        .frame(width: 50, height: 50)
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    isExpanded ? appState.settings.accent.color : Color.white.opacity(0.45),
                                    lineWidth: isExpanded ? 2.5 : 1
                                )
                        )
                        .shadow(color: Color.black.opacity(0.22), radius: 8, y: 4)

                    if tab.isStartPage {
                        Image("LaunchLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 28, height: 28)
                    } else {
                        WebsiteFaviconView(
                            urlString: tab.urlString,
                            fallbackSymbol: "globe",
                            size: 28,
                            tint: appState.settings.accent.color
                        )
                    }
                }
            }
        }
        .buttonStyle(NVSpringButtonStyle(scale: 0.90))
        .contextMenu {
            Button {
                appState.expandFloatingBubbleToFullTab(tab.id)
            } label: {
                Label(L10n.t("expand_tab", lang: appState.settings.language), systemImage: "arrow.up.left.and.arrow.down.right")
            }
            Button(role: .destructive) {
                webManager.removeWebView(for: tab.id)
                appState.dismissFloatingBubble(tab.id, closeUnderlyingTab: true)
            } label: {
                Label(L10n.t("cancel", lang: appState.settings.language), systemImage: "xmark.circle")
            }
        }
    }

    private func floatingPopupWindow(for tab: BrowserTab, containerSize: CGSize) -> some View {
        let popupWidth = min(containerSize.width - 28, 460)
        let popupHeight = min(containerSize.height * 0.72, 620)

        return VStack(spacing: 0) {
            // Compact Floating Window Header
            HStack(spacing: 8) {
                WebsiteFaviconView(
                    urlString: tab.urlString,
                    fallbackSymbol: "globe",
                    size: 18,
                    tint: appState.settings.accent.color
                )
                Text(tab.host.isEmpty ? tab.title : tab.host)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)

                Spacer()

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
                    withAnimation(NVSpring.snappy) {
                        appState.expandedFloatingTabID = nil
                    }
                } label: {
                    Image(systemName: "minus")
                        .font(.caption.weight(.bold))
                        .frame(width: 28, height: 28)
                }

                Button {
                    webManager.removeWebView(for: tab.id)
                    appState.dismissFloatingBubble(tab.id, closeUnderlyingTab: true)
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.red)
                        .frame(width: 28, height: 28)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial)

            NVDivider()

            // Live WebView Content
            if tab.isStartPage {
                VStack(spacing: 12) {
                    Image("LaunchLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 44, height: 44)
                    Button {
                        appState.addressBarTargetTabID = tab.id
                        appState.showAddressOverlay = true
                    } label: {
                        Text(L10n.t("search_placeholder", lang: appState.settings.language))
                            .font(.subheadline)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .nvGlassCapsule()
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
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.8)
        )
        .shadow(color: Color.black.opacity(0.28), radius: 22, y: 10)
    }
}
