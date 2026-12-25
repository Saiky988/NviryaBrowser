import Foundation
import CryptoKit

/// Manages signed OTA updates of `Nvirya AdGuard Lite` from `https://adblock.nvirya.com`.
/// Every remote payload is checked against:
/// 1. `minAppVersion` compatibility
/// 2. `// ==UserScript==` header sanity
/// 3. SHA-256 checksum
/// 4. Ed25519 signature (`CryptoKit`) using the pinned raw 32-byte public key
/// Always falls back safely to the bundled copy in `Bundle.main` if unavailable or invalid.
@MainActor
final class AdGuardScriptUpdater: ObservableObject {
    enum SourceKind: String {
        case ota
        case bundle
    }

    struct Manifest: Codable, Equatable {
        let name: String
        let version: String
        let minAppVersion: String?
        let file: String?
        let path: String
        let versionedPath: String?
        let size: Int
        let sha256: String
        let signature: String
        let publicKeyAlgorithm: String?
        let changelog: String?
        let updatedAt: String?
    }

    static let baseURL = URL(string: "https://adblock.nvirya.com")!
    static let manifestURL = URL(string: "https://adblock.nvirya.com/adguard/manifest.json")!
    /// Raw 32-byte Ed25519 public key (Base64) generated on `nvirya-adblock-server`.
    static let pinnedPublicKeyRawBase64 = "MHMZSdNp2yYGxj05TRLGH14xCjfnKcR+axkpHGN+SPg="
    private static let minAutoCheckInterval: TimeInterval = 6 * 60 * 60

    @Published private(set) var activeVersion: String = "2.2.0"
    @Published private(set) var sourceKind: SourceKind = .bundle
    @Published private(set) var isUpdating: Bool = false
    @Published private(set) var lastCheckedAt: Date?
    @Published private(set) var lastUpdatedAt: Date?
    @Published private(set) var lastError: String?
    @Published private(set) var lastChangelog: String = ""
    @Published private(set) var isVerifiedSignature: Bool = true
    @Published private(set) var hasPreviousBackup: Bool = false

    private let fm = FileManager.default
    private let defaults = UserDefaults.standard
    private let metaKey = "com.nvirya.browser.adguard.ota.meta.v1"

    private var storageDirectory: URL {
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("NviryaAdBlock", isDirectory: true)
    }

    private var activeScriptURL: URL {
        storageDirectory.appendingPathComponent("nvirya_adguard_lite.user.js")
    }

    private var previousScriptURL: URL {
        storageDirectory.appendingPathComponent("nvirya_adguard_lite.prev.js")
    }

    private var cachedBundleSource: String?
    private var cachedOTASource: String?

    init() {
        ensureDirectory()
        loadMetadata()
        hasPreviousBackup = fm.fileExists(atPath: previousScriptURL.path)
        refreshActiveVersionState()
    }

    private func ensureDirectory() {
        try? fm.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
    }

    // MARK: - Public Source Access

    func currentSource() -> String {
        if let ota = cachedOTASource, !ota.isEmpty {
            return ota
        }
        if fm.fileExists(atPath: activeScriptURL.path),
           let txt = try? String(contentsOf: activeScriptURL, encoding: .utf8),
           txt.contains("// ==UserScript==") {
            cachedOTASource = txt
            sourceKind = .ota
            activeVersion = Self.parseVersion(from: txt) ?? activeVersion
            return txt
        }
        return bundledSource()
    }

    func bundledSource() -> String {
        if let cached = cachedBundleSource { return cached }
        guard let url = Bundle.main.url(forResource: "nvirya_adguard_lite", withExtension: "js"),
              let txt = try? String(contentsOf: url, encoding: .utf8) else {
            return ""
        }
        cachedBundleSource = txt
        return txt
    }

