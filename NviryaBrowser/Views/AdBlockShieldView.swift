import SwiftUI

struct AdBlockShieldView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: ShieldTab = .overview
    @State private var newRuleText = ""
    @State private var newListName = ""
    @State private var newListURL = ""
    @State private var showAddListAlert = false

    enum ShieldTab: CaseIterable {
        case overview, rules, lists, log

        func title(_ lang: AppLanguage) -> String {
            switch self {
            case .overview: return L10n.t("shield_tab_overview", lang: lang)
            case .rules: return L10n.t("shield_tab_rules", lang: lang)
            case .lists: return L10n.t("shield_tab_lists", lang: lang)
            case .log: return L10n.t("shield_tab_log", lang: lang)
            }
        }
    }

    private var lang: AppLanguage { appState.settings.language }
    private func tr(_ key: String) -> String { L10n.t(key, lang: lang) }
    private var currentHost: String { appState.activeTab?.host ?? "" }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Section", selection: $selectedTab) {
                    ForEach(ShieldTab.allCases, id: \.self) { tab in
                        Text(tab.title(lang)).tag(tab)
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
            .navigationTitle(tr("shield_full_title"))
            .navigationBarTitleDisplayMode(.inline)
            .background(NVColor.canvas)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(tr("done")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .alert("Import Filter List", isPresented: $showAddListAlert) {
                TextField("Name", text: $newListName)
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
                Button(tr("cancel"), role: .cancel) {}
            }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: - Overview

    private var overviewSection: some View {
        List {
            // Live Stats
            Section {
                HStack(spacing: 0) {
                    statColumn(value: "\(appState.adBlock.blockedNetworkCount)", label: tr("shield_stats_network"))
                    statColumn(value: "\(appState.adBlock.hiddenCosmeticCount)", label: tr("shield_stats_hidden"))
                    statColumn(value: "\(appState.adBlock.cleanedTrackingURLCount)", label: tr("shield_stats_cleaned"))
                    statColumn(value: "\(appState.adBlock.blockedPopupCount)", label: tr("shield_stats_popups"))
                }
                .padding(.vertical, 4)

                if appState.adBlock.totalBlockedCount > 0 || appState.adBlock.cleanedTrackingURLCount > 0 {
                    HStack {
                        Text("\(appState.adBlock.totalBlockedCount) \(tr("blocked"))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(tr("clear"), role: .destructive) {
                            appState.adBlock.resetStats()
                            HapticsManager.shared.tap()
                        }
                        .font(.caption.weight(.medium))
                        .buttonStyle(.plain)
                    }
                }
            }

            // AdGuard Lite OTA Engine Card
            Section(tr("shield_ota_title")) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text("v\(appState.adGuardUpdater.activeVersion)")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                            Text(appState.adGuardUpdater.sourceKind == .ota ? tr("shield_ota_source_ota") : tr("shield_ota_source_bundle"))
                                .font(.caption2.weight(.medium))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.secondary.opacity(0.14), in: Capsule())
                                .foregroundStyle(.secondary)
                        }

                        if appState.adGuardUpdater.sourceKind == .ota && appState.adGuardUpdater.isVerifiedSignature {
                            Label(tr("shield_ota_verified"), systemImage: "checkmark.seal")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        if let err = appState.adGuardUpdater.lastError {
                            Text(err)
                                .font(.caption2)
                                .foregroundStyle(.red)
                        } else if let checked = appState.adGuardUpdater.lastCheckedAt {
                            Text(checked.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        } else {
                            Text(tr("shield_ota_never"))
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                    }

                    Spacer()

                    if appState.adGuardUpdater.isUpdating {
                        ProgressView()
                    }
                }

                Button {
                    Task {
                        let updated = await webManager.checkAndApplyAdGuardOTA(force: true)
                        if updated {
                            appState.showToast("\(tr("shield_ota_updated")) v\(appState.adGuardUpdater.activeVersion)")
                            HapticsManager.shared.success()
                        } else if let err = appState.adGuardUpdater.lastError {
                            appState.showToast("\(tr("shield_ota_failed")): \(err)")
                        } else {
                            appState.showToast(tr("shield_ota_up_to_date"))
                        }
                    }
                } label: {
                    HStack {
                        NVRowIcon(symbol: "arrow.triangle.2.circlepath", tint: .secondary)
                        Text(appState.adGuardUpdater.isUpdating ? tr("shield_ota_checking") : tr("shield_ota_check"))
                            .foregroundStyle(.primary)
                    }
                }
                .disabled(appState.adGuardUpdater.isUpdating)

                if appState.adGuardUpdater.hasPreviousBackup {
                    Button {
                        if appState.adGuardUpdater.rollbackToPrevious() {
                            webManager.syncUserscriptsToOpenTabs()
                            appState.showToast("v\(appState.adGuardUpdater.activeVersion)")
                        }
                    } label: {
                        HStack {
                            NVRowIcon(symbol: "arrow.uturn.backward", tint: .secondary)
                            Text(tr("shield_ota_rollback"))
                                .foregroundStyle(.primary)
                        }
                    }
                }

                if appState.adGuardUpdater.sourceKind == .ota {
                    Button(role: .destructive) {
                        appState.adGuardUpdater.resetToBundled()
                        webManager.syncUserscriptsToOpenTabs()
                        appState.showToast("v\(appState.adGuardUpdater.activeVersion)")
                    } label: {
                        HStack {
                            NVRowIcon(symbol: "arrow.counterclockwise", tint: .red)
                            Text(tr("shield_ota_reset"))
                        }
                    }
                }
            }

            // Current Site
            if !currentHost.isEmpty {
                Section(currentHost) {
                    let prof = appState.profile(forDomain: currentHost)
                    Toggle(tr("shield_full_title"), isOn: Binding(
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
                        HStack {
                            NVRowIcon(symbol: "eyedropper", tint: .secondary)
                            Text(tr("element_picker")).foregroundStyle(.primary)
                        }
                    }
                    Button(role: .destructive) {
                        Task {
                            await appState.privacy.clearWebsiteData(forDomain: currentHost)
                            appState.showToast(tr("cache_cleared_toast"))
                        }
                    } label: {
                        HStack {
                            NVRowIcon(symbol: "trash", tint: .red)
                            Text(tr("clear_all_data"))
                        }
                    }
                }
            }

            // Engines
            Section("Engines") {
                Toggle("Network AdBlock", isOn: $appState.settings.adBlockEnabled)
                Toggle("Cosmetic Filter (AdGuard Lite)", isOn: $appState.settings.cosmeticFilteringEnabled)
                Toggle("Popup Blocker", isOn: $appState.settings.popupBlockerEnabled)
                Toggle(tr("redirect_prompt_toggle"), isOn: $appState.settings.redirectPromptEnabled)
                Toggle("Tracking Param Removal", isOn: $appState.settings.trackingParamRemovalEnabled)
                Toggle("Block Third-Party Cookies", isOn: $appState.settings.blockThirdPartyCookies)
                Toggle("Safe Browsing", isOn: $appState.settings.safeBrowsingEnabled)
                Toggle("Clipboard Read Guard", isOn: $appState.settings.clipboardGuardEnabled)
                Toggle("Anti-Fingerprinting", isOn: $appState.settings.antiFingerprintEnabled)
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
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    private func statColumn(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(.primary)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Rules

    private var rulesSection: some View {
        List {
            Section("Add Rule") {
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
                    Text("No custom rules").font(.subheadline).foregroundStyle(.secondary)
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
                Section(currentHost) {
                    if selectors.isEmpty {
                        Text("No hidden elements").font(.subheadline).foregroundStyle(.secondary)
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
        .scrollContentBackground(.hidden)
    }

    // MARK: - Filter Lists

    private var listsSection: some View {
        List {
            Section {
                Button {
                    Task {
                        await appState.adBlock.updateRemoteFilterLists()
                        appState.showToast("Lists updated")
                    }
                } label: {
                    HStack {
                        NVRowIcon(symbol: "arrow.triangle.2.circlepath", tint: .secondary)
                        Text("Update Filter Lists").foregroundStyle(.primary)
                        Spacer()
                        if appState.adBlock.isCompiling { ProgressView() }
                    }
                }
                Button {
                    showAddListAlert = true
                } label: {
                    HStack {
                        NVRowIcon(symbol: "plus", tint: .secondary)
                        Text("Add Filter List URL").foregroundStyle(.primary)
                    }
                }
            } footer: {
                Text("Active WebKit rules: \(appState.adBlock.lastCompiledRuleCount)")
            }

            Section("Subscribed") {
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
                        VStack(alignment: .leading, spacing: 2) {
                            Text(list.name).font(.subheadline)
                            Text(list.lastUpdated != nil ? "\(list.ruleCount) rules · \(list.lastUpdated!.formatted(date: .abbreviated, time: .shortened))" : "Not downloaded")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    // MARK: - Log

    private var logSection: some View {
        List {
            if appState.adBlock.filteringLog.isEmpty {
                ContentUnavailableView("No Events", systemImage: "shield", description: Text("Blocked requests and cleaned links appear here."))
            } else {
                ForEach(appState.adBlock.filteringLog) { entry in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(entry.action.rawValue)
                                .font(.caption2.weight(.semibold))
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
