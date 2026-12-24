import SwiftUI
import Foundation
import Combine
import UIKit

@MainActor
final class AppState: ObservableObject {
    // Core Browser State
    @Published var tabs: [BrowserTab] = []
    @Published var activeTabID: UUID?
    @Published var secondaryTabID: UUID? // Split View (#124)
    @Published var isSplitViewEnabled: Bool = false
    @Published var floatingTabIDs: [UUID] = [] // Zalo-style Floating Bubbles (max 5)
    @Published var expandedFloatingTabID: UUID? = nil
    @Published var activeRedirectPrompt: RedirectPromptRequest? = nil
    var tempAllowedRedirectHosts: Set<String> = []
    private var cancellables = Set<AnyCancellable>()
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

    // Unified Modal Routing (prevents SwiftUI deep generic nesting stack overflow on iOS 18)
    enum ActiveCover: String, Identifiable {
        case tabSwitcher
        case addressOverlay
        var id: String { rawValue }
    }

    enum ActiveSheet: Identifiable, Equatable {
        case adBlock
        case devTools
        case reader
        case downloads
        case bookmarks
        case settings
        case commandPalette
        case websiteInspector
        case clipboardHelper
        case siteNotes
        case siteProfiles
        case userscripts
        case mediaPanel
        case qrGenerator(String)
        case imageViewer(URL)
        case quickTranslate(String)
        case pageMenu
        case account
        case privacyNotice
        case termsOfUse

        var id: String {
            switch self {
            case .adBlock: return "adBlock"
            case .devTools: return "devTools"
            case .reader: return "reader"
            case .downloads: return "downloads"
            case .bookmarks: return "bookmarks"
            case .settings: return "settings"
            case .commandPalette: return "commandPalette"
            case .websiteInspector: return "websiteInspector"
            case .clipboardHelper: return "clipboardHelper"
            case .siteNotes: return "siteNotes"
            case .siteProfiles: return "siteProfiles"
            case .userscripts: return "userscripts"
            case .mediaPanel: return "mediaPanel"
            case .qrGenerator(let s): return "qr:\(s)"
            case .imageViewer(let u): return "img:\(u.absoluteString)"
            case .quickTranslate(let t): return "tr:\(t)"
            case .pageMenu: return "pageMenu"
            case .account: return "account"
            case .privacyNotice: return "privacyNotice"
            case .termsOfUse: return "termsOfUse"
            }
        }
    }

    @Published var activeCover: ActiveCover? = nil
    @Published var activeSheet: ActiveSheet? = nil
    @Published var addressBarTargetTabID: UUID? = nil
    @Published var preferredLibrarySection: Int = 0
    @Published var toastMessage: String?
    @Published var appRestartToken: UUID = UUID()
    @Published var isRestartingInterface: Bool = false
    private let lastActiveKey = "com.nvirya.browser.lastBackgroundDate"

