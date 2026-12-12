import Foundation
import WebKit

/// Dual-layer AdBlock & Anti-Tracking engine combining WebKit's native WKContentRuleList
/// with Nvirya AdGuard Lite JS cosmetic filtering, tracking parameter cleanup, and Safe Browsing.
@MainActor
final class AdBlockEngine: ObservableObject {
    @Published var blockedNetworkCount: Int = 0
    @Published var blockedTrackerCount: Int = 0
    @Published var hiddenCosmeticCount: Int = 0
    @Published var cleanedTrackingURLCount: Int = 0
    @Published var blockedPopupCount: Int = 0

    var totalBlockedCount: Int {
        blockedNetworkCount + hiddenCosmeticCount + blockedPopupCount
    }

    private let statsKey = "com.nvirya.browser.adblock.stats.v1"

    init() {
        loadStats()
    }

    private func loadStats() {
        let d = UserDefaults.standard
        blockedNetworkCount = d.integer(forKey: statsKey + ".net")
        blockedTrackerCount = d.integer(forKey: statsKey + ".trk")
        hiddenCosmeticCount = d.integer(forKey: statsKey + ".cos")
        cleanedTrackingURLCount = d.integer(forKey: statsKey + ".cln")
        blockedPopupCount = d.integer(forKey: statsKey + ".pop")
    }

    private func persistStats() {
        let d = UserDefaults.standard
        d.set(blockedNetworkCount, forKey: statsKey + ".net")
        d.set(blockedTrackerCount, forKey: statsKey + ".trk")
        d.set(hiddenCosmeticCount, forKey: statsKey + ".cos")
        d.set(cleanedTrackingURLCount, forKey: statsKey + ".cln")
        d.set(blockedPopupCount, forKey: statsKey + ".pop")
    }

    func resetStats() {
        blockedNetworkCount = 0
        blockedTrackerCount = 0
        hiddenCosmeticCount = 0
        cleanedTrackingURLCount = 0
        blockedPopupCount = 0
        filteringLog.removeAll()
        persistStats()
    }
    @Published var filterLists: [CustomFilterList] = CustomFilterList.defaults
    @Published var customRules: [String] = []
    @Published var filteringLog: [FilteringLogEntry] = []
    @Published var isCompiling: Bool = false
    @Published var lastCompiledRuleCount: Int = 0

    private(set) var compiledRuleList: WKContentRuleList?
    private let ruleListIdentifier = "com.nvirya.browser.adblock.rules"
    private let maxLogEntries = 200

    static let trackingParameters: Set<String> = [
        "utm_source", "utm_medium", "utm_campaign", "utm_term", "utm_content", "utm_id",
        "fbclid", "gclid", "dclid", "msclkid", "yclid", "twclid", "ttclid",
        "mc_cid", "mc_eid", "igshid", "si", "ref_src", "ref_url", "_hsenc", "_hsmi", "spm"
    ]

    static let suspiciousPhishingKeywords: [String] = [
        "login-verify-apple", "icloud-unlock-free", "free-robux-claim",
        "bank-urgent-verify", "wallet-seed-restore", "crypto-airdrop-claim"
    ]

    static let builtInBlockedDomains: [String] = [
        "doubleclick.net", "googlesyndication.com", "googleadservices.com", "adservice.google.com",
        "googletagmanager.com", "google-analytics.com", "analytics.google.com",
        "connect.facebook.net", "pixel.facebook.com", "ads.facebook.com",
        "ads.twitter.com", "analytics.twitter.com", "analytics.tiktok.com",
        "amazon-adsystem.com", "adnxs.com", "taboola.com", "outbrain.com",
        "criteo.com", "criteo.net", "pubmatic.com", "rubiconproject.com",
        "openx.net", "casalemedia.com", "smartadserver.com", "adform.net",
        "popads.net", "popcash.net", "propellerads.com", "exoclick.com",
        "juicyads.com", "trafficjunky.net", "mgid.com", "revcontent.com",
        "hotjar.com", "mixpanel.com", "segment.io", "amplitude.com",
        "fullstory.com", "clarity.ms", "scorecardresearch.com", "quantserve.com",
        "chartbeat.com", "newrelic.com", "nr-data.net", "sentry.io",
        "moatads.com", "iasds01.com", "doubleverify.com", "adsrvr.org",
        "bidswitch.net", "demdex.net", "krxd.net", "bluekai.com",
        "branch.io", "appsflyer.com", "adjust.com", "kochava.com",
        "flurry.com", "unityads.unity3d.com", "applovin.com", "vungle.com",
        "inmobi.com", "mopub.com", "chartboost.com", "ironsrc.com"
    ]

