import SwiftUI
import WebKit

/// Chrome iOS-style Account Sheet for Nvism:
/// - Concentric, refined avatar ring (zero offset, crisp adaptive inner gap)
/// - Multi-account saved list (tap to switch active avatar/name/email)
/// - One-tap Google sign-in / profile refresh via shared WKWebsiteDataStore cookies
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
                VStack(spacing: 14) {
                    // Active Account Hero (matches Chrome iOS top header)
                    VStack(spacing: 10) {
                        NvismAccountAvatarView(
                            avatarURLString: appState.settings.accountAvatarURL,
                            name: appState.settings.accountName,
                            size: 68,
                            showRing: isSignedIn,
                            gapColor: NVColor.canvas
                        )

                        VStack(spacing: 2) {
                            Text(appState.settings.accountName.isEmpty ? tr("account_guest") : appState.settings.accountName)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.primary)

                            Text(appState.settings.accountEmail.isEmpty ? tr("account_not_signed_in") : appState.settings.accountEmail)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 16)
                        }

                        if let syncStatus {
                            Text(syncStatus)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Button {
                            openInBrowser(isSignedIn ? "https://myaccount.google.com/" : "https://accounts.google.com/")
                        } label: {
                            Text(isSignedIn ? tr("account_manage_google") : tr("account_sign_in_google"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(isSignedIn ? Color.primary : Color.white)
                                .padding(.horizontal, 18)
                                .frame(height: 38)
                                .background(isSignedIn ? NVColor.pill : accent, in: Capsule())
                        }
                        .buttonStyle(NVSpringButtonStyle())
                        .padding(.top, 2)
                    }
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)

                    // Saved Multi-Account Switcher Card (exact Chrome iOS feel)
                    if !appState.settings.savedAccounts.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(Array(appState.settings.savedAccounts.enumerated()), id: \.element.id) { idx, acc in
                                let isCurrent = acc.email.lowercased() == appState.settings.accountEmail.lowercased()
                                    && acc.name == appState.settings.accountName
                                Button {
                                    appState.settings.accountName = acc.name
                                    appState.settings.accountEmail = acc.email
                                    appState.settings.accountAvatarURL = acc.avatarURL
                                    appState.saveState()
                                    HapticsManager.shared.select()
                                } label: {
                                    HStack(spacing: 12) {
                                        NvismAccountAvatarView(
                                            avatarURLString: acc.avatarURL,
                                            name: acc.name,
                                            size: 38,
                                            showRing: isCurrent,
                                            gapColor: NVColor.card
                                        )

                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(acc.name.isEmpty ? tr("account_guest") : acc.name)
                                                .font(.system(size: 15, weight: .medium))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            if !acc.email.isEmpty {
                                                Text(acc.email)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }
                                        }
                                        Spacer()
                                        if isCurrent {
                                            Image(systemName: "checkmark")
                                                .font(.caption.weight(.bold))
                                                .foregroundStyle(accent)
                                        }
                                    }
                                    .padding(.horizontal, 16)
                                    .frame(minHeight: 58)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button(tr("account_sign_out"), systemImage: "trash", role: .destructive) {
                                        appState.settings.savedAccounts.removeAll { $0.id == acc.id }
                                        if isCurrent {
                                            appState.settings.accountName = ""
                                            appState.settings.accountEmail = ""
                                            appState.settings.accountAvatarURL = ""
                                        }
                                        appState.saveState()
                                    }
                                }

                                if idx < appState.settings.savedAccounts.count - 1 {
                                    NVDivider().padding(.leading, 66)
                                }
                            }
                        }
                        .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.md, style: .continuous))
                        .padding(.horizontal, 16)
                    }

                    // Actions Card
                    VStack(spacing: 0) {
                        actionRow(
                            title: tr("account_sync_profile"),
                            icon: "arrow.triangle.2.circlepath",
                            isLoading: isSyncing
                        ) {
                            Task { await refreshFromGoogle() }
                        }
                        NVDivider().padding(.leading, 18)
                        actionRow(title: tr("account_add_google"), icon: "person.badge.plus") {
                            openInBrowser("https://accounts.google.com/AddSession")
                        }
                        NVDivider().padding(.leading, 18)
                        actionRow(title: tr("account_local_edit"), icon: "person.text.rectangle") {
                            editName = appState.settings.accountName
                            editEmail = appState.settings.accountEmail
                            showEditLocal = true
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
                .padding(.top, 4)
                .padding(.bottom, 26)
            }
            .background(NVColor.canvas.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button(tr("account_sync_profile"), systemImage: "arrow.triangle.2.circlepath") {
                            Task { await refreshFromGoogle() }
                        }
                        if isSignedIn {
                            Button(tr("account_sign_out"), systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                                appState.settings.accountName = ""
                                appState.settings.accountEmail = ""
                                appState.settings.accountAvatarURL = ""
                                appState.saveState()
                                syncStatus = nil
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.body.weight(.semibold))
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(tr("done")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .alert(tr("account_local_edit"), isPresented: $showEditLocal) {
                TextField("Name", text: $editName)
                TextField("Email", text: $editEmail)
                Button(tr("save")) {
                    let cleanName = editName.trimmingCharacters(in: .whitespacesAndNewlines)
                    let cleanEmail = editEmail.trimmingCharacters(in: .whitespacesAndNewlines)
                    appState.settings.accountName = cleanName
                    appState.settings.accountEmail = cleanEmail
                    upsertSavedAccount(name: cleanName, email: cleanEmail, avatarURL: appState.settings.accountAvatarURL)
                    appState.saveState()
                }
                Button(tr("cancel"), role: .cancel) {}
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func upsertSavedAccount(name: String, email: String, avatarURL: String) {
        guard !name.isEmpty || !email.isEmpty else { return }
        if let idx = appState.settings.savedAccounts.firstIndex(where: {
            (!email.isEmpty && $0.email.lowercased() == email.lowercased()) || ($0.name == name && !name.isEmpty)
        }) {
            appState.settings.savedAccounts[idx].name = name
            appState.settings.savedAccounts[idx].email = email
            if !avatarURL.isEmpty {
                appState.settings.savedAccounts[idx].avatarURL = avatarURL
            }
        } else {
            appState.settings.savedAccounts.insert(
                SavedAccount(name: name, email: email, avatarURL: avatarURL),
                at: 0
            )
        }
    }

    private func actionRow(
        title: String,
        icon: String,
        isLoading: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(title)
                    .font(.system(size: 16))
                    .foregroundStyle(.primary)
                Spacer()
                if isLoading {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 17))
                        .foregroundStyle(Color.primary.opacity(0.8))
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
            upsertSavedAccount(
                name: appState.settings.accountName,
                email: appState.settings.accountEmail,
                avatarURL: appState.settings.accountAvatarURL
            )
            appState.saveState()
            syncStatus = tr("account_synced_toast")
            HapticsManager.shared.success()
            Task {
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                await MainActor.run {
                    if syncStatus == tr("account_synced_toast") {
                        withAnimation(NVSpring.snappy) { syncStatus = nil }
                    }
                }
            }
        } else {
            syncStatus = tr("account_not_signed_in")
        }
    }
}

// MARK: - Perfectly Concentric Account Avatar with Refined Ring

struct NvismAccountAvatarView: View {
    let avatarURLString: String
    let name: String
    var size: CGFloat = 34
    var showRing: Bool = false
    var gapColor: Color = NVColor.canvas

    private var initial: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.first.map { String($0).uppercased() } ?? ""
    }

    var body: some View {
        let outerSize = showRing ? size + 8 : size
        let ringWidth: CGFloat = 2.0

        ZStack {
            if showRing {
                Circle()
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color(red: 0.10, green: 0.45, blue: 0.91), // #1A73E8
                                Color(red: 0.38, green: 0.65, blue: 0.98), // #60A5FA
                                Color(red: 0.51, green: 0.55, blue: 0.97)  // #818CF8
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: ringWidth
                    )
                    .frame(width: outerSize - ringWidth, height: outerSize - ringWidth)

                // Crisp inner gap separating dark avatar from outer ring
                Circle()
                    .fill(gapColor)
                    .frame(width: size + 3, height: size + 3)
            }

            avatarContent
                .frame(width: size, height: size)
                .clipShape(Circle())
        }
        .frame(width: outerSize, height: outerSize)
    }

    @ViewBuilder
    private var avatarContent: some View {
        if let url = URL(string: avatarURLString), avatarURLString.hasPrefix("https://") {
            AsyncImage(url: url) { phase in
                if let img = phase.image {
                    img.resizable().scaledToFill()
                } else {
                    fallbackCircle
                }
            }
        } else {
            fallbackCircle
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
                        .font(.system(size: size * 0.44, weight: .regular))
                        .foregroundStyle(.secondary)
                }
        }
    }
}

// MARK: - Shared-Cookie Google Profile Reader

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
