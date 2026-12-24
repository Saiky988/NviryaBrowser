import Foundation
import LocalAuthentication
import WebKit

@MainActor
final class PrivacyManager: ObservableObject {
    @Published var isPrivateBrowsingUnlocked: Bool = false
    @Published var lastDoHLookupResult: String = ""

    // MARK: - Face ID / Touch ID Lock for Private Tabs

    func authenticatePrivateBrowsing() async -> Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            isPrivateBrowsingUnlocked = true
            return true
        }
        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: "Unlock Private Browsing tabs in Nvirya Browser"
            )
            isPrivateBrowsingUnlocked = success
            return success
        } catch {
            isPrivateBrowsingUnlocked = false
            return false
        }
    }

    func lockPrivateBrowsing() {
        isPrivateBrowsingUnlocked = false
    }

    // MARK: - Website Data & Cache Management

    struct WebsiteDataRecordItem: Identifiable {
        let id: String
        let displayName: String
        let dataTypeLabels: [String]
        let record: WKWebsiteDataRecord
    }

    struct StorageBreakdown {
        var webCacheBytes: Int64 = 0
        var appCacheBytes: Int64 = 0
        var siteDataBytes: Int64 = 0
        var downloadsBytes: Int64 = 0
        var historyStateBytes: Int64 = 0
        var websiteCount: Int = 0

        var totalBytes: Int64 {
            webCacheBytes + appCacheBytes + siteDataBytes + downloadsBytes + historyStateBytes
        }

        var formattedTotal: String {
            ByteCountFormatter.string(fromByteCount: max(0, totalBytes), countStyle: .file)
        }

        static func format(_ bytes: Int64) -> String {
            ByteCountFormatter.string(fromByteCount: max(0, bytes), countStyle: .file)
        }
    }

    func fetchWebsiteDataRecords() async -> [WebsiteDataRecordItem] {
        let store = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        let records = await store.dataRecords(ofTypes: types)
        return records
            .filter { !$0.displayName.isEmpty }
            .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
            .map { rec in
                WebsiteDataRecordItem(
                    id: rec.displayName,
                    displayName: rec.displayName,
                    dataTypeLabels: Self.humanReadableDataTypes(rec.dataTypes),
                    record: rec
                )
            }
    }

    func computeStorageBreakdown() async -> StorageBreakdown {
        let records = await fetchWebsiteDataRecords()
        let urlCacheBytes = Int64(URLCache.shared.currentDiskUsage)
        let fm = FileManager.default
        let cachesURL = fm.urls(for: .cachesDirectory, in: .userDomainMask).first
        let libraryURL = fm.urls(for: .libraryDirectory, in: .userDomainMask).first
        let docsURL = fm.urls(for: .documentDirectory, in: .userDomainMask).first

        var webkitSubCacheBytes: Int64 = 0
        var appOnlyCacheBytes: Int64 = 0
        if let cachesURL,
           let items = try? fm.contentsOfDirectory(at: cachesURL, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey], options: []) {
            for item in items {
                let lower = item.lastPathComponent.lowercased()
                let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                let sz: Int64 = isDir
                    ? Self.directorySize(at: item)
                    : Int64((try? item.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
                if lower.contains("webkit") || lower.contains("urlcache") || lower.contains("fscacheddata") || lower.contains("nsurlsession") {
                    webkitSubCacheBytes += sz
                } else {
                    appOnlyCacheBytes += sz
                }
            }
        }
        let tempDirBytes = Self.directorySize(at: fm.temporaryDirectory)
        let webkitRoot = libraryURL?.appendingPathComponent("WebKit")
        let webkitWebsiteData = webkitRoot.map { Self.directorySize(at: $0.appendingPathComponent("WebsiteData")) } ?? 0
        let webkitTotal = webkitRoot.map { Self.directorySize(at: $0) } ?? 0
        let cookiesSize = libraryURL.map { Self.directorySize(at: $0.appendingPathComponent("Cookies")) } ?? 0
        let downloadsSize = docsURL.map { Self.directorySize(at: $0.appendingPathComponent("Downloads")) } ?? 0
        let prefsSize = libraryURL.map { Self.directorySize(at: $0.appendingPathComponent("Preferences")) } ?? 0

        let webCache = max(urlCacheBytes, webkitSubCacheBytes) + max(0, webkitTotal - webkitWebsiteData)
        let siteData = webkitWebsiteData + cookiesSize
        let appCache = appOnlyCacheBytes + tempDirBytes

        return StorageBreakdown(
            webCacheBytes: webCache,
            appCacheBytes: appCache,
            siteDataBytes: siteData,
            downloadsBytes: downloadsSize,
            historyStateBytes: prefsSize,
            websiteCount: records.count
        )
    }

    func applyCacheLimits(limitMB: Int) {
        let memoryCap = 12 * 1024 * 1024 // 12 MB RAM cap
        let effectiveDiskMB = limitMB > 0 ? min(limitMB, 250) : 250
        let diskCap = max(20, effectiveDiskMB / 2) * 1024 * 1024
        URLCache.shared = URLCache(memoryCapacity: memoryCap, diskCapacity: diskCap, directory: nil)
    }

    @discardableResult
    func autoTrimCacheIfNeeded(limitMB: Int) async -> Int64 {
        guard limitMB > 0 else { return 0 }
        let limitBytes = Int64(limitMB) * 1024 * 1024
        let current = await computeStorageBreakdown()
        let cacheTotal = current.webCacheBytes + current.appCacheBytes
        guard cacheTotal > limitBytes else { return 0 }
        await clearCacheOnly()
        await clearAppCacheOnly()
        let after = await computeStorageBreakdown()
        return max(0, cacheTotal - (after.webCacheBytes + after.appCacheBytes))
    }

    func clearCache(modifiedSince date: Date) async {
        let store = WKWebsiteDataStore.default()
        let cacheTypes: Set<String> = [
            WKWebsiteDataTypeDiskCache,
            WKWebsiteDataTypeMemoryCache,
            WKWebsiteDataTypeOfflineWebApplicationCache,
            WKWebsiteDataTypeFetchCache
        ]
        await store.removeData(ofTypes: cacheTypes, modifiedSince: date)
        if date <= Date.distantPast.addingTimeInterval(60) {
            URLCache.shared.removeAllCachedResponses()
        }
        HapticsManager.shared.success()
    }

    func clearCacheOnly() async {
        let store = WKWebsiteDataStore.default()
        let cacheTypes: Set<String> = [
            WKWebsiteDataTypeDiskCache,
            WKWebsiteDataTypeMemoryCache,
            WKWebsiteDataTypeOfflineWebApplicationCache,
            WKWebsiteDataTypeFetchCache
        ]
        await store.removeData(ofTypes: cacheTypes, modifiedSince: .distantPast)
        URLCache.shared.removeAllCachedResponses()
        HapticsManager.shared.success()
    }

    func clearAppCacheOnly() async {
        let fm = FileManager.default
        if let cachesURL = fm.urls(for: .cachesDirectory, in: .userDomainMask).first,
           let items = try? fm.contentsOfDirectory(at: cachesURL, includingPropertiesForKeys: nil, options: []) {
            for item in items {
                let lower = item.lastPathComponent.lowercased()
                if !(lower.contains("webkit") || lower.contains("urlcache") || lower.contains("fscacheddata") || lower.contains("nsurlsession")) {
                    try? fm.removeItem(at: item)
                }
            }
        }
        if let tempItems = try? fm.contentsOfDirectory(at: fm.temporaryDirectory, includingPropertiesForKeys: nil, options: []) {
            for item in tempItems {
                try? fm.removeItem(at: item)
            }
        }
        HapticsManager.shared.success()
    }

    func clearCookiesOnly() async {
        let store = WKWebsiteDataStore.default()
        let cookieTypes: Set<String> = [
            WKWebsiteDataTypeCookies,
            WKWebsiteDataTypeSessionStorage
        ]
        await store.removeData(ofTypes: cookieTypes, modifiedSince: .distantPast)
        HapticsManager.shared.success()
    }

    func clearSiteStorageOnly() async {
        let store = WKWebsiteDataStore.default()
        let storageTypes: Set<String> = [
            WKWebsiteDataTypeLocalStorage,
            WKWebsiteDataTypeIndexedDBDatabases,
            WKWebsiteDataTypeWebSQLDatabases,
            WKWebsiteDataTypeServiceWorkerRegistrations
        ]
        await store.removeData(ofTypes: storageTypes, modifiedSince: .distantPast)
        HapticsManager.shared.success()
    }

    func deleteWebsiteDataRecord(_ item: WebsiteDataRecordItem) async {
        let store = WKWebsiteDataStore.default()
        await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), for: [item.record])
        HapticsManager.shared.tap()
    }

    private static func humanReadableDataTypes(_ types: Set<String>) -> [String] {
        var labels: [String] = []
        if types.contains(WKWebsiteDataTypeDiskCache) || types.contains(WKWebsiteDataTypeMemoryCache) || types.contains(WKWebsiteDataTypeFetchCache) {
            labels.append("Cache")
        }
        if types.contains(WKWebsiteDataTypeCookies) {
            labels.append("Cookies")
        }
        if types.contains(WKWebsiteDataTypeLocalStorage) || types.contains(WKWebsiteDataTypeSessionStorage) {
            labels.append("Storage")
        }
        if types.contains(WKWebsiteDataTypeIndexedDBDatabases) || types.contains(WKWebsiteDataTypeWebSQLDatabases) {
            labels.append("DB")
        }
        if types.contains(WKWebsiteDataTypeServiceWorkerRegistrations) {
            labels.append("SW")
        }
        return labels.isEmpty ? ["Data"] : labels
    }

    private static func directorySize(at url: URL) -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
               values.isRegularFile == true,
               let size = values.fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    // MARK: - Clear Browsing Data

    func clearAllWebsiteData() async {
        let store = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        await store.removeData(ofTypes: types, modifiedSince: .distantPast)
        URLCache.shared.removeAllCachedResponses()
        HapticsManager.shared.success()
    }

    func clearWebsiteData(forDomain domain: String) async {
        let store = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        let records = await store.dataRecords(ofTypes: types)
        let matching = records.filter { $0.displayName.lowercased().contains(domain.lowercased()) }
        if !matching.isEmpty {
            await store.removeData(ofTypes: types, for: matching)
            HapticsManager.shared.success()
        }
    }

    func fetchStoredCookies(forHost host: String) async -> [HTTPCookie] {
        let cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        if host.isEmpty { return cookies }
        return cookies.filter { cookie in
            host.lowercased().hasSuffix(cookie.domain.trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased())
        }
    }

    func deleteCookie(_ cookie: HTTPCookie) async {
        await WKWebsiteDataStore.default().httpCookieStore.deleteCookie(cookie)
    }

    // MARK: - DNS over HTTPS (DoH) Resolver — Supports BOTH JSON and RFC 8484 Wire Format (Quad9 & AdGuard!)

    func resolveDomainViaDoH(domain: String, provider: DoHProvider) async -> [String] {
        let cleanDomain = domain.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanDomain.isEmpty else { return [] }

        // Quad9 & AdGuard DNS require RFC 8484 binary DNS wire format (application/dns-message)
        if provider == .quad9 || provider == .adguard {
            let ips = await resolveViaRFC8484WireFormat(domain: cleanDomain, endpoint: provider.endpointURL)
            if !ips.isEmpty {
                lastDoHLookupResult = ips.joined(separator: ", ")
                return ips
            }
        }

        // JSON DoH (Cloudflare, Google, or fallback)
        let base = (provider == .system || provider == .quad9 || provider == .adguard)
            ? "https://cloudflare-dns.com/dns-query"
            : provider.endpointURL
        guard var comps = URLComponents(string: base) else { return [] }
        comps.queryItems = [
            URLQueryItem(name: "name", value: cleanDomain),
            URLQueryItem(name: "type", value: "A")
        ]
        guard let url = comps.url else { return [] }
        var req = URLRequest(url: url)
        req.setValue("application/dns-json", forHTTPHeaderField: "Accept")
        req.timeoutInterval = 8

        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let answers = json["Answer"] as? [[String: Any]] {
                let ips = answers.compactMap { $0["data"] as? String }
                lastDoHLookupResult = ips.joined(separator: ", ")
                return ips
            }
        } catch {
            lastDoHLookupResult = "Lookup unavailable"
        }
        return []
    }

    private func resolveViaRFC8484WireFormat(domain: String, endpoint: String) async -> [String] {
        guard let url = URL(string: endpoint),
              let queryPacket = buildDNSAQueryPacket(domain: domain) else { return [] }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.httpBody = queryPacket
        req.setValue("application/dns-message", forHTTPHeaderField: "Content-Type")
        req.setValue("application/dns-message", forHTTPHeaderField: "Accept")
        req.timeoutInterval = 8

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else { return [] }
            return parseDNSAResponsePacket(data)
        } catch {
            return []
        }
    }

    private func buildDNSAQueryPacket(domain: String) -> Data? {
        var data = Data()
        // Header: ID (0x1234), Flags (0x0100 standard query RD=1), QDCOUNT=1, AN=0, NS=0, AR=0
        data.append(contentsOf: [0x12, 0x34, 0x01, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00])
        for label in domain.split(separator: ".") {
            let bytes = Array(label.utf8)
            guard !bytes.isEmpty, bytes.count <= 63 else { return nil }
            data.append(UInt8(bytes.count))
            data.append(contentsOf: bytes)
        }
        data.append(0x00) // Root terminator
        data.append(contentsOf: [0x00, 0x01]) // QTYPE = A (1)
        data.append(contentsOf: [0x00, 0x01]) // QCLASS = IN (1)
        return data
    }

    private func parseDNSAResponsePacket(_ data: Data) -> [String] {
        let bytes = [UInt8](data)
        guard bytes.count >= 12 else { return [] }
        let qdCount = Int(bytes[4]) << 8 | Int(bytes[5])
        let anCount = Int(bytes[6]) << 8 | Int(bytes[7])
        var idx = 12

        // Skip Question section
        for _ in 0..<qdCount {
            while idx < bytes.count {
                let len = Int(bytes[idx])
                if len == 0 { idx += 1; break }
                if (len & 0xC0) == 0xC0 { idx += 2; break }
                idx += 1 + len
            }
            idx += 4 // QTYPE + QCLASS
        }

        // Parse Answer section for Type A (IPv4)
        var results: [String] = []
        for _ in 0..<anCount {
            guard idx < bytes.count else { break }
            if (bytes[idx] & 0xC0) == 0xC0 {
                idx += 2
            } else {
                while idx < bytes.count {
                    let len = Int(bytes[idx])
                    if len == 0 { idx += 1; break }
                    idx += 1 + len
                }
            }
            guard idx + 10 <= bytes.count else { break }
            let rType = Int(bytes[idx]) << 8 | Int(bytes[idx + 1])
            let rdLength = Int(bytes[idx + 8]) << 8 | Int(bytes[idx + 9])
            idx += 10
            guard idx + rdLength <= bytes.count else { break }
            if rType == 1 && rdLength == 4 {
                results.append("\(bytes[idx]).\(bytes[idx + 1]).\(bytes[idx + 2]).\(bytes[idx + 3])")
            }
            idx += rdLength
        }
        return results
    }
}