    // MARK: - Compile WKContentRuleList

    func compileRules(disabledDomains: [String] = [], blockThirdPartyCookies: Bool = true) async {
        isCompiling = true
        defer { isCompiling = false }

        var rules: [[String: Any]] = []
        let unlessDomains = disabledDomains.map { "*\($0)" }

        // 1. Built-in Ad & Tracker Network Rules
        if filterLists.first(where: { $0.urlString == "builtin://nvirya-core" })?.isEnabled ?? true {
            for domain in Self.builtInBlockedDomains {
                let escaped = domain.replacingOccurrences(of: ".", with: "\\.")
                var trigger: [String: Any] = [
                    "url-filter": "^https?://([a-z0-9-]+\\.)*\(escaped)/",
                    "load-type": ["third-party"]
                ]
                if !unlessDomains.isEmpty {
                    trigger["unless-domain"] = unlessDomains
                }
                rules.append([
                    "trigger": trigger,
                    "action": ["type": "block"]
                ])
            }
        }

        // 2. Third-party Cookie Blocking (#35)
        if blockThirdPartyCookies {
            var trigger: [String: Any] = [
                "url-filter": ".*",
                "load-type": ["third-party"]
            ]
            if !unlessDomains.isEmpty {
                trigger["unless-domain"] = unlessDomains
            }
            rules.append([
                "trigger": trigger,
                "action": ["type": "block-cookies"]
            ])
        }

        // 3. Imported EasyList / EasyPrivacy & Custom Rules (#23, #24)
        var allRawLines: [String] = customRules
        for list in filterLists where list.isEnabled && !list.rawRules.isEmpty {
            allRawLines.append(contentsOf: list.rawRules.components(separatedBy: .newlines))
        }

        for line in allRawLines.prefix(1500) {
            if let converted = convertFilterLineToWebKitRule(line, unlessDomains: unlessDomains) {
                rules.append(converted)
            }
        }

        guard let jsonData = try? JSONSerialization.data(withJSONObject: rules),
              let jsonString = String(data: jsonData, encoding: .utf8) else {
            return
        }

        lastCompiledRuleCount = rules.count
        do {
            let compiled = try await WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: ruleListIdentifier,
                encodedContentRuleList: jsonString
            )
            self.compiledRuleList = compiled
        } catch {
            appendLog(host: "engine", target: "WKContentRuleList", action: .allowed, reason: "Compile fallback: \(error.localizedDescription)")
        }
    }

    private func convertFilterLineToWebKitRule(_ rawLine: String, unlessDomains: [String]) -> [String: Any]? {
        let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        if line.isEmpty || line.hasPrefix("!") || line.hasPrefix("[") || line.hasPrefix("@@") {
            return nil
        }
        // Cosmetic rule: example.com##.ad-banner or ##.ad-banner
        if let range = line.range(of: "##") {
            let domainPart = String(line[..<range.lowerBound])
            let selector = String(line[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            guard !selector.isEmpty, !selector.contains(":has(") else { return nil }
            var trigger: [String: Any] = ["url-filter": ".*"]
            if !domainPart.isEmpty {
                trigger["if-domain"] = domainPart.split(separator: ",").map { "*\($0)" }
            } else if !unlessDomains.isEmpty {
                trigger["unless-domain"] = unlessDomains
            }
            return [
                "trigger": trigger,
                "action": ["type": "css-display-none", "selector": selector]
            ]
        }
        // Domain block rule: ||ads.example.com^
        if line.hasPrefix("||") {
            let cleaned = line.dropFirst(2).replacingOccurrences(of: "^", with: "").components(separatedBy: "$").first ?? ""
            guard !cleaned.isEmpty, cleaned.contains("."), !cleaned.contains("*") else { return nil }
            let escaped = cleaned.replacingOccurrences(of: ".", with: "\\.")
            var trigger: [String: Any] = ["url-filter": "^https?://([a-z0-9-]+\\.)*\(escaped)"]
            if !unlessDomains.isEmpty {
                trigger["unless-domain"] = unlessDomains
            }
            return [
                "trigger": trigger,
                "action": ["type": "block"]
            ]
        }
        return nil
    }

    // MARK: - Blocklist Update Manager (#40)

    func updateRemoteFilterLists() async {
        for idx in filterLists.indices {
            let urlStr = filterLists[idx].urlString
            guard urlStr.hasPrefix("https://"), let url = URL(string: urlStr) else { continue }
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                if let text = String(data: data, encoding: .utf8) {
                    let lines = text.components(separatedBy: .newlines)
                    let sample = lines.prefix(600).joined(separator: "\n")
                    filterLists[idx].rawRules = sample
                    filterLists[idx].ruleCount = lines.filter { !$0.isEmpty && !$0.hasPrefix("!") }.count
                    filterLists[idx].lastUpdated = Date()
                }
            } catch {
                appendLog(host: url.host ?? "filter", target: filterLists[idx].name, action: .allowed, reason: "Update failed")
            }
        }
        await compileRules()
    }

    // MARK: - Tracking Parameter Removal (#17, #37)

    func cleanURL(_ url: URL) -> (url: URL, removedCount: Int) {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.queryItems, !items.isEmpty else {
            return (url, 0)
        }
        let filtered = items.filter { !Self.trackingParameters.contains($0.name.lowercased()) }
        let removed = items.count - filtered.count
        if removed == 0 { return (url, 0) }
        components.queryItems = filtered.isEmpty ? nil : filtered
        if let clean = components.url {
            cleanedTrackingURLCount += removed
            appendLog(host: url.host ?? "", target: "Removed \(removed) tracking params", action: .cleaned, reason: "Tracking Parameter Removal")
            return (clean, removed)
        }
        return (url, 0)
    }

    // MARK: - Safe Browsing Check (#71) & Network Request Heuristic

    func isSuspiciousURL(_ url: URL) -> String? {
        let full = url.absoluteString.lowercased()
        let host = (url.host ?? "").lowercased()
        for kw in Self.suspiciousPhishingKeywords where host.contains(kw) || full.contains(kw) {
            return "Matches known phishing pattern (\(kw))"
        }
        if host.contains("xn--") && (host.contains("apple") || host.contains("bank") || host.contains("paypal")) {
            return "Potential IDN homograph lookalike domain"
        }
        return nil
    }

    func shouldBlockNavigationURL(_ url: URL, currentHost: String) -> Bool {
        let host = (url.host ?? "").lowercased()
        guard !host.isEmpty, host != currentHost.lowercased() else { return false }
        for blocked in Self.builtInBlockedDomains where host == blocked || host.hasSuffix(".\(blocked)") {
            blockedNetworkCount += 1
            persistStats()
            blockedTrackerCount += 1
            appendLog(host: currentHost, target: host, action: .blocked, reason: "Built-in Ad/Tracker Rule")
            return true
        }
        return false
    }

    // MARK: - Logging (Bounded Ring Buffer)

    func appendLog(host: String, target: String, action: FilteringLogEntry.ActionKind, reason: String) {
        let entry = FilteringLogEntry(timestamp: Date(), host: host, target: target, action: action, reason: reason)
        filteringLog.insert(entry, at: 0)
        if filteringLog.count > maxLogEntries {
            filteringLog.removeLast(filteringLog.count - maxLogEntries)
        }
    }

    func recordCosmeticHide(host: String, count: Int) {
        hiddenCosmeticCount += count
        appendLog(host: host, target: "\(count) element(s)", action: .cosmetic, reason: "Cosmetic Filter")
    }

    func recordNetworkBlock(host: String, target: String, reason: String = "Network Filter") {
        blockedNetworkCount += 1
        blockedTrackerCount += 1
        persistStats()
        appendLog(host: host, target: target, action: .blocked, reason: reason)
    }

    func recordPopupBlock(host: String, target: String, reason: String = "Pop-up / Redirect Guard") {
        blockedPopupCount += 1
        persistStats()
        appendLog(host: host, target: target, action: .blocked, reason: reason)
    }
}
