import SwiftUI

/// Minimal, editorial Start Page — zero duplicate search bar, zero bloated header,
/// zero nested metric cards, and zero clipped quick-access pill strips.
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

    private var surfaceColor: Color {
        appState.homeBackgroundImage != nil
            ? Color(uiColor: .secondarySystemGroupedBackground).opacity(0.86)
            : Color(uiColor: .secondarySystemGroupedBackground)
    }

    var body: some View {
        GeometryReader { geo in
            let isNarrow = geo.size.width < 280
            let hPad: CGFloat = isNarrow ? 12 : 20
            let favColumns = isNarrow ? 2 : (isPC ? 6 : 4)
            let tileSize: CGFloat = isNarrow ? 44 : (isPC ? 48 : 54)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: isPC ? 20 : 24) {
                    // Quiet top row: wordmark + subtle monochrome actions
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tab.isPrivate ? tr("private") : "Nvirya")
                                .font(.system(size: isNarrow ? 20 : (isPC ? 22 : 26), weight: .semibold, design: .default))
                                .tracking(-0.3)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            if tab.isPrivate && !isNarrow {
                                Text(tr("private_session"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 8)

                        // Single inline Shield status chip (replaces the 3-box nested card)
                        if !isNarrow {
                            Button { appState.activeSheet = .adBlock } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: appState.settings.adBlockEnabled ? "shield.lefthalf.filled" : "shield.slash")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(appState.settings.adBlockEnabled ? appState.settings.accent.color : Color.secondary)
                                    Text("\(appState.adBlock.totalBlockedCount)")
                                        .font(.caption.weight(.medium).monospacedDigit())
                                        .foregroundStyle(.primary)
                                }
                                .padding(.horizontal, 10)
                                .frame(height: 32)
                                .background(surfaceColor, in: Capsule())
                            }
                            .buttonStyle(NVSpringButtonStyle())
                        }

                        Button { appState.activeSheet = .settings } label: {
                            Image(systemName: "gearshape")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(.primary)
                                .frame(width: 32, height: 32)
                                .background(surfaceColor, in: Circle())
                        }
                        .buttonStyle(NVSpringButtonStyle())
                    }
                    .padding(.horizontal, hPad)
                    .padding(.top, isPC ? 16 : 22)

                    // Favorites Grid
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(tr("favorites"))
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.secondary)
                                .textCase(.uppercase)
                            Spacer()
                            Button { showAddShortcutAlert = true } label: {
                                Image(systemName: "plus")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 24, height: 24)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, hPad)

                        LazyVGrid(
                            columns: Array(repeating: GridItem(.flexible(), spacing: isPC ? 12 : 14), count: favColumns),
                            spacing: isPC ? 14 : 16
                        ) {
                            ForEach(appState.shortcuts) { item in
                                Button {
                                    if let url = URL(string: item.urlString) {
                                        webManager.load(url: url, in: tab.id)
                                    }
                                } label: {
                                    VStack(spacing: 7) {
                                        WebsiteFaviconView(
                                            urlString: item.urlString,
                                            fallbackSymbol: item.systemImage,
                                            size: isPC ? 24 : 26,
                                            tint: .secondary
                                        )
                                        .frame(width: tileSize, height: tileSize)
                                        .background(surfaceColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                                        Text(item.title)
                                            .font(.caption2)
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                    }
                                }
                                .buttonStyle(NVSpringButtonStyle(scale: 0.93))
                                .contextMenu {
                                    Button {
                                        if let url = URL(string: item.urlString) {
                                            let nt = appState.createNewTab(urlString: url.absoluteString, inBackground: false, isPrivate: tab.isPrivate)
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
                        }
                        .padding(.horizontal, hPad)
                    }

                    // Recently Visited (Clean flat list, hidden in private tabs)
                    if !tab.isPrivate && !appState.history.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(tr("recently_visited"))
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .textCase(.uppercase)
                                Spacer()
                                Button { appState.activeSheet = .bookmarks } label: {
                                    Text(tr("bookmarks"))
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, hPad)

                            VStack(spacing: 0) {
                                ForEach(Array(appState.history.prefix(6).enumerated()), id: \.element.id) { idx, item in
                                    Button {
                                        if let url = URL(string: item.urlString) {
                                            webManager.load(url: url, in: tab.id)
                                        }
                                    } label: {
                                        HStack(spacing: 12) {
                                            WebsiteFaviconView(urlString: item.urlString, size: 18, tint: .secondary)
                                                .frame(width: 26, height: 26)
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
                                            Image(systemName: "chevron.right")
                                                .font(.caption2.weight(.medium))
                                                .foregroundStyle(.quaternary)
                                        }
                                        .padding(.horizontal, 14)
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

                                    if idx < min(5, appState.history.count - 1) {
                                        NVDivider().padding(.leading, 52)
                                    }
                                }
                            }
                            .background(surfaceColor, in: RoundedRectangle(cornerRadius: NVRadius.md, style: .continuous))
                            .padding(.horizontal, hPad)
                        }
                    }

                    // Quiet single-line footer with OTA AdGuard Lite version info
                    HStack(spacing: 6) {
                        Spacer()
                        Button { appState.activeSheet = .adBlock } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "checkmark.shield")
                                    .font(.caption2)
                                Text("AdGuard Lite v\(appState.adGuardUpdater.activeVersion)")
                                    .font(.caption2.monospacedDigit())
                            }
                            .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                    .padding(.top, 4)
                }
                .frame(maxWidth: isPC ? 680 : .infinity, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 28)
            }
            .background {
                if let bg = appState.homeBackgroundImage {
                    GeometryReader { bgGeo in
                        Image(uiImage: bg)
                            .resizable()
                            .scaledToFill()
                            .frame(width: bgGeo.size.width, height: bgGeo.size.height)
                            .clipped()
                            .overlay(Color(uiColor: .systemBackground).opacity(0.38))
                    }
                    .ignoresSafeArea()
                } else {
                    Color(uiColor: .systemGroupedBackground)
                        .ignoresSafeArea()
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
}
