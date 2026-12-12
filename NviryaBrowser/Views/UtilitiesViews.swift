import SwiftUI
import WebKit

// MARK: - Website Inspector (#61, #62, #122)

struct WebsiteInspectorView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    @State private var resolvedIPs: [String] = []
    @State private var cookieCount: Int = 0
    @State private var isLoadingIP: Bool = false

    private var host: String { appState.activeTab?.host ?? "" }

    var body: some View {
        NavigationStack {
            List {
                Section("Connection & TLS") {
                    LabeledContent("Domain", value: host.isEmpty ? "Start Page" : host)
                    LabeledContent("Status", value: webManager.currentTLS.statusText)
                    LabeledContent("Protocol", value: webManager.currentTLS.protocolVersion)
                    LabeledContent("Certificate", value: webManager.currentTLS.issuerSummary)
                }

                Section("DNS over HTTPS IP Lookup") {
                    if isLoadingIP {
                        ProgressView("Querying \(appState.settings.dohProvider.rawValue)...")
                    } else if resolvedIPs.isEmpty {
                        Text("No A records returned").foregroundStyle(.secondary)
                    } else {
                        ForEach(resolvedIPs, id: \.self) { ip in
                            Text(ip).font(.subheadline.monospaced())
                        }
                    }
                }

                Section("Activity Summary") {
                    LabeledContent("Cookies Stored", value: "\(cookieCount)")
                    LabeledContent("JS-Observed Requests", value: "\(webManager.networkLogs.count)")
                    LabeledContent("Ads / Trackers Blocked", value: "\(appState.adBlock.blockedNetworkCount + appState.adBlock.hiddenCosmeticCount)")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Website Inspector")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
            .task {
                guard !host.isEmpty else { return }
                isLoadingIP = true
                resolvedIPs = await appState.privacy.resolveDomainViaDoH(domain: host, provider: appState.settings.dohProvider)
                cookieCount = await appState.privacy.fetchStoredCookies(forHost: host).count
                isLoadingIP = false
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Clipboard Helper (#123)

struct ClipboardHelperView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if appState.clipboardHistory.isEmpty {
                    ContentUnavailableView("Clipboard History Empty", systemImage: "doc.on.clipboard", description: Text("Links and text copied inside Nvirya Browser appear here without background clipboard snooping."))
                } else {
                    ForEach(appState.clipboardHistory) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.text).font(.subheadline).lineLimit(3)
                            HStack {
                                if !item.sourceHost.isEmpty {
                                    Text(item.sourceHost).font(.caption2).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Copy") {
                                    UIPasteboard.general.string = item.text
                                    appState.showToast("Copied")
                                }
                                .font(.caption.weight(.semibold))
                                if let url = URL(string: item.text), item.text.hasPrefix("http"), let tabID = appState.activeTabID {
                                    Button("Open") {
                                        webManager.load(url: url, in: tabID)
                                        dismiss()
                                    }
                                    .font(.caption.weight(.semibold))
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .onDelete { offsets in
                        appState.clipboardHistory.remove(atOffsets: offsets)
                        appState.saveState()
                    }
                }
            }
            .navigationTitle("Clipboard Helper")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !appState.clipboardHistory.isEmpty {
                        Button("Clear", role: .destructive) {
                            appState.clipboardHistory.removeAll()
                            appState.saveState()
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Website Notes (#130)

struct SiteNotesView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var noteText: String = ""
    private var currentHost: String { appState.activeTab?.host ?? "" }

    var body: some View {
        NavigationStack {
            List {
                if !currentHost.isEmpty {
                    Section("Note for \(currentHost)") {
                        TextEditor(text: $noteText)
                            .frame(minHeight: 110)
                        Button("Save Note") {
                            let clean = noteText.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !clean.isEmpty else { return }
                            if let idx = appState.siteNotes.firstIndex(where: { $0.domain == currentHost }) {
                                appState.siteNotes[idx].content = clean
                                appState.siteNotes[idx].updatedAt = Date()
                            } else {
                                appState.siteNotes.insert(
                                    SiteNote(domain: currentHost, urlString: appState.activeTab?.urlString ?? "", content: clean),
                                    at: 0
                                )
                            }
                            appState.saveState()
                            appState.showToast("Note saved")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }

                Section("All Site Notes (\(appState.siteNotes.count))") {
                    ForEach(appState.siteNotes) { note in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(note.domain).font(.caption.bold()).foregroundStyle(appState.settings.accent.color)
                            Text(note.content).font(.subheadline)
                            Text(note.updatedAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { offsets in
                        appState.siteNotes.remove(atOffsets: offsets)
                        appState.saveState()
                    }
                }
            }
            .navigationTitle("Site Notes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
            .onAppear {
                if let existing = appState.siteNotes.first(where: { $0.domain == currentHost }) {
                    noteText = existing.content
                }
            }
        }
    }
}

// MARK: - Site Profiles & Permissions (#63–#65, #131)

struct SiteProfilesView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var domainInput: String = ""
    @State private var profile = SiteProfile(domain: "")

    var body: some View {
        NavigationStack {
            Form {
                Section("Domain") {
                    TextField("example.com", text: $domainInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section("Behavior") {
                    Toggle("AdBlock Enabled", isOn: $profile.adBlockEnabled)
                    Toggle("JavaScript Enabled", isOn: $profile.javaScriptEnabled)
                    Picker("Device Preset", selection: $profile.devicePreset) {
                        ForEach(DevicePreset.allCases) { preset in
                            Text(preset.rawValue).tag(preset)
                        }
                    }
                }

                Section("Permissions") {
                    Picker("Camera", selection: $profile.permissions.camera) {
                        ForEach(SitePermission.PermissionChoice.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Microphone", selection: $profile.permissions.microphone) {
                        ForEach(SitePermission.PermissionChoice.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Location", selection: $profile.permissions.location) {
                        ForEach(SitePermission.PermissionChoice.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                }

                Section {
                    Button("Save Site Profile") {
                        let d = domainInput.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        guard !d.isEmpty else { return }
                        profile.domain = d
                        appState.upsertProfile(profile)
                        appState.showToast("Saved profile for \(d)")
                    }
                }

                if !appState.siteProfiles.isEmpty {
                    Section("Saved Profiles") {
                        ForEach(appState.siteProfiles) { saved in
                            Button {
                                domainInput = saved.domain
                                profile = saved
                            } label: {
                                HStack {
                                    Text(saved.domain).foregroundStyle(.primary)
                                    Spacer()
                                    Text(saved.devicePreset.rawValue).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .onDelete { offsets in
                            appState.siteProfiles.remove(atOffsets: offsets)
                            appState.saveState()
                        }
                    }
                }
            }
            .navigationTitle("Site Profiles")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
            .onAppear {
                let host = appState.activeTab?.host ?? ""
                if !host.isEmpty {
                    domainInput = host
                    profile = appState.profile(forDomain: host)
                }
            }
        }
    }
}

// MARK: - Userscript Manager (#120)

struct UserscriptManagerView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var showAddSheet: Bool = false
    @State private var name: String = ""
    @State private var matchPattern: String = "*"
    @State private var code: String = "// Custom userscript\nconsole.log('Nvirya userscript active');"
    @State private var atStart: Bool = false

    var body: some View {
        NavigationStack {
            List {
                if appState.userscripts.isEmpty {
                    ContentUnavailableView("No Userscripts", systemImage: "scroll", description: Text("Tap + to add a custom userscript injected automatically into pages."))
                } else {
                    ForEach($appState.userscripts) { $script in
                        Toggle(isOn: $script.isEnabled) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(script.name).font(.subheadline.weight(.semibold))
                                Text("Match: \(script.matchPattern) · \(script.runAtDocumentStart ? "document-start" : "document-end")")
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        .onChange(of: script.isEnabled) { _, _ in appState.saveState() }
                    }
                    .onDelete { offsets in
                        appState.userscripts.remove(atOffsets: offsets)
                        appState.saveState()
                    }
                }
            }
            .navigationTitle("Userscripts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showAddSheet = true } label: { Image(systemName: "plus") }
                }
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
            .sheet(isPresented: $showAddSheet) {
                NavigationStack {
                    Form {
                        TextField("Script Name", text: $name)
                        TextField("Match Pattern (* or domain)", text: $matchPattern)
                            .textInputAutocapitalization(.never)
                        Toggle("Run at document-start", isOn: $atStart)
                        Section("JavaScript Code") {
                            TextEditor(text: $code)
                                .font(.caption.monospaced())
                                .frame(minHeight: 160)
                        }
                    }
                    .navigationTitle("New Userscript")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) { Button("Cancel") { showAddSheet = false } }
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Save") {
                                guard !name.isEmpty else { return }
                                appState.userscripts.append(UserscriptItem(name: name, matchPattern: matchPattern, code: code, runAtDocumentStart: atStart))
                                appState.saveState()
                                name = ""
                                showAddSheet = false
                            }
                            .fontWeight(.semibold)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Media Control Panel & Image Gallery (#96–#100)

struct MediaControlPanelView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Detected Videos & Audio (\(webManager.detectedMedia.count))") {
                    if webManager.detectedMedia.isEmpty {
                        Text("No active <video> or <audio> elements detected on this page.")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        ForEach(webManager.detectedMedia) { item in
                            VStack(alignment: .leading, spacing: 8) {
                                Text("\(item.tag.uppercased()) #\(item.index + 1)")
                                    .font(.caption.bold())
                                if !item.src.isEmpty {
                                    Text(item.src).font(.caption2.monospaced()).foregroundStyle(.secondary).lineLimit(1)
                                }
                                HStack(spacing: 12) {
                                    Button(item.paused ? "Play" : "Pause", systemImage: item.paused ? "play.fill" : "pause.fill") {
                                        webManager.controlMedia(index: item.index, action: "toggle")
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)

                                    Button(item.muted ? "Unmute" : "Mute", systemImage: item.muted ? "speaker.slash" : "speaker.wave.2") {
                                        webManager.controlMedia(index: item.index, action: "mute")
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)

                                    Button("PiP", systemImage: "pip.enter") {
                                        webManager.controlMedia(index: item.index, action: "pip")
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)

                                    if let url = URL(string: item.src), item.src.hasPrefix("http") {
                                        Button("Download", systemImage: "arrow.down.circle") {
                                            appState.downloads.checkAndStartDownload(url: url)
                                            appState.showToast("Media download started")
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .controlSize(.small)
                                    }
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                Section("Page Images (\(webManager.detectedImages.count))") {
                    ForEach(webManager.detectedImages) { img in
                        Button {
                            if let url = URL(string: img.src) {
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                    appState.showImageViewerURL = url
                                }
                            }
                        } label: {
                            HStack(spacing: 10) {
                                AsyncImage(url: URL(string: img.src)) { phase in
                                    if let image = phase.image {
                                        image.resizable().scaledToFill()
                                    } else {
                                        Color.secondary.opacity(0.15)
                                    }
                                }
                                .frame(width: 48, height: 48)
                                .clipShape(RoundedRectangle(cornerRadius: 8))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(img.alt.isEmpty ? "Image" : img.alt).font(.subheadline).foregroundStyle(.primary).lineLimit(1)
                                    Text("\(img.width)×\(img.height) · \(img.src)").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Media & Images")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
    }
}

// MARK: - Image Viewer + Reverse Image Search (#99, #100)

struct ImageViewerSheet: View {
    let imageURL: URL
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    @State private var scale: CGFloat = 1.0

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                AsyncImage(url: imageURL) { phase in
                    if let img = phase.image {
                        img.resizable()
                            .scaledToFit()
                            .scaleEffect(scale)
                            .gesture(MagnificationGesture().onChanged { scale = max(1, min(5, $0)) })
                            .onTapGesture(count: 2) {
                                withAnimation(NVSpring.bouncy) { scale = scale > 1.2 ? 1.0 : 2.5 }
                            }
                    } else {
                        ProgressView().tint(.white)
                    }
                }
            }
            .navigationTitle("Image Viewer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button("Download Image", systemImage: "arrow.down.circle") {
                            appState.downloads.checkAndStartDownload(url: imageURL)
                            appState.showToast("Downloading image...")
                        }
                        Button("Reverse Search (Google Lens)", systemImage: "magnifyingglass") {
                            openReverseSearch("https://lens.google.com/uploadbyurl?url=")
                        }
                        Button("Reverse Search (Yandex)", systemImage: "magnifyingglass") {
                            openReverseSearch("https://yandex.com/images/search?rpt=imageview&url=")
                        }
                        Button("Reverse Search (TinEye)", systemImage: "magnifyingglass") {
                            openReverseSearch("https://tineye.com/search?url=")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
    }

    private func openReverseSearch(_ prefix: String) {
        let encoded = imageURL.absoluteString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        if let target = URL(string: prefix + encoded) {
            let tab = appState.createNewTab(urlString: target.absoluteString)
            webManager.load(url: target, in: tab.id)
            dismiss()
        }
    }
}

// MARK: - Quick Translate Selection (#125)

struct QuickTranslateSheet: View {
    let sourceText: String
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    @State private var targetLang: String = "vi"

    var body: some View {
        NavigationStack {
            Form {
                Section("Selected Text") {
                    Text(sourceText).font(.body)
                }
                Section("Target Language") {
                    Picker("Language", selection: $targetLang) {
                        Text("Vietnamese").tag("vi")
                        Text("English").tag("en")
                        Text("Japanese").tag("ja")
                        Text("Chinese").tag("zh-CN")
                    }
                    Button("Open Translation") {
                        let enc = sourceText.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                        if let url = URL(string: "https://translate.google.com/?sl=auto&tl=\(targetLang)&text=\(enc)&op=translate") {
                            let tab = appState.createNewTab(urlString: url.absoluteString)
                            webManager.load(url: url, in: tab.id)
                            dismiss()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .navigationTitle("Quick Translate")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Bookmarks & History + Import/Export (#118)

struct BookmarksHistoryView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    @State private var segment: Int = 0
    @State private var showImportAlert: Bool = false
    @State private var importHTMLText: String = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Section", selection: $segment) {
                    Text("Bookmarks").tag(0)
                    Text("History").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                if segment == 0 {
                    List {
                        ForEach(appState.bookmarks) { bm in
                            Button {
                                openURL(bm.urlString)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(bm.title).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                                    Text(bm.urlString).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                        }
                        .onDelete { offsets in
                            appState.bookmarks.remove(atOffsets: offsets)
                            appState.saveState()
                        }
                    }
                } else {
                    List {
                        ForEach(appState.history) { item in
                            Button {
                                openURL(item.urlString)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title).font(.subheadline).foregroundStyle(.primary).lineLimit(1)
                                    Text(item.urlString).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                        }
                        .onDelete { offsets in
                            appState.history.remove(atOffsets: offsets)
                            appState.saveState()
                        }
                    }
                }
            }
            .navigationTitle(segment == 0 ? "Bookmarks" : "History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if segment == 0 {
                        Menu("Manage") {
                            Button("Export Bookmarks (HTML)", systemImage: "square.and.arrow.up") {
                                let html = appState.exportBookmarksHTML()
                                if let data = html.data(using: .utf8) {
                                    _ = appState.downloads.saveExportedData(data, filename: "nvirya_bookmarks.html", mime: "text/html")
                                    appState.showToast("Exported to Downloads")
                                }
                            }
                            Button("Import HTML Bookmarks", systemImage: "square.and.arrow.down") {
                                showImportAlert = true
                            }
                        }
                    } else {
                        Button("Clear", role: .destructive) {
                            appState.history.removeAll()
                            appState.saveState()
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
            .alert("Import Netscape HTML Bookmarks", isPresented: $showImportAlert) {
                TextField("Paste HTML containing <A HREF=...>", text: $importHTMLText)
                Button("Import") {
                    let count = appState.importBookmarksHTML(importHTMLText)
                    appState.showToast("Imported \(count) bookmarks")
                    importHTMLText = ""
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private func openURL(_ urlString: String) {
        if let url = URL(string: urlString), let activeID = appState.activeTabID {
            webManager.load(url: url, in: activeID)
            dismiss()
        }
    }
}
