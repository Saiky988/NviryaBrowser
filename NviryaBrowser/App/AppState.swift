import SwiftUI
import Foundation
import UIKit

@MainActor
final class AppState: ObservableObject {
    // Core Browser State
    @Published var tabs: [BrowserTab] = []
    @Published var activeTabID: UUID?
    @Published var secondaryTabID: UUID? // Split View (#124)
    @Published var isSplitViewEnabled: Bool = false
    @Published var tabGroups: [TabGroup] = TabGroup.defaults
    @Published var selectedGroupID: UUID?
    @Published var isPrivateMode: Bool = false
    @Published var recentlyClosedTabs: [BrowserTab] = []

    // Collections
    @Published var bookmarks: [BookmarkItem] = []
    @Published var history: [HistoryItem] = []
    @Published var readingList: [ReadingListItem] = []
    @Published var shortcuts: [QuickShortcut] = QuickShortcut.defaults
    @Published var userscripts: [UserscriptItem] = []
    @Published var snippets: [JSSnippet] = JSSnippet.defaults
    @Published var siteProfiles: [SiteProfile] = []
    @Published var siteNotes: [SiteNote] = []
    @Published var clipboardHistory: [ClipboardEntry] = []

    // Settings & Custom Background
    @Published var settings: BrowserSettings = BrowserSettings()
    @Published var homeBackgroundImage: UIImage?

    // UI Presentation State
    @Published var showTabSwitcher: Bool = false
    @Published var showAddressOverlay: Bool = false
    @Published var addressBarTargetTabID: UUID? = nil
    @Published var showAdBlockSheet: Bool = false
    @Published var showDevToolsSheet: Bool = false
    @Published var showReaderSheet: Bool = false
    @Published var showDownloadsSheet: Bool = false
    @Published var showBookmarksSheet: Bool = false
    @Published var showSettingsSheet: Bool = false
    @Published var showCommandPalette: Bool = false
    @Published var showWebsiteInspector: Bool = false
    @Published var showClipboardHelper: Bool = false
    @Published var showSiteNotesSheet: Bool = false
    @Published var showSiteProfilesSheet: Bool = false
    @Published var showUserscriptsSheet: Bool = false
    @Published var showMediaPanelSheet: Bool = false
    @Published var showImageViewerURL: URL?
    @Published var showQRGeneratorURL: String?
    @Published var showTranslateText: String?
    @Published var toastMessage: String?

    // Subsystems
    let adBlock = AdBlockEngine()
    let downloads = DownloadManager()
    let privacy = PrivacyManager()

    private let storageKey = "com.nvirya.browser.state.v1"

    /// - Parameter safeMode: true after repeated launches that never reached a stable UI.
    ///   Tabs are NOT restored (a restored page is the usual trigger of a crash loop),
    ///   but bookmarks, history, settings and downloads are kept.
    init(safeMode: Bool = false) {
        loadState(restoreTabs: !safeMode)
        if tabs.isEmpty {
            let initial = BrowserTab(groupID: tabGroups.first?.id)
            tabs = [initial]
            activeTabID = initial.id
        } else if activeTabID == nil || !tabs.contains(where: { $0.id == activeTabID }) {
            activeTabID = tabs.first?.id
        }
        selectedGroupID = tabGroups.first?.id
        if safeMode { saveState() }   // overwrite the persisted tabs that were skipped
        HapticsManager.shared.isEnabled = settings.hapticsEnabled
        loadHomeBackground()
        Task {
            await adBlock.compileRules(
                disabledDomains: disabledAdBlockDomains,
                blockThirdPartyCookies: settings.blockThirdPartyCookies
            )
        }
    }

    // MARK: - Computed Helpers

    func toggleDesktopWindowMode() {
        settings.isDesktopWindowMode.toggle()
        OrientationManager.applyDesktopMode(settings.isDesktopWindowMode)
        HapticsManager.shared.select()
        saveState()
    }

    var activeTab: BrowserTab? {
        tabs.first(where: { $0.id == activeTabID })
    }

    var activeTabIndex: Int? {
        tabs.firstIndex(where: { $0.id == activeTabID })
    }

