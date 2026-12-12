import Foundation
import LocalAuthentication
import WebKit

@MainActor
final class PrivacyManager: ObservableObject {
    @Published var isPrivateBrowsingUnlocked: Bool = false
    @Published var lastDoHLookupResult: String = ""

    // MARK: - Face ID / Touch ID Lock for Private Tabs (#75)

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

    // MARK: - Clear Browsing Data (#67, #68)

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

    // MARK: - DNS over HTTPS (DoH) Resolver Lookup (#70, #122)

    func resolveDomainViaDoH(domain: String, provider: DoHProvider) async -> [String] {
        let cleanDomain = domain.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanDomain.isEmpty else { return [] }
        let base = provider == .system ? "https://cloudflare-dns.com/dns-query" : provider.endpointURL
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
}
