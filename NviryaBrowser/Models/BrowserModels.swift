import SwiftUI
import Foundation

// MARK: - Appearance & Customization

enum ThemePreference: String, Codable, CaseIterable, Identifiable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"

    var id: String { rawValue }

    func localizedName(_ lang: AppLanguage) -> String {
        switch self {
        case .system: return L10n.t("theme_system", lang: lang)
        case .light: return L10n.t("theme_light", lang: lang)
        case .dark: return L10n.t("theme_dark", lang: lang)
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum AccentPreset: String, Codable, CaseIterable, Identifiable {
    case cyan = "Cyan"
    case blue = "Blue"
    case emerald = "Emerald"
    case violet = "Violet"
    case rose = "Rose"
    case amber = "Amber"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .cyan: return Color(red: 0.024, green: 0.698, blue: 0.945)
        case .blue: return Color(red: 0.102, green: 0.451, blue: 0.910) // #1A73E8 Chrome blue
        case .emerald: return Color(red: 0.063, green: 0.725, blue: 0.506)
        case .violet: return Color(red: 0.545, green: 0.361, blue: 0.965)
        case .rose: return Color(red: 0.957, green: 0.247, blue: 0.369)
        case .amber: return Color(red: 0.961, green: 0.620, blue: 0.043)
        }
    }
}

enum ToolbarPosition: String, Codable, CaseIterable, Identifiable {
    case bottom = "Bottom"
    case top = "Top"
    var id: String { rawValue }

    func localizedName(_ lang: AppLanguage) -> String {
        switch self {
        case .bottom: return L10n.t("pos_bottom", lang: lang)
        case .top: return L10n.t("pos_top", lang: lang)
        }
    }
}

enum ToolbarActionItem: String, Codable, CaseIterable, Identifiable {
    case back = "Back"
    case forward = "Forward"
    case adblock = "Shield"
    case newTab = "New Tab"
    case tabs = "Tabs"
    case bookmarks = "Bookmarks"
    case devtools = "DevTools"
    case reader = "Reader"
    case share = "Share"
    case commandPalette = "Commands"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .back: return "chevron.backward"
        case .forward: return "chevron.forward"
        case .adblock: return "shield.lefthalf.filled"
        case .newTab: return "plus"
        case .tabs: return "square.on.square"
        case .bookmarks: return "book"
        case .devtools: return "hammer"
        case .reader: return "doc.plaintext"
        case .share: return "square.and.arrow.up"
        case .commandPalette: return "command"
        }
    }
}

// MARK: - Search Engines

enum SearchEngine: String, Codable, CaseIterable, Identifiable {
    case google = "Google"
    case bing = "Bing"
    case duckDuckGo = "DuckDuckGo"
    case brave = "Brave Search"
    case custom = "Custom"

    var id: String { rawValue }

    func searchURL(for query: String, customTemplate: String) -> URL? {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        let template: String
        switch self {
        case .google: template = "https://www.google.com/search?q=%@"
        case .bing: template = "https://www.bing.com/search?q=%@"
        case .duckDuckGo: template = "https://duckduckgo.com/?q=%@"
        case .brave: template = "https://search.brave.com/search?q=%@"
        case .custom:
            let clean = customTemplate.trimmingCharacters(in: .whitespacesAndNewlines)
            if clean.contains("{q}") {
                return URL(string: clean.replacingOccurrences(of: "{q}", with: encoded))
            }
            template = "https://www.google.com/search?q=%@"
        }
        return URL(string: String(format: template, encoded))
    }

    var suggestURLPrefix: String {
        switch self {
        case .google, .custom: return "https://suggestqueries.google.com/complete/search?client=firefox&q="
        case .duckDuckGo: return "https://duckduckgo.com/ac/?type=list&q="
        case .bing: return "https://api.bing.com/osjson.aspx?query="
        case .brave: return "https://search.brave.com/api/suggest?q="
        }
    }
}

// MARK: - Device Presets (#126) & User-Agent Switcher (#52)