    private func refreshActiveVersionState() {
        if fm.fileExists(atPath: activeScriptURL.path),
           let txt = try? String(contentsOf: activeScriptURL, encoding: .utf8),
           txt.contains("// ==UserScript==") {
            cachedOTASource = txt
            sourceKind = .ota
            activeVersion = Self.parseVersion(from: txt) ?? activeVersion
        } else {
            cachedOTASource = nil
            sourceKind = .bundle
            activeVersion = Self.parseVersion(from: bundledSource()) ?? "2.2.0"
        }
    }

    // MARK: - OTA Check & Download

    /// Returns `true` if a newer signed version was installed and callers should re-inject scripts.
    @discardableResult
    func checkForUpdates(force: Bool = false) async -> Bool {
        guard !isUpdating else { return false }

        if !force, let last = lastCheckedAt, Date().timeIntervalSince(last) < Self.minAutoCheckInterval {
            return false
        }

        isUpdating = true
        lastError = nil
        defer {
            isUpdating = false
            lastCheckedAt = Date()
            saveMetadata()
        }

        do {
            var manifestReq = URLRequest(url: Self.manifestURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
            if let savedETag = defaults.string(forKey: metaKey + ".etag"), !force {
                manifestReq.setValue(savedETag, forHTTPHeaderField: "If-None-Match")
            }

            let (mData, mResp) = try await URLSession.shared.data(for: manifestReq)
            guard let http = mResp as? HTTPURLResponse else {
                lastError = "Invalid server response"
                return false
            }

            if http.statusCode == 304 {
                return false
            }
            guard (200..<300).contains(http.statusCode) else {
                lastError = "HTTP \(http.statusCode)"
                return false
            }

            let manifest = try JSONDecoder().decode(Manifest.self, from: mData)
            if let etag = http.value(forHTTPHeaderField: "ETag") {
                defaults.set(etag, forKey: metaKey + ".etag")
            }

            if let minApp = manifest.minAppVersion, Self.compareVersions(currentAppVersion(), minApp) < 0 {
                lastError = "Requires app v\(minApp)+"
                return false
            }

            // Skip download if local version is already equal or newer and verified
            if !force && Self.compareVersions(manifest.version, activeVersion) <= 0 {
                lastChangelog = manifest.changelog ?? lastChangelog
                return false
            }
            if force && Self.compareVersions(manifest.version, activeVersion) <= 0 && sourceKind == .ota {
                lastChangelog = manifest.changelog ?? lastChangelog
                return false
            }

            guard let scriptURL = URL(string: manifest.path, relativeTo: Self.baseURL)?.absoluteURL else {
                lastError = "Invalid script path"
                return false
            }

            var scriptReq = URLRequest(url: scriptURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
            scriptReq.setValue("NviryaBrowser/\(currentAppVersion())", forHTTPHeaderField: "User-Agent")
            let (sData, sResp) = try await URLSession.shared.data(for: scriptReq)
            guard let sHttp = sResp as? HTTPURLResponse, (200..<300).contains(sHttp.statusCode) else {
                lastError = "Failed to download script"
                return false
            }

            guard sData.count > 1024, sData.count == manifest.size else {
                lastError = "Size mismatch"
                return false
            }

            guard let scriptText = String(data: sData, encoding: .utf8),
                  scriptText.contains("// ==UserScript=="),
                  scriptText.contains("// ==/UserScript==") else {
                lastError = "Invalid userscript header"
                return false
            }

            // 1. Verify SHA-256 checksum
            let computedHash = SHA256.hash(data: sData).map { String(format: "%02x", $0) }.joined()
            guard computedHash.lowercased() == manifest.sha256.lowercased() else {
                lastError = "SHA-256 verification failed"
                return false
            }

            // 2. Verify Ed25519 signature via CryptoKit
            guard verifyEd25519Signature(data: sData, signatureBase64: manifest.signature) else {
                lastError = "Signature verification failed"
                return false
            }

            // 3. Backup current OTA version & atomic swap
            ensureDirectory()
            if fm.fileExists(atPath: activeScriptURL.path) {
                try? fm.removeItem(at: previousScriptURL)
                try? fm.copyItem(at: activeScriptURL, to: previousScriptURL)
                hasPreviousBackup = true
            }

            let tmpURL = storageDirectory.appendingPathComponent("download.tmp")
            try sData.write(to: tmpURL, options: .atomic)
            if fm.fileExists(atPath: activeScriptURL.path) {
                _ = try fm.replaceItemAt(activeScriptURL, withItemAt: tmpURL)
            } else {
                try fm.moveItem(at: tmpURL, to: activeScriptURL)
            }

            cachedOTASource = scriptText
            sourceKind = .ota
            activeVersion = manifest.version
            lastUpdatedAt = Date()
            lastChangelog = manifest.changelog ?? ""
            isVerifiedSignature = true
            saveMetadata()
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func rollbackToPrevious() -> Bool {
        guard fm.fileExists(atPath: previousScriptURL.path) else { return false }
        do {
            let tmp = storageDirectory.appendingPathComponent("rollback.tmp")
            if fm.fileExists(atPath: tmp.path) { try fm.removeItem(at: tmp) }
            try fm.copyItem(at: previousScriptURL, to: tmp)
            if fm.fileExists(atPath: activeScriptURL.path) {
                _ = try fm.replaceItemAt(activeScriptURL, withItemAt: tmp)
            } else {
                try fm.moveItem(at: tmp, to: activeScriptURL)
            }
            cachedOTASource = nil
            refreshActiveVersionState()
            saveMetadata()
            return true
        } catch {
            return false
        }
    }

    func resetToBundled() {
        try? fm.removeItem(at: activeScriptURL)
        defaults.removeObject(forKey: metaKey + ".etag")
        cachedOTASource = nil
        lastUpdatedAt = nil
        lastError = nil
        sourceKind = .bundle
        activeVersion = Self.parseVersion(from: bundledSource()) ?? "2.2.0"
        saveMetadata()
    }

    // MARK: - Crypto & Helpers

    private func verifyEd25519Signature(data: Data, signatureBase64: String) -> Bool {
        guard let pubBytes = Data(base64Encoded: Self.pinnedPublicKeyRawBase64),
              let sigBytes = Data(base64Encoded: signatureBase64),
              let publicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: pubBytes) else {
            return false
        }
        return publicKey.isValidSignature(sigBytes, for: data)
    }

    private func currentAppVersion() -> String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.1.240"
    }

    private func saveMetadata() {
        if let lastCheckedAt {
            defaults.set(lastCheckedAt.timeIntervalSince1970, forKey: metaKey + ".checked")
        }
        if let lastUpdatedAt {
            defaults.set(lastUpdatedAt.timeIntervalSince1970, forKey: metaKey + ".updated")
        }
        defaults.set(lastChangelog, forKey: metaKey + ".changelog")
    }

    private func loadMetadata() {
        let checked = defaults.double(forKey: metaKey + ".checked")
        if checked > 0 { lastCheckedAt = Date(timeIntervalSince1970: checked) }
        let updated = defaults.double(forKey: metaKey + ".updated")
        if updated > 0 { lastUpdatedAt = Date(timeIntervalSince1970: updated) }
        lastChangelog = defaults.string(forKey: metaKey + ".changelog") ?? ""
    }

    static func parseVersion(from source: String) -> String? {
        let pattern = #"//\s*@version\s+([0-9]+(?:\.[0-9]+)*)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: source, range: NSRange(source.startIndex..., in: source)),
              let range = Range(match.range(at: 1), in: source) else {
            return nil
        }
        return String(source[range])
    }

    static func compareVersions(_ lhs: String, _ rhs: String) -> Int {
        let a = lhs.split(separator: ".").compactMap { Int($0) }
        let b = rhs.split(separator: ".").compactMap { Int($0) }
        let count = max(a.count, b.count)
        for i in 0..<count {
            let av = i < a.count ? a[i] : 0
            let bv = i < b.count ? b[i] : 0
            if av != bv { return av < bv ? -1 : 1 }
        }
        return 0
    }
}
