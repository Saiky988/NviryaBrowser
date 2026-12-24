import SwiftUI
import WebKit

/// Chrome-style Account Sheet for Nvism:
/// - Displays Google avatar (synced via shared WKWebsiteDataStore cookies) or local custom profile
/// - One-tap Sign in to Google / Manage Google Account / Refresh avatar & name
struct AccountSheetView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    @State private var isSyncing = false
    @State private var syncStatus: String? = nil
    @State private var showEditLocal = false
    @State private var editName = ""
    @State private var editEmail = ""
    @State private var fetcher = GoogleProfileFetcher()

    private var lang: AppLanguage { appState.settings.language }
    private func tr(_ key: String) -> String { L10n.t(key, lang: lang) }
    private var accent: Color { appState.settings.accent.color }

    private var isSignedIn: Bool {
        !appState.settings.accountName.isEmpty || !appState.settings.accountEmail.isEmpty || !appState.settings.accountAvatarURL.isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    // Profile Header Card
                    VStack(spacing: 12) {
                        NvismAccountAvatarView(
                            avatarURLString: appState.settings.accountAvatarURL,
                            name: appState.settings.accountName,
                            size: 76,
                            showRing: isSignedIn
                        )

                        VStack(spacing: 3) {
                            Text(appState.settings.accountName.isEmpty ? tr("account_guest") : appState.settings.accountName)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.primary)

                            Text(appState.settings.accountEmail.isEmpty ? tr("account_not_signed_in") : appState.settings.accountEmail)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }

                        if let syncStatus {
                            Text(syncStatus)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        HStack(spacing: 10) {
                            if isSignedIn {
                                Button {
                                    openInBrowser("https://myaccount.google.com/")
                                } label: {
                                    Text(tr("account_manage_google"))
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .padding(.horizontal, 16)
                                        .frame(height: 38)
                                        .background(NVColor.pill, in: Capsule())
                                }
                                .buttonStyle(NVSpringButtonStyle())
                            } else {
                                Button {
                                    openInBrowser("https://accounts.google.com/")
                                } label: {
                                    Text(tr("account_sign_in_google"))
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 20)
                                        .frame(height: 40)
                                        .background(accent, in: Capsule())
                                }
                                .buttonStyle(NVSpringButtonStyle())
                            }
                        }
                        .padding(.top, 2)
                    }
                    .padding(.vertical, 22)
                    .padding(.horizontal, 18)
                    .frame(maxWidth: .infinity)
                    .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.card, style: .continuous))
                    .padding(.horizontal, 16)

                    // Account Actions
                    VStack(spacing: 0) {
                        actionRow(
                            title: tr("account_sync_profile"),
                            icon: "arrow.triangle.2.circlepath",
                            isLoading: isSyncing
                        ) {
                            Task { await refreshFromGoogle() }
                        }
                        NVDivider().padding(.leading, 18)
                        actionRow(title: tr("account_local_edit"), icon: "person.text.rectangle") {
                            editName = appState.settings.accountName
                            editEmail = appState.settings.accountEmail
                            showEditLocal = true
                        }
                        if isSignedIn {
                            NVDivider().padding(.leading, 18)
                            actionRow(title: tr("account_sign_out"), icon: "rectangle.portrait.and.arrow.right", isDestructive: true) {
                                appState.settings.accountName = ""
                                appState.settings.accountEmail = ""
                                appState.settings.accountAvatarURL = ""
                                appState.saveState()
                                syncStatus = nil
                            }
                        }
                    }
                    .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.md, style: .continuous))
                    .padding(.horizontal, 16)

                    // Quick Browser Links
                    VStack(spacing: 0) {
                        actionRow(title: tr("settings"), icon: "gearshape") {
                            openSheet(.settings)
                        }
                        NVDivider().padding(.leading, 18)
                        actionRow(title: tr("shield_full_title"), icon: "shield.lefthalf.filled") {
                            openSheet(.adBlock)
                        }
                        NVDivider().padding(.leading, 18)
                        actionRow(title: tr("bookmarks"), icon: "star") {
                            appState.preferredLibrarySection = 0
                            openSheet(.bookmarks)
                        }
                    }
                    .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.md, style: .continuous))
                    .padding(.horizontal, 16)
                }
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .background(NVColor.canvas.ignoresSafeArea())
            .navigationTitle(tr("account_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(tr("done")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .alert(tr("account_local_edit"), isPresented: $showEditLocal) {
                TextField("Name", text: $editName)
                TextField("Email", text: $editEmail)
                Button(tr("save")) {
                    appState.settings.accountName = editName.trimmingCharacters(in: .whitespacesAndNewlines)
                    appState.settings.accountEmail = editEmail.trimmingCharacters(in: .whitespacesAndNewlines)
                    appState.saveState()
                }
                Button(tr("cancel"), role: .cancel) {}
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func actionRow(
        title: String,
        icon: String,
        isLoading: Bool = false,
        isDestructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(title)
                    .font(.system(size: 16))
                    .foregroundStyle(isDestructive ? Color.red : Color.primary)
                Spacer()
                if isLoading {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 17))
                        .foregroundStyle(isDestructive ? Color.red : Color.primary.opacity(0.8))
                        .frame(width: 24)
                }
            }
            .padding(.horizontal, 18)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isLoading)
    }

    private func openInBrowser(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        dismiss()
        if let active = appState.activeTab, !active.isPrivate {
            webManager.load(url: url, in: active.id)
        } else {
            let tab = appState.createNewTab(urlString: urlString, isPrivate: false)
            appState.isPrivateMode = false
            webManager.load(url: url, in: tab.id)
        }
    }

    private func openSheet(_ sheet: AppState.ActiveSheet) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            appState.activeSheet = sheet
        }
    }

    private func refreshFromGoogle() async {
        isSyncing = true
        syncStatus = nil
        defer { isSyncing = false }

        if let profile = await fetcher.fetchSignedInGoogleProfile() {
            if !profile.name.isEmpty { appState.settings.accountName = profile.name }
            if !profile.email.isEmpty { appState.settings.accountEmail = profile.email }
            if !profile.avatarURL.isEmpty { appState.settings.accountAvatarURL = profile.avatarURL }
            appState.saveState()
            syncStatus = profile.email.isEmpty ? "Synced" : profile.email
            HapticsManager.shared.success()
        } else {
            syncStatus = tr("account_not_signed_in")
        }
    }
}

