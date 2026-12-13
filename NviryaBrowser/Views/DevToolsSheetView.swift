import SwiftUI
import WebKit

struct DevToolsSheetView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    @State private var activePanel: Panel = .console
    @State private var jsInput: String = ""
    @State private var jsOutput: String = ""
    @State private var pageSource: String = ""
    @State private var cookies: [HTTPCookie] = []
    @State private var customCSSInput: String = ""
    @State private var customJSInput: String = ""
    @State private var newHeaderKey: String = ""
    @State private var newHeaderVal: String = ""
    @State private var newSnippetName: String = ""
    @State private var showSaveSnippetAlert: Bool = false

    enum Panel: String, CaseIterable {
        case console = "Console"
        case network = "Network"
        case storage = "Storage"
        case inspect = "Inspect"
        case inject = "Inject"
    }

    private var currentHost: String { appState.activeTab?.host ?? "" }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Top Eruda & Quick Bar (#41, #53)
                HStack(spacing: 10) {
                    Button {
                        webManager.toggleEruda()
                    } label: {
                        Label(webManager.isErudaVisible ? "Hide Eruda" : "Open Eruda", systemImage: "terminal")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(webManager.isErudaVisible ? appState.settings.accent.color : Color.secondary.opacity(0.15), in: Capsule())
                            .foregroundStyle(webManager.isErudaVisible ? .white : .primary)
                    }
                    .buttonStyle(NVSpringButtonStyle())

                    if let tab = appState.activeTab {
                        Menu {
                            ForEach(DevicePreset.allCases) { preset in
                                Button {
                                    webManager.applyDevicePreset(preset, for: tab.id)
                                } label: {
                                    Label(preset.rawValue, systemImage: preset.systemImage)
                                }
                            }
                        } label: {
                            Label(tab.devicePreset.rawValue, systemImage: tab.devicePreset.systemImage)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(Color.secondary.opacity(0.15), in: Capsule())
                        }

                        Button {
                            webManager.toggleJavaScript(for: tab.id)
                        } label: {
                            Text(tab.isJavaScriptEnabled ? "JS On" : "JS Off")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background((tab.isJavaScriptEnabled ? Color.green : Color.red).opacity(0.16), in: Capsule())
                                .foregroundStyle(tab.isJavaScriptEnabled ? .green : .red)
                        }
                        .buttonStyle(NVSpringButtonStyle())
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                Picker("Panel", selection: $activePanel) {
                    ForEach(Panel.allCases, id: \.self) { p in
                        Text(p.rawValue).tag(p)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                switch activePanel {
                case .console: consolePanel
                case .network: networkPanel
                case .storage: storagePanel
                case .inspect: inspectPanel
                case .inject: injectPanel
                }
            }
            .navigationTitle("Developer Tools")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        Task { await refreshAll() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .onAppear {
                Task { await refreshAll() }
                if !currentHost.isEmpty {
                    let prof = appState.profile(forDomain: currentHost)
                    customCSSInput = prof.customCSS
                    customJSInput = prof.customJS
                }
            }
            .alert("Save JS Snippet", isPresented: $showSaveSnippetAlert) {
                TextField("Snippet name", text: $newSnippetName)
                Button("Save") {
                    let name = newSnippetName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !name.isEmpty && !jsInput.isEmpty {
                        appState.snippets.insert(JSSnippet(name: name, code: jsInput), at: 0)
                        appState.saveState()
                    }
                    newSnippetName = ""
                }
                Button("Cancel", role: .cancel) {}
            }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: - Console & JS Executor (#42, #43, #58, #127)

    private var consolePanel: some View {
        VStack(spacing: 0) {
            // JS Executor Input
            VStack(spacing: 8) {
                HStack {
                    TextField("Run JavaScript expression...", text: $jsInput)
                        .font(.caption.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(9)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
                    Button("Run") {
                        Task {
                            jsOutput = await webManager.executeJS(jsInput)
                            HapticsManager.shared.tap()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }

                HStack {
                    Menu("Snippets") {
                        ForEach(appState.snippets) { snip in
                            Button(snip.name) {
                                jsInput = snip.code
                                Task { jsOutput = await webManager.executeJS(snip.code) }
                            }
                        }
                    }
                    .font(.caption.weight(.semibold))

                    if !jsInput.isEmpty {
                        Button("Save Snippet") { showSaveSnippetAlert = true }
                            .font(.caption)
                    }

                    Spacer()

                    Button("Export Logs") {
                        let text = webManager.consoleLogs.map { "[\($0.level.uppercased())] \($0.message)" }.joined(separator: "\n")
                        if let data = text.data(using: .utf8) {
                            _ = appState.downloads.saveExportedData(data, filename: "console_logs.txt", mime: "text/plain")
                            appState.showToast("Exported console_logs.txt")
                        }
                    }
                    .font(.caption)

                    Button("Clear") { webManager.consoleLogs.removeAll() }
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                if !jsOutput.isEmpty {
                    Text("→ \(jsOutput)")
                        .font(.caption.monospaced())
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(appState.settings.accent.color.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            List(webManager.consoleLogs) { entry in
                HStack(alignment: .top, spacing: 8) {
                    Text(entry.level.uppercased())
                        .font(.caption2.bold().monospaced())
                        .foregroundStyle(entry.level == "error" ? Color.red : (entry.level == "warn" ? Color.orange : Color.secondary))
                        .frame(width: 44, alignment: .leading)
                    Text(entry.message)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }
            }
            .listStyle(.plain)
        }
    }

    // MARK: - Network Monitor & Header Overrides (#46, #59, #128)

    private var networkPanel: some View {
        List {
            Section {
                Text("Observed via page JavaScript (fetch / XHR). Low-level WebKit subresource requests are not exposed to page JS.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if !currentHost.isEmpty {
                Section("Request Header Overrides (\(currentHost))") {
                    HStack {
                        TextField("Header-Name", text: $newHeaderKey)
                            .font(.caption.monospaced())
                            .textInputAutocapitalization(.never)
                        TextField("Value", text: $newHeaderVal)
                            .font(.caption.monospaced())
                            .textInputAutocapitalization(.never)
                        Button("Set") {
                            var prof = appState.profile(forDomain: currentHost)
                            if !newHeaderKey.isEmpty {
                                prof.headerOverrides[newHeaderKey] = newHeaderVal
                                appState.upsertProfile(prof)
                                newHeaderKey = ""
                                newHeaderVal = ""
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    let overrides = appState.profile(forDomain: currentHost).headerOverrides
                    ForEach(Array(overrides.keys.sorted()), id: \.self) { k in
                        HStack {
                            Text("\(k): \(overrides[k] ?? "")").font(.caption.monospaced())
                            Spacer()
                            Button(role: .destructive) {
                                var prof = appState.profile(forDomain: currentHost)
                                prof.headerOverrides.removeValue(forKey: k)
                                appState.upsertProfile(prof)
                            } label: {
                                Image(systemName: "trash").font(.caption)
                            }
                        }
                    }
                }
            }

            Section("JS-Observed Requests (\(webManager.networkLogs.count))") {
                ForEach(webManager.networkLogs) { req in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(req.method).font(.caption2.bold().monospaced())
                            Text("\(req.status)")
                                .font(.caption2.bold().monospacedDigit())
                                .foregroundStyle((200...299).contains(req.status) ? .green : .red)
                            Text("\(req.durationMs) ms")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                appState.copyToClipboard("\(req.method) \(req.url) [\(req.status)]", sourceHost: currentHost)
                                appState.showToast("Request copied")
                            } label: {
                                Image(systemName: "doc.on.doc").font(.caption)
                            }
                        }
                        Text(req.url).font(.caption2.monospaced()).lineLimit(2)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    // MARK: - Storage & Cookies (#47, #48)

    private var storagePanel: some View {
        List {
            Section {
                if cookies.isEmpty {
                    Text("No cookies found for this host.").font(.caption).foregroundStyle(.secondary)
                } else {
                    // Quick Bulk Actions: Copy Cookie Header, Copy JSON, Clear Host Cookies
                    HStack(spacing: 8) {
                        Button {
                            let header = cookies.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
                            appState.copyToClipboard(header, sourceHost: currentHost)
                            HapticsManager.shared.success()
                            appState.showToast("Copied \(cookies.count) cookies (Header)")
                        } label: {
                            Label("Copy Header", systemImage: "doc.on.doc")
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)

                        Button {
                            let arr: [[String: Any]] = cookies.map { c in
                                [
                                    "name": c.name,
                                    "value": c.value,
                                    "domain": c.domain,
                                    "path": c.path,
                                    "secure": c.isSecure,
                                    "httpOnly": c.isHTTPOnly
                                ]
                            }
                            if let data = try? JSONSerialization.data(withJSONObject: arr, options: [.prettyPrinted]),
                               let json = String(data: data, encoding: .utf8) {
                                appState.copyToClipboard(json, sourceHost: currentHost)
                                HapticsManager.shared.success()
                                appState.showToast("Copied Cookies JSON")
                            }
                        } label: {
                            Label("JSON", systemImage: "curlybraces")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    .padding(.vertical, 2)

                    ForEach(cookies, id: \.self) { cookie in
                        HStack(alignment: .center, spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 5) {
                                    Text(cookie.name)
                                        .font(.caption.bold().monospaced())
                                    if cookie.isHTTPOnly {
                                        Text("HttpOnly")
                                            .font(.system(size: 9, weight: .semibold))
                                            .padding(.horizontal, 4)
                                            .padding(.vertical, 1)
                                            .background(Color.orange.opacity(0.16), in: Capsule())
                                            .foregroundStyle(.orange)
                                    }
                                    if cookie.isSecure {
                                        Text("Secure")
                                            .font(.system(size: 9, weight: .semibold))
                                            .padding(.horizontal, 4)
                                            .padding(.vertical, 1)
                                            .background(Color.green.opacity(0.16), in: Capsule())
                                            .foregroundStyle(.green)
                                    }
                                }
                                Text(cookie.value)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                    .textSelection(.enabled)
                            }
                            Spacer(minLength: 4)
                            Button {
                                appState.copyToClipboard("\(cookie.name)=\(cookie.value)", sourceHost: currentHost)
                                HapticsManager.shared.tap()
                                appState.showToast("Copied \(cookie.name)")
                            } label: {
                                Image(systemName: "doc.on.doc")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(appState.settings.accent.color)
                                    .frame(width: 30, height: 30)
                                    .background(appState.settings.accent.color.opacity(0.12), in: Circle())
                            }
                            .buttonStyle(.plain)
                        }
                        .contextMenu {
                            Button("Copy name=value", systemImage: "doc.on.doc") {
                                appState.copyToClipboard("\(cookie.name)=\(cookie.value)", sourceHost: currentHost)
                                appState.showToast("Copied \(cookie.name)")
                            }
                            Button("Copy Value Only", systemImage: "text.quote") {
                                appState.copyToClipboard(cookie.value, sourceHost: currentHost)
                                appState.showToast("Copied value")
                            }
                            Button("Delete Cookie", systemImage: "trash", role: .destructive) {
                                Task {
                                    await appState.privacy.deleteCookie(cookie)
                                    await refreshAll()
                                }
                            }
                        }
                        .swipeActions {
                            Button("Delete", role: .destructive) {
                                Task {
                                    await appState.privacy.deleteCookie(cookie)
                                    await refreshAll()
                                }
                            }
                        }
                    }
                }
            } header: {
                Text("Cookies (\(cookies.count))")
            }

            Section {
                if !webManager.localStorageDump.isEmpty {
                    Button {
                        if let data = try? JSONSerialization.data(withJSONObject: webManager.localStorageDump, options: [.prettyPrinted]),
                           let json = String(data: data, encoding: .utf8) {
                            appState.copyToClipboard(json, sourceHost: currentHost)
                            HapticsManager.shared.success()
                            appState.showToast("Copied LocalStorage JSON")
                        }
                    } label: {
                        Label("Copy All LocalStorage (JSON)", systemImage: "doc.on.doc")
                            .font(.caption.weight(.semibold))
                    }
                }
                ForEach(Array(webManager.localStorageDump.keys.sorted()), id: \.self) { key in
                    let val = webManager.localStorageDump[key] ?? ""
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(key).font(.caption.bold().monospaced())
                            Text(val).font(.caption2.monospaced()).foregroundStyle(.secondary).lineLimit(2)
                        }
                        Spacer(minLength: 4)
                        Button {
                            appState.copyToClipboard(val, sourceHost: currentHost)
                            HapticsManager.shared.tap()
                            appState.showToast("Copied \(key)")
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(appState.settings.accent.color)
                                .frame(width: 28, height: 28)
                                .background(appState.settings.accent.color.opacity(0.12), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    .contextMenu {
                        Button("Copy Value", systemImage: "doc.on.doc") {
                            appState.copyToClipboard(val, sourceHost: currentHost)
                            appState.showToast("Copied \(key)")
                        }
                        Button("Copy key=value", systemImage: "text.quote") {
                            appState.copyToClipboard("\(key)=\(val)", sourceHost: currentHost)
                            appState.showToast("Copied \(key)")
                        }
                    }
                }
            } header: {
                Text("LocalStorage (\(webManager.localStorageDump.count))")
            }

            Section {
                if !webManager.sessionStorageDump.isEmpty {
                    Button {
                        if let data = try? JSONSerialization.data(withJSONObject: webManager.sessionStorageDump, options: [.prettyPrinted]),
                           let json = String(data: data, encoding: .utf8) {
                            appState.copyToClipboard(json, sourceHost: currentHost)
                            HapticsManager.shared.success()
                            appState.showToast("Copied SessionStorage JSON")
                        }
                    } label: {
                        Label("Copy All SessionStorage (JSON)", systemImage: "doc.on.doc")
                            .font(.caption.weight(.semibold))
                    }
                }
                ForEach(Array(webManager.sessionStorageDump.keys.sorted()), id: \.self) { key in
                    let val = webManager.sessionStorageDump[key] ?? ""
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(key).font(.caption.bold().monospaced())
                            Text(val).font(.caption2.monospaced()).foregroundStyle(.secondary).lineLimit(2)
                        }
                        Spacer(minLength: 4)
                        Button {
                            appState.copyToClipboard(val, sourceHost: currentHost)
                            HapticsManager.shared.tap()
                            appState.showToast("Copied \(key)")
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(appState.settings.accent.color)
                                .frame(width: 28, height: 28)
                                .background(appState.settings.accent.color.opacity(0.12), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            } header: {
                Text("SessionStorage (\(webManager.sessionStorageDump.count))")
            }
        }
        .listStyle(.insetGrouped)
    }

    // MARK: - Viewport, Performance (#129), Resources (#49), Page Source (#50)

    private var inspectPanel: some View {
        List {
            Section("Viewport Inspector") {
                LabeledContent("Size", value: "\(webManager.viewportMetrics.width) × \(webManager.viewportMetrics.height) pt")
                LabeledContent("Device Pixel Ratio", value: String(format: "%.1fx", webManager.viewportMetrics.dpr))
                LabeledContent("Scroll Height", value: "\(webManager.viewportMetrics.scrollHeight) px")
            }

            Section("Page Performance Monitor") {
                LabeledContent("TTFB", value: "\(webManager.performanceMetrics.ttfbMs) ms")
                LabeledContent("First Contentful Paint", value: "\(webManager.performanceMetrics.fcpMs) ms")
                LabeledContent("DOM Interactive", value: "\(webManager.performanceMetrics.domInteractiveMs) ms")
                LabeledContent("Load Event", value: "\(webManager.performanceMetrics.loadEventMs) ms")
                LabeledContent("Resources Loaded", value: "\(webManager.performanceMetrics.resourceCount)")
            }

            Section("Resources (\(webManager.resourceEntries.count))") {
                ForEach(Array(webManager.resourceEntries.prefix(25).enumerated()), id: \.offset) { _, res in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(res.initiator.uppercased()).font(.caption2.bold()).foregroundStyle(appState.settings.accent.color)
                            Spacer()
                            Text("\(res.durationMs) ms").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        Text(res.name).font(.caption2.monospaced()).lineLimit(1)
                    }
                }
            }

            Section("Page Source HTML") {
                Button("Load / Refresh HTML Source") {
                    Task { pageSource = await webManager.fetchPageSource() }
                }
                if !pageSource.isEmpty {
                    Text(String(pageSource.prefix(4000)))
                        .font(.system(size: 10, design: .monospaced))
                        .textSelection(.enabled)
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    // MARK: - Custom CSS & JS Injection (#54, #55, #60)

    private var injectPanel: some View {
        List {
            Section("Custom CSS Injection (\(currentHost.isEmpty ? "Current Page" : currentHost))") {
                TextEditor(text: $customCSSInput)
                    .font(.caption.monospaced())
                    .frame(minHeight: 90)
                Button("Apply & Save CSS") {
                    if !currentHost.isEmpty {
                        var prof = appState.profile(forDomain: currentHost)
                        prof.customCSS = customCSSInput
                        appState.upsertProfile(prof)
                    }
                    if let data = try? JSONSerialization.data(withJSONObject: customCSSInput),
                       let escaped = String(data: data, encoding: .utf8) {
                        Task { _ = await webManager.executeJS("window.__nvirya && window.__nvirya.injectCSS(\(escaped), '__nvirya_site_css');") }
                    }
                    appState.showToast("Custom CSS applied")
                }
            }

            Section("Custom JS Injection (\(currentHost.isEmpty ? "Current Page" : currentHost))") {
                TextEditor(text: $customJSInput)
                    .font(.caption.monospaced())
                    .frame(minHeight: 90)
                Button("Run & Save JS") {
                    if !currentHost.isEmpty {
                        var prof = appState.profile(forDomain: currentHost)
                        prof.customJS = customJSInput
                        appState.upsertProfile(prof)
                    }
                    Task { _ = await webManager.executeJS(customJSInput) }
                    appState.showToast("Custom JS executed")
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private func refreshAll() async {
        await webManager.refreshDevToolsSnapshot()
        cookies = await appState.privacy.fetchStoredCookies(forHost: currentHost)
    }
}
