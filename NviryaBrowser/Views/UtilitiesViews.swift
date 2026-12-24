import SwiftUI
import UIKit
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
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    var isEmbeddedInNavigation: Bool = false

    @State private var showEditorSheet: Bool = false
    @State private var editingScriptID: UUID? = nil
    @State private var name: String = ""
    @State private var matchPattern: String = "*://*/*"
    @State private var code: String = "// ==UserScript==\n// @name         Custom Script\n// @match        *://*/*\n// ==/UserScript==\n\nconsole.log('Nvirya userscript active');"
    @State private var atStart: Bool = false

    @State private var showImportURLAlert: Bool = false
    @State private var importURLString: String = ""
    @State private var isImportingURL: Bool = false

    private var lang: AppLanguage { appState.settings.language }
    private func tr(_ key: String) -> String { L10n.t(key, lang: lang) }

    var body: some View {
        Group {
            if isEmbeddedInNavigation {
                contentList
            } else {
                NavigationStack {
                    contentList
                }
            }
        }
        .sheet(isPresented: $showEditorSheet) {
            NavigationStack {
                Form {
                    Section {
                        TextField(tr("userscript_name"), text: $name)
                        TextField(tr("userscript_match"), text: $matchPattern)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Toggle(tr("userscript_run_start"), isOn: $atStart)
                    }
                    Section(tr("userscript_code")) {
                        TextEditor(text: $code)
                            .font(.system(.caption, design: .monospaced))
                            .frame(minHeight: 220)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                }
                .navigationTitle(editingScriptID == nil ? tr("userscript_new") : tr("userscript_edit"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(tr("cancel")) { showEditorSheet = false }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(tr("save")) {
                            saveEditorScript()
                        }
                        .fontWeight(.semibold)
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
        .alert(tr("userscript_import_url"), isPresented: $showImportURLAlert) {
            TextField("https://.../script.user.js", text: $importURLString)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button(tr("cancel"), role: .cancel) {}
            Button(tr("userscript_import_btn")) {
                Task { await importScriptFromURL(importURLString) }
            }
        } message: {
            Text(tr("userscript_import_url_desc"))
        }
    }

    private var contentList: some View {
        List {
            Section {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles.rectangle.stack.fill")
                        .font(.title3)
                        .foregroundStyle(.indigo)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("userscript_gm_title"))
                            .font(.subheadline.weight(.semibold))
                        Text(tr("userscript_gm_desc"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
            }

            if isImportingURL {
                Section {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text(tr("userscript_importing"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if appState.userscripts.isEmpty {
                Section {
                    ContentUnavailableView(
                        tr("userscript_empty_title"),
                        systemImage: "scroll",
                        description: Text(tr("userscript_empty_desc"))
                    )
                    .listRowBackground(Color.clear)
                }
            } else {
                Section(tr("userscripts_nav")) {
                    ForEach($appState.userscripts) { $script in
                        HStack(spacing: 12) {
                            Button {
                                openEditor(for: script)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(script.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text("\(script.matchPattern) · \(script.runAtDocumentStart ? "document-start" : "document-end")")
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Toggle("", isOn: $script.isEnabled)
                                .labelsHidden()
                                .onChange(of: script.isEnabled) { _, _ in
                                    appState.saveState()
                                    webManager.syncUserscriptsToOpenTabs()
                                }
                        }
                    }
                    .onDelete { offsets in
                        appState.userscripts.remove(atOffsets: offsets)
                        appState.saveState()
                        webManager.syncUserscriptsToOpenTabs()
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(tr("userscripts_nav"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        openNewEditor()
                    } label: {
                        Label(tr("userscript_new"), systemImage: "square.and.pencil")
                    }
                    Button {
                        importURLString = ""
                        showImportURLAlert = true
                    } label: {
                        Label(tr("userscript_import_url"), systemImage: "link.badge.plus")
                    }
                    Button {
                        importFromClipboard()
                    } label: {
                        Label(tr("userscript_import_clip"), systemImage: "doc.on.clipboard")
                    }
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                }
            }
            if !isEmbeddedInNavigation {
                ToolbarItem(placement: .topBarLeading) {
                    Button(tr("done")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func openNewEditor() {
        editingScriptID = nil
        name = ""
        matchPattern = "*://*/*"
        code = "// ==UserScript==\n// @name         Custom Script\n// @match        *://*/*\n// ==/UserScript==\n\nconsole.log('Nvirya userscript active');"
        atStart = false
        showEditorSheet = true
    }

    private func openEditor(for script: UserscriptItem) {
        editingScriptID = script.id
        name = script.name
        matchPattern = script.matchPattern
        code = script.code
        atStart = script.runAtDocumentStart
        showEditorSheet = true
    }

    private func saveEditorScript() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPattern = matchPattern.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalPattern = trimmedPattern.isEmpty ? "*://*/*" : trimmedPattern
        if let id = editingScriptID,
           let idx = appState.userscripts.firstIndex(where: { $0.id == id }) {
            appState.userscripts[idx].name = trimmedName
            appState.userscripts[idx].matchPattern = finalPattern
            appState.userscripts[idx].code = code
            appState.userscripts[idx].runAtDocumentStart = atStart
        } else {
            appState.userscripts.append(
                UserscriptItem(name: trimmedName, matchPattern: finalPattern, code: code, isEnabled: true, runAtDocumentStart: atStart)
            )
        }
        appState.saveState()
        webManager.syncUserscriptsToOpenTabs()
        HapticsManager.shared.success()
        showEditorSheet = false
    }

    private func importFromClipboard() {
        guard let raw = UIPasteboard.general.string,
              !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            appState.showToast(tr("userscript_clip_empty"))
            return
        }
        let parsed = Self.parseUserscriptMetadata(from: raw, fallbackName: "Clipboard Script")
        appState.userscripts.append(parsed)
        appState.saveState()
        webManager.syncUserscriptsToOpenTabs()
        HapticsManager.shared.success()
        appState.showToast("\(tr("userscript_installed")): \(parsed.name)")
    }

    private func importScriptFromURL(_ rawURL: String) async {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            appState.showToast(tr("userscript_import_failed"))
            return
        }
        isImportingURL = true
        defer { isImportingURL = false }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  let scriptText = String(data: data, encoding: .utf8),
                  !scriptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                appState.showToast(tr("userscript_import_failed"))
                return
            }
            let fallback = url.deletingPathExtension().lastPathComponent
            let parsed = Self.parseUserscriptMetadata(from: scriptText, fallbackName: fallback.isEmpty ? "Remote Script" : fallback)
            appState.userscripts.append(parsed)
            appState.saveState()
            webManager.syncUserscriptsToOpenTabs()
            HapticsManager.shared.success()
            appState.showToast("\(tr("userscript_installed")): \(parsed.name)")
        } catch {
            appState.showToast(tr("userscript_import_failed"))
        }
    }

    /// Parses standard `// ==UserScript==` header fields (`@name`, `@match`, `@include`, `@run-at`).
    private static func parseUserscriptMetadata(from source: String, fallbackName: String) -> UserscriptItem {
        var scriptName = fallbackName
        var matches: [String] = []
        var runAtStart = false

        let lines = source.components(separatedBy: .newlines)
        var inHeader = false
        for line in lines.prefix(120) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.contains("==UserScript==") { inHeader = true; continue }
            if trimmed.contains("==/UserScript==") { break }
            guard inHeader, trimmed.hasPrefix("//") else { continue }
            let body = trimmed.dropFirst(2).trimmingCharacters(in: .whitespaces)
            if body.hasPrefix("@name ") || body.hasPrefix("@name\t") {
                let val = body.dropFirst(5).trimmingCharacters(in: .whitespaces)
                if !val.isEmpty { scriptName = val }
            } else if body.hasPrefix("@match ") || body.hasPrefix("@match\t") {
                let val = body.dropFirst(6).trimmingCharacters(in: .whitespaces)
                if !val.isEmpty { matches.append(val) }
            } else if body.hasPrefix("@include ") || body.hasPrefix("@include\t") {
                let val = body.dropFirst(8).trimmingCharacters(in: .whitespaces)
                if !val.isEmpty { matches.append(val) }
            } else if body.hasPrefix("@run-at ") || body.hasPrefix("@run-at\t") {
                let val = body.dropFirst(7).trimmingCharacters(in: .whitespaces).lowercased()
                if val.contains("start") { runAtStart = true }
            }
        }
        let patternStr = matches.isEmpty ? "*://*/*" : matches.joined(separator: ", ")
        return UserscriptItem(name: scriptName, matchPattern: patternStr, code: source, isEnabled: true, runAtDocumentStart: runAtStart)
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
                Section(L10n.t("sleep_timer", lang: appState.settings.language)) {
                    let lang = appState.settings.language
                    HStack(spacing: 8) {
                        ForEach([0, 15, 30, 60], id: \.self) { mins in
                            Button {
                                webManager.setSleepTimer(minutes: mins)
                                HapticsManager.shared.select()
                            } label: {
                                Text(mins == 0 ? L10n.t("sleep_timer_off", lang: lang) : "\(mins) \(L10n.t("sleep_timer_min", lang: lang))")
                                    .font(.caption.weight(.medium))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 7)
                                    .background(Color.secondary.opacity(0.12), in: Capsule())
                                    .foregroundStyle(.primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if let ends = webManager.sleepTimerEndsAt {
                        Text(ends.formatted(date: .omitted, time: .shortened))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }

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