// MARK: - Reusable Prism-Ringed Account Avatar

struct NvismAccountAvatarView: View {
    let avatarURLString: String
    let name: String
    var size: CGFloat = 34
    var showRing: Bool = false

    private var initial: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.first.map { String($0).uppercased() } ?? ""
    }

    var body: some View {
        ZStack {
            if let url = URL(string: avatarURLString), avatarURLString.hasPrefix("https://") {
                AsyncImage(url: url) { phase in
                    if let img = phase.image {
                        img.resizable().scaledToFill()
                    } else {
                        fallbackCircle
                    }
                }
                .frame(width: size, height: size)
                .clipShape(Circle())
            } else {
                fallbackCircle
                    .frame(width: size, height: size)
            }
        }
        .padding(showRing ? 2.5 : 0)
        .overlay {
            if showRing {
                Circle()
                    .strokeBorder(
                        AngularGradient(
                            colors: [
                                Color(red: 0.02, green: 0.72, blue: 0.95),
                                Color(red: 0.10, green: 0.45, blue: 0.91),
                                Color(red: 0.55, green: 0.36, blue: 0.96),
                                Color(red: 0.96, green: 0.42, blue: 0.42),
                                Color(red: 0.02, green: 0.72, blue: 0.95)
                            ],
                            center: .center
                        ),
                        lineWidth: 2
                    )
            }
        }
    }

    @ViewBuilder
    private var fallbackCircle: some View {
        if !initial.isEmpty {
            Circle()
                .fill(NVColor.chromeBlue)
                .overlay {
                    Text(initial)
                        .font(.system(size: size * 0.44, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }
        } else {
            Circle()
                .fill(NVColor.pill)
                .overlay {
                    Image(systemName: "person.fill")
                        .font(.system(size: size * 0.46, weight: .regular))
                        .foregroundStyle(.secondary)
                }
        }
    }
}

// MARK: - Lightweight Shared-Cookie Google Profile Reader

@MainActor
private final class GoogleProfileFetcher: NSObject, WKNavigationDelegate {
    struct Profile {
        let name: String
        let email: String
        let avatarURL: String
    }

    private var webView: WKWebView?
    private var continuation: CheckedContinuation<Profile?, Never>?
    private var timeoutTask: Task<Void, Never>?

    func fetchSignedInGoogleProfile() async -> Profile? {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: config)
        wv.navigationDelegate = self
        self.webView = wv

        return await withCheckedContinuation { cont in
            self.continuation = cont
            if let url = URL(string: "https://myaccount.google.com/?hl=en") {
                wv.load(URLRequest(url: url))
            } else {
                finish(with: nil)
                return
            }
            timeoutTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                await MainActor.run { self?.finish(with: nil) }
            }
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let currentHost = webView.url?.host?.lowercased(),
              currentHost.contains("myaccount.google.com") else {
            finish(with: nil)
            return
        }
        let js = #"""
        (function() {
            var avatar = '';
            var imgs = document.querySelectorAll('img[src*="googleusercontent.com"]');
            for (var i = 0; i < imgs.length; i++) {
                var s = imgs[i].src || '';
                if (s.indexOf('/a/') !== -1 || s.indexOf('photo.jpg') !== -1 || imgs[i].width >= 40) {
                    avatar = s.replace(/=s\d+-c/, '=s256-c');
                    break;
                }
            }
            var body = document.body ? (document.body.innerText || '') : '';
            var emailMatch = body.match(/[a-zA-Z0-9._%+-]+@gmail\.com|[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}/);
            var email = emailMatch ? emailMatch[0] : '';
            var name = '';
            var welcome = document.querySelector('h1');
            if (welcome && welcome.innerText) {
                var t = welcome.innerText.replace(/^Welcome,?\s*/i, '').trim();
                if (t.length > 0 && t.length < 60 && t.toLowerCase() !== 'google account') name = t;
            }
            return { name: name, email: email, avatar: avatar };
        })();
        """#
        webView.evaluateJavaScript(js) { [weak self] result, _ in
            guard let dict = result as? [String: String] else {
                self?.finish(with: nil)
                return
            }
            let name = dict["name"] ?? ""
            let email = dict["email"] ?? ""
            let avatar = dict["avatar"] ?? ""
            if name.isEmpty && email.isEmpty && avatar.isEmpty {
                self?.finish(with: nil)
            } else {
                self?.finish(with: Profile(name: name, email: email, avatarURL: avatar))
            }
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish(with: nil)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finish(with: nil)
    }

    private func finish(with profile: Profile?) {
        timeoutTask?.cancel()
        timeoutTask = nil
        webView?.stopLoading()
        webView?.navigationDelegate = nil
        webView = nil
        if let cont = continuation {
            continuation = nil
            cont.resume(returning: profile)
        }
    }
}