enum DevicePreset: String, Codable, CaseIterable, Identifiable {
    case automatic = "Default iOS"
    case iPhoneSafari = "iPhone Safari"
    case iPadSafari = "iPad Safari"
    case macSafari = "Mac Safari"
    case desktopChrome = "Desktop Chrome"

    var id: String { rawValue }

    var isDesktop: Bool {
        self == .macSafari || self == .desktopChrome
    }

    var userAgent: String? {
        switch self {
        case .automatic:
            return nil
        case .iPhoneSafari:
            return "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        case .iPadSafari:
            return "Mozilla/5.0 (iPad; CPU OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        case .macSafari:
            return "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
        case .desktopChrome:
            return "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
        }
    }

    var systemImage: String {
        switch self {
        case .automatic, .iPhoneSafari: return "iphone"
        case .iPadSafari: return "ipad"
        case .macSafari, .desktopChrome: return "desktopcomputer"
        }
    }
}

// MARK: - Tabs & Tab Groups

struct TabGroup: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var icon: String
    var accent: AccentPreset

    static let defaults: [TabGroup] = [
        TabGroup(name: "General", icon: "safari", accent: .cyan),
        TabGroup(name: "Work", icon: "briefcase", accent: .blue),
        TabGroup(name: "Development", icon: "chevron.left.forwardslash.chevron.right", accent: .violet),
        TabGroup(name: "Entertainment", icon: "play.rectangle", accent: .rose)
    ]
}

struct BrowserTab: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String = "Start Page"
    var urlString: String = ""
    var groupID: UUID?
    var isPrivate: Bool = false
    var isPinned: Bool = false
    var lastAccessed: Date = Date()
    var devicePreset: DevicePreset = .automatic
    var isDarkModeInjected: Bool = false
    var isJavaScriptEnabled: Bool = true
    var pageZoom: Double = 1.0

    var url: URL? { URL(string: urlString) }
    var host: String { url?.host ?? "" }
    var isStartPage: Bool { urlString.isEmpty }

    init(
        id: UUID = UUID(),
        title: String = "Start Page",
        urlString: String = "",
        groupID: UUID? = nil,
        isPrivate: Bool = false,
        isPinned: Bool = false,
        lastAccessed: Date = Date(),
        devicePreset: DevicePreset = .automatic,
        isDarkModeInjected: Bool = false,
        isJavaScriptEnabled: Bool = true,
        pageZoom: Double = 1.0
    ) {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.groupID = groupID
        self.isPrivate = isPrivate
        self.isPinned = isPinned
        self.lastAccessed = lastAccessed
        self.devicePreset = devicePreset
        self.isDarkModeInjected = isDarkModeInjected
        self.isJavaScriptEnabled = isJavaScriptEnabled
        self.pageZoom = pageZoom
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Start Page"
        urlString = try c.decodeIfPresent(String.self, forKey: .urlString) ?? ""
        groupID = try c.decodeIfPresent(UUID.self, forKey: .groupID)
        isPrivate = try c.decodeIfPresent(Bool.self, forKey: .isPrivate) ?? false
        isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        lastAccessed = try c.decodeIfPresent(Date.self, forKey: .lastAccessed) ?? Date()
        devicePreset = try c.decodeIfPresent(DevicePreset.self, forKey: .devicePreset) ?? .automatic
        isDarkModeInjected = try c.decodeIfPresent(Bool.self, forKey: .isDarkModeInjected) ?? false
        isJavaScriptEnabled = try c.decodeIfPresent(Bool.self, forKey: .isJavaScriptEnabled) ?? true
        pageZoom = try c.decodeIfPresent(Double.self, forKey: .pageZoom) ?? 1.0
    }
}

struct RedirectPromptRequest: Identifiable, Equatable {
    let id = UUID()
    let sourceHost: String
    let targetURL: URL
    let kind: String // "popup" or "redirect"
    let tabID: UUID
}

// MARK: - Bookmarks, History, Reading List, Shortcuts

struct BookmarkItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var urlString: String
    var folder: String = "Bookmarks"
    var createdAt: Date = Date()
}

