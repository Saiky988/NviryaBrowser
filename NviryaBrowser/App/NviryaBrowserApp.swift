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
    @StateObject private var appState = AppState()
    @StateObject private var webManager = WebViewManager()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSplash: Bool = true
    @State private var showOnboarding: Bool = false

    var body: some Scene {
        WindowGroup {
            ZStack {
                MainBrowserView()
                    .id(appState.appRestartToken)
                    .environmentObject(appState)
                    .environmentObject(webManager)
                    .environment(\.dynamicTypeSize, appState.settings.isDesktopWindowMode ? .xSmall : .large)

                if showOnboarding {
                    OnboardingView(onComplete: {
                        withAnimation(.easeInOut(duration: 0.36)) {
                            showOnboarding = false
                        }
                    })
                    .environmentObject(appState)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(900)
                }

                if showSplash || appState.isRestartingInterface {
                    NVSplashOverlayView()
                        .transition(.opacity)
                        .zIndex(999)
                }
            }
            .preferredColorScheme(appState.settings.theme.colorScheme)
            .tint(appState.settings.accent.color)
            .onAppear {
                webManager.appState = appState
                webManager.syncActiveState(for: appState.activeTabID)
                webManager.configureAudioSessionForBackground(enabled: appState.settings.backgroundKeepAliveEnabled)
                appState.privacy.applyCacheLimits(limitMB: appState.settings.cacheLimitMB)
                if appState.settings.autoTrimCacheEnabled {
                    Task {
                        await appState.privacy.autoTrimCacheIfNeeded(limitMB: appState.settings.cacheLimitMB)
                    }
                }
                if appState.settings.isDesktopWindowMode {
                    OrientationManager.applyDesktopMode(true)
                }
                Task {
                    _ = await webManager.checkAndApplyAdGuardOTA(force: false)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                    withAnimation(.easeOut(duration: 0.22)) {
                        showSplash = false
                    }
                    if !appState.settings.hasAcceptedOnboarding {
                        withAnimation(NVSpring.smooth) {
                            showOnboarding = true
                        }
                    }
                }
            }
            .onChange(of: appState.settings.backgroundKeepAliveEnabled) { _, enabled in
                webManager.configureAudioSessionForBackground(enabled: enabled)
            }
            .onOpenURL { url in
                handleIncomingURL(url)
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .background {
                    appState.recordBackgroundTimestamp()
                    appState.saveState()
                    if appState.settings.backgroundKeepAliveEnabled {
                        webManager.handleAppDidEnterBackground()
                    }
                    if appState.settings.lockPrivateTabsWithFaceID {
                        appState.privacy.lockPrivateBrowsing()
                    }
                    if appState.settings.autoClearOnExit {
                        Task {
                            await appState.privacy.clearAllWebsiteData()
                            appState.history.removeAll()
                        }
                    }
                } else if newPhase == .active {
                    appState.spawnFreshStartPageIfIdleExceeded()
                    webManager.sleepIdleWebViewsIfNeeded()
                    Task {
                        _ = await webManager.checkAndApplyAdGuardOTA(force: false)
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
