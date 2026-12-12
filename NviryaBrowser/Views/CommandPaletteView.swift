import SwiftUI

struct CommandPaletteView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    @State private var query: String = ""
    @FocusState private var focused: Bool

    struct BrowserCommand: Identifiable {
        let id = UUID()
        let title: String
        let subtitle: String
        let icon: String
        let action: () -> Void
    }

    private var commands: [BrowserCommand] {
        [
            BrowserCommand(title: "New Tab", subtitle: "Open a fresh Start Page", icon: "plus.square") {
                _ = appState.createNewTab()
            },
            BrowserCommand(title: "New Private Tab", subtitle: "Non-persistent browsing session", icon: "hand.raised.fill") {
                appState.isPrivateMode = true
                _ = appState.createNewTab(isPrivate: true)
            },
            BrowserCommand(title: "Reopen Closed Tab", subtitle: "Restore most recently closed tab", icon: "clock.arrow.circlepath") {
                appState.reopenLastClosedTab()
            },
            BrowserCommand(title: "Browser Desktop Mode (Landscape)", subtitle: "Force landscape window for wide Split View", icon: "ipad.landscape") {
                appState.toggleDesktopWindowMode()
            },
            BrowserCommand(title: "Toggle Split View", subtitle: "Side-by-side dual tabs", icon: "rectangle.split.2x1") {
                if appState.isSplitViewEnabled {
                    appState.isSplitViewEnabled = false
                } else {
                    appState.secondaryTabID = appState.visibleTabs.first(where: { $0.id != appState.activeTabID })?.id ?? appState.createNewTab(inBackground: true).id
                    appState.isSplitViewEnabled = true
                }
            },
            BrowserCommand(title: "Open Nvirya Shield", subtitle: "AdBlock stats, rules & filtering log", icon: "shield.lefthalf.filled") {
                appState.showAdBlockSheet = true
            },
            BrowserCommand(title: "Element Picker", subtitle: "Tap any element on page to hide", icon: "eyedropper") {
                webManager.startElementPicker()
            },
            BrowserCommand(title: "Developer Tools", subtitle: "Console, Network, Storage, Performance", icon: "hammer") {
                appState.showDevToolsSheet = true
            },
            BrowserCommand(title: "Toggle Eruda Console", subtitle: "In-page JS developer overlay", icon: "terminal") {
                webManager.toggleEruda()
            },
            BrowserCommand(title: "Reader Mode", subtitle: "Clean typography & Text-to-Speech", icon: "doc.plaintext") {
                Task {
                    _ = await webManager.extractReaderArticle()
                    appState.showReaderSheet = true
                }
            },
            BrowserCommand(title: "Toggle Dark Mode Injection", subtitle: "Smart dark CSS on current page", icon: "moon.stars") {
                if let id = appState.activeTabID { webManager.toggleDarkModeInjection(for: id) }
            },
            BrowserCommand(title: "Website Inspector", subtitle: "Domain, DoH IP, TLS & cookies", icon: "magnifyingglass.circle") {
                appState.showWebsiteInspector = true
            },
            BrowserCommand(title: "Copy Clean URL", subtitle: "Strip tracking query parameters", icon: "link") {
                if let url = appState.activeTab?.url {
                    let clean = appState.adBlock.cleanURL(url).url.absoluteString
                    appState.copyToClipboard(clean, sourceHost: url.host ?? "")
                    appState.showToast("Clean URL copied")
                }
            },
            BrowserCommand(title: "Generate QR Code", subtitle: "QR code for current URL", icon: "qrcode") {
                if let u = appState.activeTab?.urlString, !u.isEmpty { appState.showQRGeneratorURL = u }
            },
            BrowserCommand(title: "Media & Images", subtitle: "Playback control, PiP & reverse search", icon: "play.square.stack") {
                Task { await webManager.refreshDevToolsSnapshot() }
                appState.showMediaPanelSheet = true
            },
            BrowserCommand(title: "Site Notes", subtitle: "Persistent notes for this domain", icon: "note.text") {
                appState.showSiteNotesSheet = true
            },
            BrowserCommand(title: "Site Profiles", subtitle: "Per-site permissions, UA & scripts", icon: "slider.horizontal.3") {
                appState.showSiteProfilesSheet = true
            },
            BrowserCommand(title: "Userscript Manager", subtitle: "Manage auto-injected userscripts", icon: "scroll") {
                appState.showUserscriptsSheet = true
            },
            BrowserCommand(title: "Clipboard Helper", subtitle: "In-app copied links & snippets", icon: "doc.on.clipboard") {
                appState.showClipboardHelper = true
            },
            BrowserCommand(title: "Downloads", subtitle: "Manage downloaded files & exports", icon: "arrow.down.circle") {
                appState.showDownloadsSheet = true
            },
            BrowserCommand(title: "Bookmarks & History", subtitle: "Browse, import & export", icon: "book") {
                appState.showBookmarksSheet = true
            },
            BrowserCommand(title: "Settings", subtitle: "Appearance, privacy & backup", icon: "gearshape") {
                appState.showSettingsSheet = true
            }
        ]
    }

    private var filteredCommands: [BrowserCommand] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return commands }
        return commands.filter {
            $0.title.lowercased().contains(q) || $0.subtitle.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "command")
                        .foregroundStyle(appState.settings.accent.color)
                    TextField("Type a command...", text: $query)
                        .focused($focused)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .nvGlassCapsule(interactive: false)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                List(filteredCommands) { cmd in
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                            cmd.action()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: cmd.icon)
                                .font(.body)
                                .foregroundStyle(appState.settings.accent.color)
                                .frame(width: 26)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(cmd.title).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                                Text(cmd.subtitle).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
                .listStyle(.plain)
            }
            .navigationTitle("Command Palette")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium, .large])
    }
}