    // Convenience accessors mapped to unified activeCover / activeSheet
    var showTabSwitcher: Bool {
        get { activeCover == .tabSwitcher }
        set { activeCover = newValue ? .tabSwitcher : (activeCover == .tabSwitcher ? nil : activeCover) }
    }
    var showAddressOverlay: Bool {
        get { activeCover == .addressOverlay }
        set { activeCover = newValue ? .addressOverlay : (activeCover == .addressOverlay ? nil : activeCover) }
    }
    var showAdBlockSheet: Bool {
        get { activeSheet == .adBlock }
        set { if newValue { activeSheet = .adBlock } else if activeSheet == .adBlock { activeSheet = nil } }
    }
    var showDevToolsSheet: Bool {
        get { activeSheet == .devTools }
        set { if newValue { activeSheet = .devTools } else if activeSheet == .devTools { activeSheet = nil } }
    }
    var showReaderSheet: Bool {
        get { activeSheet == .reader }
        set { if newValue { activeSheet = .reader } else if activeSheet == .reader { activeSheet = nil } }
    }
    var showDownloadsSheet: Bool {
        get { activeSheet == .downloads }
        set { if newValue { activeSheet = .downloads } else if activeSheet == .downloads { activeSheet = nil } }
    }
    var showBookmarksSheet: Bool {
        get { activeSheet == .bookmarks }
        set { if newValue { activeSheet = .bookmarks } else if activeSheet == .bookmarks { activeSheet = nil } }
    }
    var showSettingsSheet: Bool {
        get { activeSheet == .settings }
        set { if newValue { activeSheet = .settings } else if activeSheet == .settings { activeSheet = nil } }
    }
    var showCommandPalette: Bool {
        get { activeSheet == .commandPalette }
        set { if newValue { activeSheet = .commandPalette } else if activeSheet == .commandPalette { activeSheet = nil } }
    }
    var showWebsiteInspector: Bool {
        get { activeSheet == .websiteInspector }
        set { if newValue { activeSheet = .websiteInspector } else if activeSheet == .websiteInspector { activeSheet = nil } }
    }
    var showClipboardHelper: Bool {
        get { activeSheet == .clipboardHelper }
        set { if newValue { activeSheet = .clipboardHelper } else if activeSheet == .clipboardHelper { activeSheet = nil } }
    }
    var showSiteNotesSheet: Bool {
        get { activeSheet == .siteNotes }
        set { if newValue { activeSheet = .siteNotes } else if activeSheet == .siteNotes { activeSheet = nil } }
    }
    var showSiteProfilesSheet: Bool {
        get { activeSheet == .siteProfiles }
        set { if newValue { activeSheet = .siteProfiles } else if activeSheet == .siteProfiles { activeSheet = nil } }
    }
    var showUserscriptsSheet: Bool {
        get { activeSheet == .userscripts }
        set { if newValue { activeSheet = .userscripts } else if activeSheet == .userscripts { activeSheet = nil } }
    }
    var showMediaPanelSheet: Bool {
        get { activeSheet == .mediaPanel }
        set { if newValue { activeSheet = .mediaPanel } else if activeSheet == .mediaPanel { activeSheet = nil } }
    }
    var showQRGeneratorURL: String? {
        get { if case .qrGenerator(let s) = activeSheet { return s }; return nil }
        set { activeSheet = newValue.map { .qrGenerator($0) } }
    }
    var showImageViewerURL: URL? {
        get { if case .imageViewer(let u) = activeSheet { return u }; return nil }
        set { activeSheet = newValue.map { .imageViewer($0) } }
    }
    var showTranslateText: String? {
        get { if case .quickTranslate(let t) = activeSheet { return t }; return nil }
        set { activeSheet = newValue.map { .quickTranslate($0) } }
    }

    // Subsystems
    let adBlock = AdBlockEngine()
    let adGuardUpdater = AdGuardScriptUpdater()
    let downloads = DownloadManager()
    let privacy = PrivacyManager()

    private let storageKey = "com.nvirya.browser.state.v1"