struct HistoryItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var urlString: String
    var visitedAt: Date = Date()
}

struct ReadingListItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var urlString: String
    var excerpt: String = ""
    var offlineText: String?
    var savedAt: Date = Date()
    var isRead: Bool = false
}

struct QuickShortcut: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var urlString: String
    var systemImage: String

    static let defaults: [QuickShortcut] = [
        QuickShortcut(title: "Google", urlString: "https://www.google.com", systemImage: "magnifyingglass"),
        QuickShortcut(title: "YouTube", urlString: "https://www.youtube.com", systemImage: "play.tv"),
        QuickShortcut(title: "GitHub", urlString: "https://github.com", systemImage: "chevron.left.forwardslash.chevron.right"),
        QuickShortcut(title: "Wikipedia", urlString: "https://en.wikipedia.org", systemImage: "book.closed"),
        QuickShortcut(title: "MDN Docs", urlString: "https://developer.mozilla.org", systemImage: "doc.text.magnifyingglass"),
        QuickShortcut(title: "Apple", urlString: "https://www.apple.com", systemImage: "laptopcomputer"),
        QuickShortcut(title: "Reddit", urlString: "https://www.reddit.com", systemImage: "bubble.left.and.bubble.right"),
        QuickShortcut(title: "X", urlString: "https://x.com", systemImage: "at")
    ]
}

// MARK: - AdBlock & Privacy Models

struct CustomFilterList: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var urlString: String
    var isEnabled: Bool = true
    var ruleCount: Int = 0
    var lastUpdated: Date?
    var rawRules: String = ""

    static let defaults: [CustomFilterList] = [
        CustomFilterList(name: "Nvirya Core Network", urlString: "builtin://nvirya-core", isEnabled: true, ruleCount: 64, lastUpdated: Date()),
        CustomFilterList(name: "EasyList (Web)", urlString: "https://easylist.to/easylist/easylist.txt", isEnabled: true, ruleCount: 0, lastUpdated: nil),
        CustomFilterList(name: "EasyPrivacy (Trackers)", urlString: "https://easylist.to/easylist/easyprivacy.txt", isEnabled: true, ruleCount: 0, lastUpdated: nil)
    ]
}

struct FilteringLogEntry: Identifiable, Equatable {
    let id = UUID()
    let timestamp: Date
    let host: String
    let target: String
    let action: ActionKind
    let reason: String

    enum ActionKind: String {
        case blocked = "Blocked"
        case allowed = "Allowed"
        case cosmetic = "Hidden"
        case cleaned = "Cleaned"
    }
}

struct SitePermission: Codable, Equatable {
    var camera: PermissionChoice = .ask
    var microphone: PermissionChoice = .ask
    var location: PermissionChoice = .ask

    enum PermissionChoice: String, Codable, CaseIterable {
        case ask = "Ask"
        case allow = "Allow"
        case deny = "Deny"
    }
}

struct TLSInfo: Equatable {
    var isSecure: Bool = false
    var host: String = ""
    var protocolVersion: String = "TLS"
    var issuerSummary: String = "Verified by iOS Trust Store"
    var statusText: String = "Secure Connection"
}

// MARK: - DevTools, Snippets, Userscripts, Profiles, Notes

struct ConsoleLogEntry: Identifiable, Equatable {
    let id = UUID()
    let timestamp: Date
    let level: String
    let message: String
}

struct NetworkLogEntry: Identifiable, Equatable {
    let id = UUID()
    let timestamp: Date
    let kind: String
    let method: String
    let url: String
    let status: Int
    let durationMs: Int
    let mime: String
}

struct UserscriptItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var matchPattern: String = "*"
    var code: String
    var isEnabled: Bool = true
    var runAtDocumentStart: Bool = false
}