    var visibleTabs: [BrowserTab] {
        tabs.filter { tab in
            if isPrivateMode { return tab.isPrivate }
            guard !tab.isPrivate else { return false }
            if let gid = selectedGroupID { return tab.groupID == gid || tab.groupID == nil }
            return true
        }
        .sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
            return lhs.lastAccessed > rhs.lastAccessed
        }
    }

    var disabledAdBlockDomains: [String] {
        siteProfiles.filter { !$0.adBlockEnabled }.map { $0.domain }
    }

    // MARK: - Tab Management (#1–#10)

    @discardableResult
    func createNewTab(urlString: String = "", inBackground: Bool = false, isPrivate: Bool? = nil) -> BrowserTab {
        let priv = isPrivate ?? isPrivateMode
        let tab = BrowserTab(
            title: urlString.isEmpty ? "Start Page" : (URL(string: urlString)?.host ?? "New Tab"),
            urlString: urlString,
            groupID: priv ? nil : (selectedGroupID ?? tabGroups.first?.id),
            isPrivate: priv
        )
        withAnimation(NVSpring.bouncy) {
            tabs.append(tab)
            if !inBackground {
                activeTabID = tab.id
            }
        }
        HapticsManager.shared.pop()
        saveState()
        return tab
    }

    func closeTab(id: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        let removed = tabs[idx]
        if !removed.isPrivate && !removed.urlString.isEmpty {
            recentlyClosedTabs.insert(removed, at: 0)
            if recentlyClosedTabs.count > 30 { recentlyClosedTabs.removeLast() }
        }
        withAnimation(NVSpring.snappy) {
            tabs.remove(at: idx)
            if activeTabID == id {
                activeTabID = visibleTabs.first?.id ?? tabs.first?.id
            }
            if secondaryTabID == id {
                secondaryTabID = nil
                isSplitViewEnabled = false
            }
            if tabs.isEmpty {
                let fresh = BrowserTab(groupID: tabGroups.first?.id, isPrivate: isPrivateMode)
                tabs.append(fresh)
                activeTabID = fresh.id
            }
        }
        HapticsManager.shared.tap()
        saveState()
    }

    func reopenLastClosedTab() {
        guard let restored = recentlyClosedTabs.first else { return }
        recentlyClosedTabs.removeFirst()
        var copy = restored
        copy.id = UUID()
        copy.lastAccessed = Date()
        withAnimation(NVSpring.bouncy) {
            tabs.append(copy)
            activeTabID = copy.id
        }
        showToast("Restored \(copy.title)")
        saveState()
    }

    func duplicateTab(id: UUID) {
        guard let source = tabs.first(where: { $0.id == id }) else { return }
        var dup = source
        dup.id = UUID()
        dup.isPinned = false
        dup.lastAccessed = Date()
        withAnimation(NVSpring.bouncy) {
            tabs.append(dup)
            activeTabID = dup.id
        }
        saveState()
    }

    func togglePinTab(id: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(NVSpring.snappy) {
            tabs[idx].isPinned.toggle()
        }
        HapticsManager.shared.select()
        saveState()
    }

    func updateTab(id: UUID, title: String? = nil, urlString: String? = nil) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        if let title, !title.isEmpty { tabs[idx].title = title }
        if let urlString { tabs[idx].urlString = urlString }
        tabs[idx].lastAccessed = Date()
        saveState()
    }

    // MARK: - Smart URL Resolution (#11, #12)

    func resolveInputToURL(_ rawInput: String) -> URL? {
        let input = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return nil }

        if let explicit = URL(string: input), let scheme = explicit.scheme?.lowercased(),
           ["http", "https", "about", "file"].contains(scheme) {
            return applyTrackingCleanupIfNeeded(explicit)
        }
        // Heuristic: domain-like without spaces
        if !input.contains(" ") && input.contains(".") {
            if let httpsURL = URL(string: "https://\(input)") {
                return applyTrackingCleanupIfNeeded(httpsURL)
            }
        }
        return settings.searchEngine.searchURL(for: input, customTemplate: settings.customSearchTemplate)
    }

    func applyTrackingCleanupIfNeeded(_ url: URL) -> URL {
        guard settings.trackingParamRemovalEnabled else { return url }
        return adBlock.cleanURL(url).url
    }

    // MARK: - History, Bookmarks, Reading List, Notes, Clipboard

    func recordHistory(title: String, urlString: String, isPrivate: Bool) {
        guard !isPrivate, !urlString.isEmpty, urlString.hasPrefix("http") else { return }
        history.removeAll { $0.urlString == urlString }
        history.insert(HistoryItem(title: title.isEmpty ? urlString : title, urlString: urlString), at: 0)
        if history.count > 500 { history.removeLast(history.count - 500) }
        saveState()
    }

    func toggleBookmarkForActiveTab() {
        guard let tab = activeTab, !tab.urlString.isEmpty else { return }
        if let idx = bookmarks.firstIndex(where: { $0.urlString == tab.urlString }) {
            bookmarks.remove(at: idx)
            showToast("Removed Bookmark")
        } else {
            bookmarks.insert(BookmarkItem(title: tab.title, urlString: tab.urlString), at: 0)
            showToast("Bookmarked")
        }
        HapticsManager.shared.success()
        saveState()
    }

    func isBookmarked(_ urlString: String) -> Bool {
        bookmarks.contains { $0.urlString == urlString }
    }

    func addToReadingList(title: String, urlString: String, offlineText: String? = nil) {
        guard !urlString.isEmpty else { return }
        readingList.removeAll { $0.urlString == urlString }
        let excerpt = String((offlineText ?? "").prefix(160))
        readingList.insert(ReadingListItem(title: title, urlString: urlString, excerpt: excerpt, offlineText: offlineText), at: 0)
        showToast("Saved to Reading List")
        HapticsManager.shared.success()
        saveState()
    }

    func copyToClipboard(_ text: String, sourceHost: String = "") {
        UIPasteboard.general.string = text
        clipboardHistory.removeAll { $0.text == text }
        clipboardHistory.insert(ClipboardEntry(text: text, sourceHost: sourceHost), at: 0)
        if clipboardHistory.count > 50 { clipboardHistory.removeLast() }
        HapticsManager.shared.tap()
        saveState()
    }

    // MARK: - Site Profiles (#25, #60, #131)

    func profile(forDomain domain: String) -> SiteProfile {
        let lower = domain.lowercased()
        return siteProfiles.first(where: { $0.domain.lowercased() == lower }) ?? SiteProfile(domain: lower)
    }

    func upsertProfile(_ profile: SiteProfile) {
        let lower = profile.domain.lowercased()
        if let idx = siteProfiles.firstIndex(where: { $0.domain.lowercased() == lower }) {
            siteProfiles[idx] = profile
        } else {
            siteProfiles.append(profile)
        }
        saveState()
        Task {
            await adBlock.compileRules(
                disabledDomains: disabledAdBlockDomains,
                blockThirdPartyCookies: settings.blockThirdPartyCookies
            )
        }
    }

    func addElementHidingSelector(_ selector: String, forDomain domain: String) {
        guard !domain.isEmpty, !selector.isEmpty else { return }
        var prof = profile(forDomain: domain)
        if !prof.elementHidingSelectors.contains(selector) {
            prof.elementHidingSelectors.append(selector)
            upsertProfile(prof)
            showToast("Hidden: \(selector)")
        }
    }

    // MARK: - Bookmark Import / Export (#118) & Portable Config (#119, #132)

    func exportBookmarksHTML() -> String {
        var lines = [
            "<!DOCTYPE NETSCAPE-Bookmark-file-1>",
            "<META HTTP-EQUIV=\"Content-Type\" CONTENT=\"text/html; charset=UTF-8\">",
            "<TITLE>Nvirya Browser Bookmarks</TITLE>",
            "<H1>Bookmarks</H1>",
            "<DL><p>"
        ]
        for bm in bookmarks {
            let safeTitle = bm.title.replacingOccurrences(of: "<", with: "&lt;")
            lines.append("    <DT><A HREF=\"\(bm.urlString)\">\(safeTitle)</A>")
        }
        lines.append("</DL><p>")
        return lines.joined(separator: "\n")
    }

    func importBookmarksHTML(_ html: String) -> Int {
        let pattern = #"<A[^>]+HREF="([^"]+)"[^>]*>([^<]*)</A>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return 0 }
        let ns = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: ns.length))
        var added = 0
        for m in matches where m.numberOfRanges >= 3 {
            let url = ns.substring(with: m.range(at: 1))
            let title = ns.substring(with: m.range(at: 2))
            if !bookmarks.contains(where: { $0.urlString == url }) {
                bookmarks.append(BookmarkItem(title: title.isEmpty ? url : title, urlString: url))
                added += 1
            }
        }
        saveState()
        return added
    }

    func exportPortableConfigJSON() -> String? {
        let cfg = PortableConfig(
            settings: settings,
            bookmarks: bookmarks,
            shortcuts: shortcuts,
            siteProfiles: siteProfiles,
            userscripts: userscripts,
            snippets: snippets,
            notes: siteNotes,
            customRules: adBlock.customRules
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(cfg) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func importPortableConfigJSON(_ json: String) -> Bool {
        guard let data = json.data(using: .utf8),
              let cfg = try? JSONDecoder().decode(PortableConfig.self, from: data) else {
            return false
        }
        settings = cfg.settings
        bookmarks = cfg.bookmarks
        shortcuts = cfg.shortcuts
        siteProfiles = cfg.siteProfiles
        userscripts = cfg.userscripts
        snippets = cfg.snippets
        siteNotes = cfg.notes
        adBlock.customRules = cfg.customRules
        HapticsManager.shared.isEnabled = settings.hapticsEnabled
        saveState()
        return true
    }

    // MARK: - Custom Home Background (#112)

    func saveHomeBackground(_ image: UIImage?) {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let url = docs.appendingPathComponent("home_bg.jpg")
        if let image, let data = image.jpegData(compressionQuality: 0.85) {
            try? data.write(to: url)
            settings.customHomeBackgroundFilename = "home_bg.jpg"
            homeBackgroundImage = image
        } else {
            try? FileManager.default.removeItem(at: url)
            settings.customHomeBackgroundFilename = nil
            homeBackgroundImage = nil
        }
        saveState()
    }

    private func loadHomeBackground() {
        guard let name = settings.customHomeBackgroundFilename else { return }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let url = docs.appendingPathComponent(name)
        if let data = try? Data(contentsOf: url) {
            homeBackgroundImage = UIImage(data: data)
        }
    }

    // MARK: - Toast Notification

    func showToast(_ message: String) {
        withAnimation(NVSpring.bouncy) {
            toastMessage = message
        }
        Task {
            try? await Task.sleep(nanoseconds: 2_100_000_000)
            if toastMessage == message {
                withAnimation(NVSpring.smooth) {
                    toastMessage = nil
                }
            }
        }
    }

    // MARK: - Session Persistence (#6)

    private struct PersistedSnapshot: Codable {
        var tabs: [BrowserTab]
        var activeTabID: UUID?
        var tabGroups: [TabGroup]
        var bookmarks: [BookmarkItem]
        var history: [HistoryItem]
        var readingList: [ReadingListItem]
        var shortcuts: [QuickShortcut]
        var userscripts: [UserscriptItem]
        var snippets: [JSSnippet]
        var siteProfiles: [SiteProfile]
        var siteNotes: [SiteNote]
        var clipboardHistory: [ClipboardEntry]
        var settings: BrowserSettings
        var customRules: [String]
    }

    func saveState() {
        let nonPrivateTabs = tabs.filter { !$0.isPrivate }
        let snapshot = PersistedSnapshot(
            tabs: nonPrivateTabs,
            activeTabID: nonPrivateTabs.contains(where: { $0.id == activeTabID }) ? activeTabID : nonPrivateTabs.first?.id,
            tabGroups: tabGroups,
            bookmarks: bookmarks,
            history: history,
            readingList: readingList,
            shortcuts: shortcuts,
            userscripts: userscripts,
            snippets: snippets,
            siteProfiles: siteProfiles,
            siteNotes: siteNotes,
            clipboardHistory: clipboardHistory,
            settings: settings,
            customRules: adBlock.customRules
        )
        if let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    private func loadState(restoreTabs: Bool = true) {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let snap = try? JSONDecoder().decode(PersistedSnapshot.self, from: data) else {
            return
        }
        if restoreTabs {
            tabs = snap.tabs
            activeTabID = snap.activeTabID
        }
        tabGroups = snap.tabGroups.isEmpty ? TabGroup.defaults : snap.tabGroups
        bookmarks = snap.bookmarks
        history = snap.history
        readingList = snap.readingList
        shortcuts = snap.shortcuts.isEmpty ? QuickShortcut.defaults : snap.shortcuts
        userscripts = snap.userscripts
        snippets = snap.snippets.isEmpty ? JSSnippet.defaults : snap.snippets
        siteProfiles = snap.siteProfiles
        siteNotes = snap.siteNotes
        clipboardHistory = snap.clipboardHistory
        settings = snap.settings
        adBlock.customRules = snap.customRules
    }
}


// MARK: - Launch Crash-Loop Guard

/// Counts launches that never reached a stable UI. After two in a row the next launch runs
/// in "safe mode" (tabs are not restored) so a bad persisted page/profile can never lock
/// the user out of the app again.
enum LaunchGuard {
    private static let attemptsKey = "com.nvirya.browser.unstableLaunches.v1"

    /// Evaluated exactly once per process.
    static let isSafeModeThisLaunch: Bool = {
        let defaults = UserDefaults.standard
        let previousUnstable = defaults.integer(forKey: attemptsKey)
        if previousUnstable >= 2 {
            defaults.set(1, forKey: attemptsKey)   // this safe-mode launch is unstable until proven otherwise
            defaults.synchronize()
            return true
        }
        defaults.set(previousUnstable + 1, forKey: attemptsKey)
        defaults.synchronize()
        return false
    }()

    /// Call once the UI has been up long enough (or the app went to background normally).
    static func markStable() {
        let defaults = UserDefaults.standard
        defaults.set(0, forKey: attemptsKey)
        defaults.synchronize()
    }
}
