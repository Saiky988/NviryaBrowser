import Foundation
import WebKit

/// Multi-list WebKit content rule engine (`WKContentRuleList`) paired with Nvirya AdGuard Lite JS.
/// Removes the legacy 1,500-rule truncation, persists remote filter lists to disk with ETag support,
/// and supports `@@` exception rules and common ABP modifiers (`$third-party`, `$script`, `$image`).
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

    @Published var filterLists: [CustomFilterList] = CustomFilterList.defaults
    @Published var customRules: [String] = []
    @Published var filteringLog: [FilteringLogEntry] = []
    @Published var isCompiling: Bool = false
    @Published var lastCompiledRuleCount: Int = 0

    private(set) var compiledRuleLists: [WKContentRuleList] = []
    var compiledRuleList: WKContentRuleList? { compiledRuleLists.first }

    private let statsKey = "com.nvirya.browser.adblock.stats.v1"
    private let listsMetaKey = "com.nvirya.browser.adblock.lists.v2"
    private let maxLogEntries = 200
    private let maxRulesPerList = 35_000

    private var listsDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("NviryaAdBlock/lists", isDirectory: true)
    }

    init() {
        try? FileManager.default.createDirectory(at: listsDir, withIntermediateDirectories: true)
        loadStats()
        loadFilterListsFromDisk()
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

    private func saveFilterListsMeta() {
        let slim = filterLists.map { list -> CustomFilterList in
            var copy = list
            copy.rawRules = ""
            return copy
        }
        if let data = try? JSONEncoder().encode(slim) {
            UserDefaults.standard.set(data, forKey: listsMetaKey)
        }
    }

    private func loadFilterListsFromDisk() {
        if let data = UserDefaults.standard.data(forKey: listsMetaKey),
           let saved = try? JSONDecoder().decode([CustomFilterList].self, from: data),
           !saved.isEmpty {
            filterLists = saved
        }
        for i in filterLists.indices {
            let fileURL = cachedFileURL(for: filterLists[i])
            if let text = try? String(contentsOf: fileURL, encoding: .utf8) {
                filterLists[i].rawRules = text
            }
        }
    }

    private func cachedFileURL(for list: CustomFilterList) -> URL {
        let safe = list.id.uuidString
        return listsDir.appendingPathComponent("\(safe).txt")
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
        "inmobi.com", "mopub.com", "chartboost.com", "ironsrc.com",
        "clickadu.com", "clickadilla.com", "hilltopads.net", "monetag.com", "adsterra.com",
        "adspyglass.com", "realsrv.com", "exosrv.com", "trafficstars.com", "pushground.com",
        "richpush.co", "galaksion.com", "evadav.com", "rollerads.com", "acscdn.com",
        "onclkds.com", "tsyndicate.com", "go2cloud.org", "voluumtrk.com", "bemobtracks.com",
        "profitableratecpm.com", "highperformanceformat.com", "topcreativeformat.com"
    ]

    // MARK: - Compile Multiple WKContentRuleLists

    func compileRules(disabledDomains: [String] = [], blockThirdPartyCookies: Bool = true) async {
        isCompiling = true
        defer { isCompiling = false }

        let unlessDomains = disabledDomains.map { "*\($0)" }
        var newLists: [WKContentRuleList] = []
        var totalRules = 0

        // 1. Core Built-in + Cookie Blocking
        var coreRules: [[String: Any]] = []
        if filterLists.first(where: { $0.urlString == "builtin://nvirya-core" })?.isEnabled ?? true {
            for domain in Self.builtInBlockedDomains {
                let escaped = domain.replacingOccurrences(of: ".", with: "\\.")
                var trigger: [String: Any] = [
                    "url-filter": "^https?://([a-z0-9-]+\\.)*\(escaped)/",
                    "load-type": ["third-party"]
                ]
                if !unlessDomains.isEmpty { trigger["unless-domain"] = unlessDomains }
                coreRules.append(["trigger": trigger, "action": ["type": "block"]])
            }
        }
        if blockThirdPartyCookies {
            var trigger: [String: Any] = ["url-filter": ".*", "load-type": ["third-party"]]
            if !unlessDomains.isEmpty { trigger["unless-domain"] = unlessDomains }
            coreRules.append(["trigger": trigger, "action": ["type": "block-cookies"]])
        }
        if let compiled = await compileJSONRules(coreRules, identifier: "com.nvirya.browser.rules.core") {
            newLists.append(compiled)
            totalRules += coreRules.count
        }

        // 2. Remote Filter Lists (each list compiled separately for fast updates)
        for list in filterLists where list.isEnabled && list.urlString.hasPrefix("https://") && !list.rawRules.isEmpty {
            let lines = list.rawRules.components(separatedBy: .newlines)
            var rules: [[String: Any]] = []
            rules.reserveCapacity(min(lines.count, maxRulesPerList))
            for line in lines {
                if rules.count >= maxRulesPerList { break }
                if let converted = convertFilterLineToWebKitRule(line, unlessDomains: unlessDomains) {
                    rules.append(converted)
                }
            }
            if !rules.isEmpty,
               let compiled = await compileJSONRules(rules, identifier: "com.nvirya.browser.rules.\(list.id.uuidString)") {
                newLists.append(compiled)
                totalRules += rules.count
            }
        }

        // 3. User Custom Rules
        if !customRules.isEmpty {
            let rules = customRules.compactMap { convertFilterLineToWebKitRule($0, unlessDomains: unlessDomains) }
            if !rules.isEmpty,
               let compiled = await compileJSONRules(rules, identifier: "com.nvirya.browser.rules.custom") {
                newLists.append(compiled)
                totalRules += rules.count
            }
        }

        compiledRuleLists = newLists
        lastCompiledRuleCount = totalRules
    }

    private func compileJSONRules(_ rules: [[String: Any]], identifier: String) async -> WKContentRuleList? {
        guard !rules.isEmpty,
              let jsonData = try? JSONSerialization.data(withJSONObject: rules),
              let jsonString = String(data: jsonData, encoding: .utf8) else {
            return nil
        }
        do {
            return try await WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: identifier,
                encodedContentRuleList: jsonString
            )
        } catch {
            appendLog(host: "engine", target: identifier, action: .allowed, reason: "Compile skipped: \(error.localizedDescription)")
            return nil
        }
    }

    private func convertFilterLineToWebKitRule(_ rawLine: String, unlessDomains: [String]) -> [String: Any]? {
        let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        if line.isEmpty || line.hasPrefix("!") || line.hasPrefix("[") {
            return nil
        }

        // Exception rule: @@||example.com^
        if line.hasPrefix("@@||") {
            let body = line.dropFirst(4)
            let cleaned = body.components(separatedBy: "$").first?.replacingOccurrences(of: "^", with: "") ?? ""
            guard !cleaned.isEmpty, cleaned.contains("."), !cleaned.contains("*") else { return nil }
            let escaped = cleaned.replacingOccurrences(of: ".", with: "\\.")
            return [
                "trigger": ["url-filter": "^https?://([a-z0-9-]+\\.)*\(escaped)"],
                "action": ["type": "ignore-previous-rules"]
            ]
        }

        // Cosmetic rule: example.com##.ad-banner or ##.ad-banner
        if let range = line.range(of: "##") {
            let domainPart = String(line[..<range.lowerBound])
            let selector = String(line[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            guard !selector.isEmpty,
                  !selector.contains(":has("),
                  !selector.contains(":-abp-"),
                  !selector.contains(":xpath(") else { return nil }
            var trigger: [String: Any] = ["url-filter": ".*"]
            if !domainPart.isEmpty {
                let domains = domainPart.split(separator: ",").filter { !$0.hasPrefix("~") }.map { "*\($0)" }
                if !domains.isEmpty { trigger["if-domain"] = domains }
            } else if !unlessDomains.isEmpty {
                trigger["unless-domain"] = unlessDomains
            }
            return [
                "trigger": trigger,
                "action": ["type": "css-display-none", "selector": selector]
            ]
        }

        // Domain block rule: ||ads.example.com^$third-party,script
        if line.hasPrefix("||") {
            let parts = line.dropFirst(2).split(separator: "$", maxSplits: 1).map(String.init)
            let hostPart = parts[0].replacingOccurrences(of: "^", with: "")
            guard !hostPart.isEmpty, hostPart.contains("."), !hostPart.contains("*") else { return nil }
            let escaped = hostPart.replacingOccurrences(of: ".", with: "\\.")
            var trigger: [String: Any] = ["url-filter": "^https?://([a-z0-9-]+\\.)*\(escaped)"]
            if parts.count > 1 {
                let opts = Set(parts[1].lowercased().split(separator: ",").map(String.init))
                if opts.contains("third-party") { trigger["load-type"] = ["third-party"] }
                var resTypes: [String] = []
                if opts.contains("script") { resTypes.append("script") }
                if opts.contains("image") { resTypes.append("image") }
                if opts.contains("stylesheet") { resTypes.append("style-sheet") }
                if opts.contains("subdocument") { resTypes.append("document") }
                if opts.contains("xmlhttprequest") { resTypes.append("raw") }
                if !resTypes.isEmpty { trigger["resource-type"] = resTypes }
            }
            if !unlessDomains.isEmpty { trigger["unless-domain"] = unlessDomains }
            return ["trigger": trigger, "action": ["type": "block"]]
        }

        return nil
    }

    // MARK: - Remote Filter List Updates (Persisted to Disk + ETag)

    func updateRemoteFilterLists() async {
        try? FileManager.default.createDirectory(at: listsDir, withIntermediateDirectories: true)
        for idx in filterLists.indices {
            let urlStr = filterLists[idx].urlString
            guard urlStr.hasPrefix("https://"), let url = URL(string: urlStr) else { continue }
            var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
            let etagKey = "com.nvirya.browser.filter.etag.\(filterLists[idx].id.uuidString)"
            if let etag = UserDefaults.standard.string(forKey: etagKey) {
                req.setValue(etag, forHTTPHeaderField: "If-None-Match")
            }
            do {
                let (data, resp) = try await URLSession.shared.data(for: req)
                guard let http = resp as? HTTPURLResponse else { continue }
                if http.statusCode == 304 { continue }
                guard (200..<300).contains(http.statusCode),
                      let text = String(data: data, encoding: .utf8) else { continue }

                let usable = text.components(separatedBy: .newlines).filter { l in
                    let t = l.trimmingCharacters(in: .whitespaces)
                    return t.hasPrefix("||") || t.hasPrefix("@@||") || t.contains("##")
                }
                let trimmed = usable.prefix(maxRulesPerList).joined(separator: "\n")
                try trimmed.write(to: cachedFileURL(for: filterLists[idx]), atomically: true, encoding: .utf8)
                filterLists[idx].rawRules = trimmed
                filterLists[idx].ruleCount = min(usable.count, maxRulesPerList)
                filterLists[idx].lastUpdated = Date()
                if let etag = http.value(forHTTPHeaderField: "ETag") {
                    UserDefaults.standard.set(etag, forKey: etagKey)
                }
            } catch {
                appendLog(host: url.host ?? "filter", target: filterLists[idx].name, action: .allowed, reason: "Update failed")
            }
        }
        saveFilterListsMeta()
        await compileRules()
    }

    // MARK: - Tracking Parameter Removal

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
            persistStats()
            appendLog(host: url.host ?? "", target: "Removed \(removed) param(s)", action: .cleaned, reason: "Tracking Cleaner")
            return (clean, removed)
        }
        return (url, 0)
    }

    // MARK: - Safe Browsing & Navigation Heuristics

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

    static let trustedPortalSuffixes: [String] = [
        "google.com", "google.com.vn", "bing.com", "duckduckgo.com", "youtube.com", "youtu.be",
        "github.com", "wikipedia.org", "reddit.com", "apple.com", "nvirya.com",
        "facebook.com", "x.com", "twitter.com", "instagram.com", "tiktok.com",
        "zalo.me", "telegram.org", "t.me", "discord.com"
    ]

    static let suspiciousPopupTLDs: Set<String> = [
        "xyz", "top", "click", "cfd", "icu", "buzz", "sbs", "cyou", "monster",
        "rest", "bar", "cam", "loan", "win", "bid", "work", "gq", "ml", "cf", "ga", "tk"
    ]

    static let suspiciousPopupPathTokens: [String] = [
        "/afu.php", "/popunder", "/popup", "/adclick", "/click.php", "/go.php",
        "/redirect?", "zoneid=", "clickid=", "subid=", "bannerid=", "popads", "exoclick"
    ]

    func isTrustedPortalHost(_ host: String) -> Bool {
        let h = host.lowercased()
        guard !h.isEmpty else { return false }
        return Self.trustedPortalSuffixes.contains { h == $0 || h.hasSuffix(".\($0)") }
    }

    func shouldBlockNavigationURL(_ url: URL, currentHost: String) -> Bool {
        let scheme = (url.scheme ?? "").lowercased()
        guard scheme == "http" || scheme == "https" else { return false }
        let host = (url.host ?? "").lowercased()
        let cur = currentHost.lowercased()
        guard !host.isEmpty, host != cur, !host.hasSuffix(".\(cur)"), !cur.hasSuffix(".\(host)") else { return false }
        for blocked in Self.builtInBlockedDomains where host == blocked || host.hasSuffix(".\(blocked)") {
            blockedNetworkCount += 1
            blockedTrackerCount += 1
            persistStats()
            appendLog(host: currentHost, target: host, action: .blocked, reason: "Core Network Rule")
            return true
        }
        let full = url.absoluteString.lowercased()
        for token in Self.suspiciousPopupPathTokens where full.contains(token) {
            blockedPopupCount += 1
            persistStats()
            appendLog(host: currentHost, target: host, action: .blocked, reason: "Popup/Redirect Pattern")
            return true
        }
        if let tld = host.split(separator: ".").last.map(String.init),
           Self.suspiciousPopupTLDs.contains(tld),
           !isTrustedPortalHost(cur) {
            blockedPopupCount += 1
            persistStats()
            appendLog(host: currentHost, target: host, action: .blocked, reason: "High-Risk TLD (.\(tld))")
            return true
        }
        return false
    }

    // MARK: - Logging

    func appendLog(host: String, target: String, action: FilteringLogEntry.ActionKind, reason: String) {
        let entry = FilteringLogEntry(timestamp: Date(), host: host, target: target, action: action, reason: reason)
        filteringLog.insert(entry, at: 0)
        if filteringLog.count > maxLogEntries {
            filteringLog.removeLast(filteringLog.count - maxLogEntries)
        }
    }

    func recordCosmeticHide(host: String, count: Int) {
        hiddenCosmeticCount += count
        persistStats()
        appendLog(host: host, target: "\(count) element(s)", action: .cosmetic, reason: "Cosmetic Filter")
    }

    func recordNetworkBlock(host: String, target: String, reason: String = "Network Filter") {
        blockedNetworkCount += 1
        blockedTrackerCount += 1
        persistStats()
        appendLog(host: host, target: target, action: .blocked, reason: reason)
    }

    func recordPopupBlock(host: String, target: String, reason: String = "Popup Guard") {
        blockedPopupCount += 1
        persistStats()
        appendLog(host: host, target: target, action: .blocked, reason: reason)
    }
}