struct JSSnippet: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var code: String

    static let defaults: [JSSnippet] = [
        JSSnippet(name: "Highlight Links", code: "document.querySelectorAll('a').forEach(a => a.style.outline = '1px solid #0A84FF');"),
        JSSnippet(name: "Unlock Right-Click", code: "['contextmenu','copy','selectstart'].forEach(e => window.addEventListener(e, ev => ev.stopPropagation(), true));"),
        JSSnippet(name: "List Page Images", code: "console.log(Array.from(document.images).map(i => i.src));")
    ]
}

struct SiteProfile: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var domain: String
    var adBlockEnabled: Bool = true
    var javaScriptEnabled: Bool = true
    var devicePreset: DevicePreset = .automatic
    var customCSS: String = ""
    var customJS: String = ""
    var elementHidingSelectors: [String] = []
    var headerOverrides: [String: String] = [:]
    var permissions: SitePermission = SitePermission()
}

struct SiteNote: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var domain: String
    var urlString: String
    var content: String
    var updatedAt: Date = Date()
}

struct ClipboardEntry: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var text: String
    var sourceHost: String
    var copiedAt: Date = Date()
}

// MARK: - Downloads

struct DownloadRecord: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var filename: String
    var sourceURL: String
    var mimeType: String
    var totalBytes: Int64 = 0
    var receivedBytes: Int64 = 0
    var state: DownloadState = .inProgress
    var localRelativePath: String?
    var createdAt: Date = Date()

    enum DownloadState: String, Codable {
        case inProgress = "Downloading"
        case paused = "Paused"
        case completed = "Completed"
        case failed = "Failed"
    }

    var progress: Double {
        guard totalBytes > 0 else { return state == .completed ? 1.0 : 0.0 }
        return min(1.0, max(0.0, Double(receivedBytes) / Double(totalBytes)))
    }
}

// MARK: - Reader Mode & DevTools Snapshot Models

struct ReaderArticle: Equatable {
    struct Block: Identifiable, Equatable {
        let id = UUID()
        let tag: String
        let text: String
    }
    var title: String
    var byline: String
    var urlString: String
    var blocks: [Block]
}

struct MediaItemInfo: Identifiable, Equatable {
    let id = UUID()
    let index: Int
    let tag: String
    let src: String
    let paused: Bool
    let muted: Bool
    let duration: Double
    let currentTime: Double
    let playbackRate: Double
}

struct PageImageInfo: Identifiable, Equatable {
    let id = UUID()
    let src: String
    let alt: String
    let width: Int
    let height: Int
}

struct PagePerformanceMetrics: Equatable {
    var ttfbMs: Int = 0
    var domInteractiveMs: Int = 0
    var fcpMs: Int = 0
    var loadEventMs: Int = 0
    var resourceCount: Int = 0
}

struct ViewportMetrics: Equatable {
    var width: Int = 0
    var height: Int = 0
    var dpr: Double = 1.0
    var scrollHeight: Int = 0
}

// MARK: - Settings & Portable Config (#132)

struct SavedAccount: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var email: String
    var avatarURL: String
}

struct BrowserSettings: Codable, Equatable {
    var theme: ThemePreference = .system
    var accent: AccentPreset = .blue
    var toolbarPosition: ToolbarPosition = .bottom
    var toolbarAutoHide: Bool = true
    var isDesktopWindowMode: Bool = false
    var desktopPageZoom: Double = 0.72
    var language: AppLanguage = .system
    var showFloatingActionButton: Bool = false
    var showDevToolsFloatingButton: Bool = false
    var devToolsAutoHide: Bool = true
    var hapticsEnabled: Bool = true

    var searchEngine: SearchEngine = .google
    var customSearchTemplate: String = "https://www.google.com/search?q={q}"
    var searchSuggestionsEnabled: Bool = true

    var adBlockEnabled: Bool = true
    var cosmeticFilteringEnabled: Bool = true
    var popupBlockerEnabled: Bool = true
    var trackingParamRemovalEnabled: Bool = true
    var antiFingerprintEnabled: Bool = false
    var safeBrowsingEnabled: Bool = true
    var clipboardGuardEnabled: Bool = true
    var blockThirdPartyCookies: Bool = true