    init() {
        loadState()
        if tabs.isEmpty {
            let initial = BrowserTab(groupID: tabGroups.first?.id)
            tabs = [initial]
            activeTabID = initial.id
        } else if activeTabID == nil || !tabs.contains(where: { $0.id == activeTabID }) {
            activeTabID = tabs.first?.id
        }
        selectedGroupID = tabGroups.first?.id
        HapticsManager.shared.isEnabled = settings.hapticsEnabled
        loadHomeBackground()
        adBlock.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        adGuardUpdater.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        downloads.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        privacy.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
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
            floatingTabIDs.removeAll { $0 == id }
            if expandedFloatingTabID == id {
                expandedFloatingTabID = nil
            }
            if tabs.isEmpty || visibleTabs.isEmpty {
                let fresh = BrowserTab(
                    groupID: isPrivateMode ? nil : (selectedGroupID ?? tabGroups.first?.id),
                    isPrivate: isPrivateMode
                )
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
        guard !isPrivate, !isPrivateMode, !urlString.isEmpty, urlString.hasPrefix("http") else { return }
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

    private func loadState() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let snap = try? JSONDecoder().decode(PersistedSnapshot.self, from: data) else {
            return
        }
        tabs = snap.tabs
        activeTabID = snap.activeTabID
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

    // MARK: - Zalo-Style Floating Bubbles (Max 5)

    func popOutToFloatingBubble(tabID: UUID) {
        guard tabs.contains(where: { $0.id == tabID }) else { return }
        if floatingTabIDs.contains(tabID) {
            withAnimation(NVSpring.bouncy) {
                expandedFloatingTabID = tabID
            }
            return
        }
        guard floatingTabIDs.count < 5 else {
            HapticsManager.shared.warning()
            showToast(L10n.t("floating_limit", lang: settings.language))
            return
        }
        withAnimation(NVSpring.bouncy) {
            floatingTabIDs.append(tabID)
            expandedFloatingTabID = nil
            if activeTabID == tabID {
                if let fallback = visibleTabs.first(where: { $0.id != tabID && !floatingTabIDs.contains($0.id) }) {
                    activeTabID = fallback.id
                } else {
                    let fresh = BrowserTab(groupID: selectedGroupID ?? tabGroups.first?.id, isPrivate: isPrivateMode)
                    tabs.append(fresh)
                    activeTabID = fresh.id
                }
            }
        }
        HapticsManager.shared.pop()
    }

    func expandFloatingBubbleToFullTab(_ tabID: UUID) {
        withAnimation(NVSpring.bouncy) {
            floatingTabIDs.removeAll { $0 == tabID }
            if expandedFloatingTabID == tabID { expandedFloatingTabID = nil }
            if let tab = tabs.first(where: { $0.id == tabID }) {
                isPrivateMode = tab.isPrivate
                if !tab.isPrivate, let gid = tab.groupID {
                    selectedGroupID = gid
                }
                activeTabID = tabID
            }
        }
        HapticsManager.shared.tap()
    }

    func dismissFloatingBubble(_ tabID: UUID, closeUnderlyingTab: Bool = false) {
        withAnimation(NVSpring.snappy) {
            floatingTabIDs.removeAll { $0 == tabID }
            if expandedFloatingTabID == tabID { expandedFloatingTabID = nil }
        }
        if closeUnderlyingTab {
            closeTab(id: tabID)
        }
    }

    // MARK: - Per-Site Page Zoom (50% - 300%)

    func currentZoom(for tab: BrowserTab?) -> Double {
        guard let tab else { return settings.isDesktopWindowMode ? settings.desktopPageZoom : 1.0 }
        let host = tab.host.lowercased()
        if !host.isEmpty, let saved = settings.siteZoomLevels[host] {
            return min(3.0, max(0.5, saved))
        }
        if abs(tab.pageZoom - 1.0) > 0.01 {
            return min(3.0, max(0.5, tab.pageZoom))
        }
        return settings.isDesktopWindowMode ? min(3.0, max(0.5, settings.desktopPageZoom)) : 1.0
    }

    func setZoom(_ value: Double, for tabID: UUID) {
        let clamped = (min(3.0, max(0.5, value)) * 100).rounded() / 100.0
        guard let idx = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        tabs[idx].pageZoom = clamped
        let host = tabs[idx].host.lowercased()
        if !host.isEmpty {
            if abs(clamped - 1.0) < 0.01 && !settings.isDesktopWindowMode {
                settings.siteZoomLevels.removeValue(forKey: host)
            } else {
                settings.siteZoomLevels[host] = clamped
            }
        }
        saveState()
    }

    // MARK: - Interactive Redirect / Popup Notice (v12_0_0.js UX)

    func presentRedirectPrompt(_ request: RedirectPromptRequest) {
        withAnimation(NVSpring.bouncy) {
            activeRedirectPrompt = request
        }
        HapticsManager.shared.warning()
        let reqID = request.id
        Task {
            try? await Task.sleep(nanoseconds: 8_500_000_000)
            if activeRedirectPrompt?.id == reqID {
                withAnimation(NVSpring.smooth) {
                    activeRedirectPrompt = nil
                }
            }
        }
    }

    func allowRedirectHost(_ host: String) {
        let clean = host.lowercased()
        if !clean.isEmpty {
            tempAllowedRedirectHosts.insert(clean)
        }
        withAnimation(NVSpring.snappy) {
            activeRedirectPrompt = nil
        }
    }

    // MARK: - Delete Recent / Shortcut + PC Mode Interface Restart + Auto-Spawn Start Page

    func removeHistoryItem(id: UUID) {
        withAnimation(NVSpring.snappy) {
            history.removeAll { $0.id == id }
        }
        HapticsManager.shared.tap()
        saveState()
    }

    func removeShortcut(id: UUID) {
        withAnimation(NVSpring.snappy) {
            shortcuts.removeAll { $0.id == id }
        }
        HapticsManager.shared.tap()
        saveState()
    }

    func restartInterfaceForPCMode() {
        activeSheet = nil
        activeCover = nil
        withAnimation(.easeInOut(duration: 0.18)) {
            isRestartingInterface = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { [weak self] in
            guard let self else { return }
            self.appRestartToken = UUID()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                withAnimation(.easeOut(duration: 0.25)) {
                    self.isRestartingInterface = false
                }
            }
        }
    }

    func recordBackgroundTimestamp() {
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastActiveKey)
    }

    func spawnFreshStartPageIfIdleExceeded() {
        let mins = settings.autoNewTabIntervalMinutes
        guard mins > 0 else { return }
        let last = UserDefaults.standard.double(forKey: lastActiveKey)
        guard last > 0 else { return }
        let elapsed = Date().timeIntervalSince1970 - last
        if elapsed >= Double(mins * 60) {
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastActiveKey)
            if activeTab?.isStartPage == false {
                isSplitViewEnabled = false
                expandedFloatingTabID = nil
                _ = createNewTab(urlString: "", inBackground: false, isPrivate: false)
            }
        }
    }
}
