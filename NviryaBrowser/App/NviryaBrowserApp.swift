import SwiftUI
import UIKit

final class NviryaAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        if OrientationManager.isDesktopLandscapeLocked {
            return .landscape
        }
        return .allButUpsideDown
    }
}

@main
struct NviryaBrowserApp: App {
    @UIApplicationDelegateAdaptor(NviryaAppDelegate.self) var appDelegate
    @StateObject private var appState = AppState()
    @StateObject private var webManager = WebViewManager()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            MainBrowserView()
                .environmentObject(appState)
                .environmentObject(webManager)
                .preferredColorScheme(appState.settings.theme.colorScheme)
                .tint(appState.settings.accent.color)
                .onAppear {
                    webManager.appState = appState
                    webManager.syncActiveState(for: appState.activeTabID)
                    if appState.settings.isDesktopWindowMode {
                        OrientationManager.applyDesktopMode(true)
                    }
                }
                .onOpenURL { url in
                    handleIncomingURL(url)
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .background {
                        appState.saveState()
                        if appState.settings.lockPrivateTabsWithFaceID {
                            appState.privacy.lockPrivateBrowsing()
                        }
                        if appState.settings.autoClearOnExit {
                            Task {
                                await appState.privacy.clearAllWebsiteData()
                                appState.history.removeAll()
                            }
                        }
                    }
                }
        }
        .commands {
            CommandGroup(after: .newItem) {
                Button("New Tab") {
                    _ = appState.createNewTab()
                }
                .keyboardShortcut("t", modifiers: .command)

                Button("Command Palette") {
                    appState.showCommandPalette = true
                }
                .keyboardShortcut("k", modifiers: .command)

                Button("Focus Address Bar") {
                    appState.showAddressOverlay = true
                }
                .keyboardShortcut("l", modifiers: .command)

                Button("Reopen Closed Tab") {
                    appState.reopenLastClosedTab()
                }
                .keyboardShortcut("t", modifiers: [.command, .shift])
            }
        }
    }

    private func handleIncomingURL(_ url: URL) {
        if url.scheme == "nvirya" || url.scheme == "nviryabrowser" {
            if let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let target = comps.queryItems?.first(where: { $0.name == "url" })?.value,
               let resolved = appState.resolveInputToURL(target) {
                let tab = appState.createNewTab(urlString: resolved.absoluteString)
                webManager.load(url: resolved, in: tab.id)
            }
        } else if url.scheme == "http" || url.scheme == "https" {
            let tab = appState.createNewTab(urlString: url.absoluteString)
            webManager.load(url: url, in: tab.id)
        }
    }
}