    var autoClearOnExit: Bool = false
    var lockPrivateTabsWithFaceID: Bool = false
    var dohProvider: DoHProvider = .cloudflare

    var readerFontSize: Double = 18
    var readerLineHeight: Double = 1.6
    var readerFontFamily: ReaderFontFamily = .system

    var toolbarItems: [ToolbarActionItem] = [.back, .forward, .adblock, .tabs, .commandPalette]
    var customHomeBackgroundFilename: String?

    var redirectPromptEnabled: Bool = true
    var hasAcceptedOnboarding: Bool = false
    var siteZoomLevels: [String: Double] = [:]
    var autoNewTabIntervalMinutes: Int = 30
    var backgroundKeepAliveEnabled: Bool = true
    var maxBackgroundActiveTabs: Int = 3
    var tabSleepTimeoutMinutes: Int = 15
    var homeBackgroundDim: Double = 0.35
    var accountName: String = ""
    var accountEmail: String = ""
    var accountAvatarURL: String = ""
    var savedAccounts: [SavedAccount] = []
    var cacheLimitMB: Int = 100
    var autoTrimCacheEnabled: Bool = true

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        theme = try c.decodeIfPresent(ThemePreference.self, forKey: .theme) ?? .system
        accent = try c.decodeIfPresent(AccentPreset.self, forKey: .accent) ?? .blue
        toolbarPosition = try c.decodeIfPresent(ToolbarPosition.self, forKey: .toolbarPosition) ?? .bottom
        toolbarAutoHide = try c.decodeIfPresent(Bool.self, forKey: .toolbarAutoHide) ?? true
        isDesktopWindowMode = try c.decodeIfPresent(Bool.self, forKey: .isDesktopWindowMode) ?? false
        desktopPageZoom = try c.decodeIfPresent(Double.self, forKey: .desktopPageZoom) ?? 0.72
        language = try c.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .system
        showFloatingActionButton = try c.decodeIfPresent(Bool.self, forKey: .showFloatingActionButton) ?? false
        showDevToolsFloatingButton = try c.decodeIfPresent(Bool.self, forKey: .showDevToolsFloatingButton) ?? false
        devToolsAutoHide = try c.decodeIfPresent(Bool.self, forKey: .devToolsAutoHide) ?? true
        hapticsEnabled = try c.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? true

        searchEngine = try c.decodeIfPresent(SearchEngine.self, forKey: .searchEngine) ?? .google
        customSearchTemplate = try c.decodeIfPresent(String.self, forKey: .customSearchTemplate) ?? "https://www.google.com/search?q={q}"
        searchSuggestionsEnabled = try c.decodeIfPresent(Bool.self, forKey: .searchSuggestionsEnabled) ?? true

        adBlockEnabled = try c.decodeIfPresent(Bool.self, forKey: .adBlockEnabled) ?? true
        cosmeticFilteringEnabled = try c.decodeIfPresent(Bool.self, forKey: .cosmeticFilteringEnabled) ?? true
        popupBlockerEnabled = try c.decodeIfPresent(Bool.self, forKey: .popupBlockerEnabled) ?? true
        trackingParamRemovalEnabled = try c.decodeIfPresent(Bool.self, forKey: .trackingParamRemovalEnabled) ?? true
        antiFingerprintEnabled = try c.decodeIfPresent(Bool.self, forKey: .antiFingerprintEnabled) ?? false
        safeBrowsingEnabled = try c.decodeIfPresent(Bool.self, forKey: .safeBrowsingEnabled) ?? true
        clipboardGuardEnabled = try c.decodeIfPresent(Bool.self, forKey: .clipboardGuardEnabled) ?? true
        blockThirdPartyCookies = try c.decodeIfPresent(Bool.self, forKey: .blockThirdPartyCookies) ?? true

        autoClearOnExit = try c.decodeIfPresent(Bool.self, forKey: .autoClearOnExit) ?? false
        lockPrivateTabsWithFaceID = try c.decodeIfPresent(Bool.self, forKey: .lockPrivateTabsWithFaceID) ?? false
        dohProvider = try c.decodeIfPresent(DoHProvider.self, forKey: .dohProvider) ?? .cloudflare

