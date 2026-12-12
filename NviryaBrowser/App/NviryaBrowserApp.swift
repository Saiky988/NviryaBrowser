import SwiftUI
import UIKit

final class NviryaAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        OrientationManager.currentMask
    }
}

@main
struct NviryaBrowserApp: App {
    @UIApplicationDelegateAdaptor(NviryaAppDelegate.self) var appDelegate
    @StateObject private var appState: AppState
    @StateObject private var webManager: WebViewManager
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSplash: Bool = true

    init() {
        let safeMode = LaunchGuard.isSafeModeThisLaunch
        let state = AppState(safeMode: safeMode)
        let web = WebViewManager()
        // Link BEFORE the first render: a restored tab creates its WKWebView during the first
        // SwiftUI pass, i.e. before .onAppear, and needs appState for ad-block scripts/rules.
        web.appState = state
        _appState = StateObject(wrappedValue: state)
        _webManager = StateObject(wrappedValue: web)
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                MainBrowserView()
                    .environmentObject(appState)
                    .environmentObject(webManager)

                if showSplash {
                    NVSplashOverlayView()
                        .transition(.opacity.combined(with: .scale(scale: 1.05)))
                        .zIndex(999)
                }
            }
            .preferredColorScheme(appState.settings.theme.colorScheme)
            .tint(appState.settings.accent.color)
            .onAppear {
                webManager.appState = appState
                webManager.syncActiveState(for: appState.activeTabID)
                if appState.settings.isDesktopWindowMode {
                    OrientationManager.applyDesktopMode(true)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
                    withAnimation(.easeOut(duration: 0.30)) {
                        showSplash = false
                    }
                }
                if LaunchGuard.isSafeModeThisLaunch {
                    appState.showToast("Safe mode: tabs were reset after repeated crashes")
                }
                // Reached a stable UI: this launch did not crash.
                DispatchQueue.main.asyncAfter(deadline: .now() + 6.0) {
                    LaunchGuard.markStable()
                }
            }
            .onOpenURL { url in
                handleIncomingURL(url)
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .background {
                    LaunchGuard.markStable()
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
