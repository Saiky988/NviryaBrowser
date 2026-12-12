import SwiftUI

struct AdBlockShieldView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: ShieldTab = .overview
    @State private var newRuleText: String = ""
    @State private var newListName: String = ""
    @State private var newListURL: String = ""
    @State private var showAddListAlert: Bool = false

    enum ShieldTab: String, CaseIterable {
        case overview = "Overview"
        case rules = "Rules"
        case lists = "Lists"
        case log = "Log"
    }

    private var currentHost: String {
        appState.activeTab?.host ?? ""
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Section", selection: $selectedTab) {
                    ForEach(ShieldTab.allCases, id: \.self) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                switch selectedTab {
                case .overview: overviewSection
                case .rules: rulesSection
                case .lists: listsSection
                case .log: logSection
                }
            }
            .navigationTitle("Nvirya Shield")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .alert("Import Filter List", isPresented: $showAddListAlert) {
                TextField("List name", text: $newListName)
                TextField("https://.../list.txt", text: $newListURL)
                Button("Import") {
                    let name = newListName.trimmingCharacters(in: .whitespacesAndNewlines)
                    let url = newListURL.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !name.isEmpty && url.hasPrefix("https://") {
                        appState.adBlock.filterLists.append(CustomFilterList(name: name, urlString: url))
                        Task { await appState.adBlock.updateRemoteFilterLists() }
                    }
                    newListName = ""
                    newListURL = ""
                }
                Button("Cancel", role: .cancel) {}
            }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: - Overview & Privacy Dashboard (#38, #74)

    private var overviewSection: some View {
        List {
            // Live Stats Header (Updated in real time via Combine forwarding + persistent totals)
            Section {
                VStack(spacing: 10) {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        statPill(title: L10n.t("shield_stats_network", lang: appState.settings.language), value: "\(appState.adBlock.blockedNetworkCount)", icon: "network.slash")
                        statPill(title: L10n.t("shield_stats_hidden", lang: appState.settings.language), value: "\(appState.adBlock.hiddenCosmeticCount)", icon: "eye.slash")
                        statPill(title: L10n.t("shield_stats_cleaned", lang: appState.settings.language), value: "\(appState.adBlock.cleanedTrackingURLCount)", icon: "link")
                        statPill(title: L10n.t("shield_stats_popups", lang: appState.settings.language), value: "\(appState.adBlock.blockedPopupCount)", icon: "rectangle.badge.xmark")
                    }
                    if appState.adBlock.totalBlockedCount > 0 || appState.adBlock.cleanedTrackingURLCount > 0 {
                        HStack {
                            Text("Total: \(appState.adBlock.totalBlockedCount)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button(role: .destructive) {
                                appState.adBlock.resetStats()
                                HapticsManager.shared.tap()
                            } label: {
                                Text(L10n.t("clear", lang: appState.settings.language))
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.red)
                        }
                        .padding(.horizontal, 4)
                    }
                }
                .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
            }

            if !currentHost.isEmpty {
                Section("Current Site (\(currentHost))") {
                    let prof = appState.profile(forDomain: currentHost)
                    Toggle("Shield Enabled on Site", isOn: Binding(
                        get: { prof.adBlockEnabled },
                        set: { enabled in
                            var updated = prof
                            updated.adBlockEnabled = enabled
                            appState.upsertProfile(updated)
                            webManager.reload()
                        }
                    ))
                    Button {
                        dismiss()
                        webManager.startElementPicker()
                    } label: {
                        Label("Launch Element Picker", systemImage: "eyedropper")
                    }
                    Button(role: .destructive) {
                        Task {
                            await appState.privacy.clearWebsiteData(forDomain: currentHost)
                            appState.showToast("Cleared data for \(currentHost)")
                        }
                    } label: {
                        Label("Clear Site Data & Cookies", systemImage: "trash")
                    }
                }
            }

            Section("Protection Engines") {
                Toggle("Built-in Network AdBlock", isOn: $appState.settings.adBlockEnabled)
                Toggle("Cosmetic Filtering (AdGuard Lite)", isOn: $appState.settings.cosmeticFilteringEnabled)
                Toggle("Pop-up & Popunder Blocker", isOn: $appState.settings.popupBlockerEnabled)
                Toggle(L10n.t("redirect_prompt_toggle", lang: appState.settings.language), isOn: $appState.settings.redirectPromptEnabled)
                Toggle("Tracking Parameter Removal", isOn: $appState.settings.trackingParamRemovalEnabled)
                Toggle("Third-party Cookie Blocking", isOn: $appState.settings.blockThirdPartyCookies)
                Toggle("Safe Browsing Warnings", isOn: $appState.settings.safeBrowsingEnabled)
                Toggle("Clipboard Read Guard", isOn: $appState.settings.clipboardGuardEnabled)
                Toggle("Anti-Fingerprinting Mitigations", isOn: $appState.settings.antiFingerprintEnabled)
            }
            .onChange(of: appState.settings) { _, _ in
                appState.saveState()
                Task {
                    await appState.adBlock.compileRules(
                        disabledDomains: appState.disabledAdBlockDomains,
                        blockThirdPartyCookies: appState.settings.blockThirdPartyCookies
                    )
                }
            }

            Section {
                Text("Anti-fingerprinting reduces common browser entropy signals (e.g. hardware concurrency & memory clamping) within WebKit limits; it does not guarantee complete anonymity.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.insetGrouped)
    }

    private func statPill(title: String, value: String, icon: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(appState.settings.accent.color)
            Text(value)
                .font(.title3.bold().monospacedDigit())
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Custom Rules & Element Hiding Rules (#24, #27)

    private var rulesSection: some View {
        List {
            Section("Add Custom Rule (||domain^ or ##.selector)") {
                HStack {
                    TextField("||ads.example.com^ or ##.banner", text: $newRuleText)
                        .font(.subheadline.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Add") {
                        let r = newRuleText.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !r.isEmpty {
                            appState.adBlock.customRules.insert(r, at: 0)
                            newRuleText = ""
                            appState.saveState()
                            Task { await appState.adBlock.compileRules(disabledDomains: appState.disabledAdBlockDomains) }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }

            Section("Custom Rules (\(appState.adBlock.customRules.count))") {
                if appState.adBlock.customRules.isEmpty {
                    Text("No custom rules yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(appState.adBlock.customRules, id: \.self) { rule in
                        Text(rule).font(.caption.monospaced())
                    }
                    .onDelete { offsets in
                        appState.adBlock.customRules.remove(atOffsets: offsets)
                        appState.saveState()
                        Task { await appState.adBlock.compileRules(disabledDomains: appState.disabledAdBlockDomains) }
                    }
                }
            }

            if !currentHost.isEmpty {
                let selectors = appState.profile(forDomain: currentHost).elementHidingSelectors
                Section("Hidden Selectors on \(currentHost)") {
                    if selectors.isEmpty {
                        Text("Use Element Picker to hide specific page elements.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(selectors, id: \.self) { sel in
                            Text(sel).font(.caption.monospaced())
                        }
                        .onDelete { offsets in
                            var prof = appState.profile(forDomain: currentHost)
                            prof.elementHidingSelectors.remove(atOffsets: offsets)
                            appState.upsertProfile(prof)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    // MARK: - Filter Lists & Blocklist Update Manager (#23, #40)

    private var listsSection: some View {
        List {
            Section {
                Button {
                    Task {
                        await appState.adBlock.updateRemoteFilterLists()
                        appState.showToast("Filter lists updated")
                    }
                } label: {
                    HStack {
                        Label("Update All Filter Lists", systemImage: "arrow.triangle.2.circlepath")
                        Spacer()
                        if appState.adBlock.isCompiling {
                            ProgressView()
                        }
                    }
                }
                Button {
                    showAddListAlert = true
                } label: {
                    Label("Import Custom Filter List URL", systemImage: "plus.circle")
                }
            } footer: {
                Text("Compiled WebKit rules active: \(appState.adBlock.lastCompiledRuleCount)")
            }

            Section("Subscribed Lists") {
                ForEach(appState.adBlock.filterLists.indices, id: \.self) { idx in
                    let list = appState.adBlock.filterLists[idx]
                    Toggle(isOn: Binding(
                        get: { appState.adBlock.filterLists[idx].isEnabled },
                        set: { newVal in
                            appState.adBlock.filterLists[idx].isEnabled = newVal
                            Task {
                                await appState.adBlock.compileRules(
                                    disabledDomains: appState.disabledAdBlockDomains,
                                    blockThirdPartyCookies: appState.settings.blockThirdPartyCookies
                                )
                            }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(list.name).font(.subheadline.weight(.medium))
                            Text(list.lastUpdated != nil ? "Updated \(list.lastUpdated!.formatted(date: .abbreviated, time: .shortened)) · \(list.ruleCount) rules" : "Tap Update to download")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    // MARK: - Filtering Log (#39)

    private var logSection: some View {
        List {
            if appState.adBlock.filteringLog.isEmpty {
                ContentUnavailableView("No Filtering Events", systemImage: "shield", description: Text("Blocked trackers, pop-ups, and cleaned URLs will appear here."))
            } else {
                ForEach(appState.adBlock.filteringLog) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(entry.action.rawValue)
                                .font(.caption2.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(badgeColor(for: entry.action).opacity(0.18), in: Capsule())
                                .foregroundStyle(badgeColor(for: entry.action))
                            Text(entry.reason)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(entry.timestamp.formatted(date: .omitted, time: .standard))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.tertiary)
                        }
                        Text(entry.target)
                            .font(.caption.monospaced())
                            .lineLimit(2)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .listStyle(.plain)
    }

    private func badgeColor(for action: FilteringLogEntry.ActionKind) -> Color {
        switch action {
        case .blocked: return .red
        case .cosmetic: return .orange
        case .cleaned: return .blue
        case .allowed: return .green
        }
    }
}