        readerFontSize = try c.decodeIfPresent(Double.self, forKey: .readerFontSize) ?? 18
        readerLineHeight = try c.decodeIfPresent(Double.self, forKey: .readerLineHeight) ?? 1.6
        readerFontFamily = try c.decodeIfPresent(ReaderFontFamily.self, forKey: .readerFontFamily) ?? .system

        toolbarItems = try c.decodeIfPresent([ToolbarActionItem].self, forKey: .toolbarItems) ?? [.back, .forward, .adblock, .tabs, .commandPalette]
        customHomeBackgroundFilename = try c.decodeIfPresent(String.self, forKey: .customHomeBackgroundFilename)

        redirectPromptEnabled = try c.decodeIfPresent(Bool.self, forKey: .redirectPromptEnabled) ?? true
        hasAcceptedOnboarding = try c.decodeIfPresent(Bool.self, forKey: .hasAcceptedOnboarding) ?? false
        siteZoomLevels = try c.decodeIfPresent([String: Double].self, forKey: .siteZoomLevels) ?? [:]
        autoNewTabIntervalMinutes = try c.decodeIfPresent(Int.self, forKey: .autoNewTabIntervalMinutes) ?? 30
        backgroundKeepAliveEnabled = try c.decodeIfPresent(Bool.self, forKey: .backgroundKeepAliveEnabled) ?? true
        maxBackgroundActiveTabs = try c.decodeIfPresent(Int.self, forKey: .maxBackgroundActiveTabs) ?? 3
        tabSleepTimeoutMinutes = try c.decodeIfPresent(Int.self, forKey: .tabSleepTimeoutMinutes) ?? 15
        homeBackgroundDim = try c.decodeIfPresent(Double.self, forKey: .homeBackgroundDim) ?? 0.35
        accountName = try c.decodeIfPresent(String.self, forKey: .accountName) ?? ""
        accountEmail = try c.decodeIfPresent(String.self, forKey: .accountEmail) ?? ""
        accountAvatarURL = try c.decodeIfPresent(String.self, forKey: .accountAvatarURL) ?? ""
        savedAccounts = try c.decodeIfPresent([SavedAccount].self, forKey: .savedAccounts) ?? []
        cacheLimitMB = try c.decodeIfPresent(Int.self, forKey: .cacheLimitMB) ?? 100
        autoTrimCacheEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoTrimCacheEnabled) ?? true
    }
}

enum DoHProvider: String, Codable, CaseIterable, Identifiable {
    case system = "System Default"
    case cloudflare = "Cloudflare (1.1.1.1)"
    case quad9 = "Quad9 (9.9.9.9)"
    case adguard = "AdGuard DNS"
    case nextDNS = "Google (8.8.8.8)"

    var id: String { rawValue }

    var endpointURL: String {
        switch self {
        case .system: return ""
        case .cloudflare: return "https://cloudflare-dns.com/dns-query"
        case .quad9: return "https://dns.quad9.net/dns-query"
        case .adguard: return "https://dns.adguard-dns.com/dns-query"
        case .nextDNS: return "https://dns.google/resolve"
        }
    }
}

enum ReaderFontFamily: String, Codable, CaseIterable, Identifiable {
    case system = "San Francisco"
    case serif = "New York"
    case rounded = "SF Rounded"
    case mono = "SF Mono"

    var id: String { rawValue }

    var design: Font.Design {
        switch self {
        case .system: return .default
        case .serif: return .serif
        case .rounded: return .rounded
        case .mono: return .monospaced
        }
    }
}

struct PortableConfig: Codable {
    var version: Int = 1
    var exportedAt: Date = Date()
    var settings: BrowserSettings
    var bookmarks: [BookmarkItem]
    var shortcuts: [QuickShortcut]
    var siteProfiles: [SiteProfile]
    var userscripts: [UserscriptItem]
    var snippets: [JSSnippet]
    var notes: [SiteNote]
    var customRules: [String]
}
