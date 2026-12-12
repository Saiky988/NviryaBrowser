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

    // MARK: - Clear Browsing Data

    func clearAllWebsiteData() async {
        let store = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        await store.removeData(ofTypes: types, modifiedSince: .distantPast)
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
