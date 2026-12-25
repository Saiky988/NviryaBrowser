import SwiftUI

struct AdBlockShieldView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss
    @Namespace private var tabNamespace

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
    private var accent: Color { appState.settings.accent.color }
    private var shieldOn: Bool { appState.settings.adBlockEnabled }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                tabSelectorBar
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 10)

                Group {
                    switch selectedTab {
                    case .overview: overviewSection
                    case .rules: rulesSection
                    case .lists: listsSection
                    case .log: logSection
                    }
                }
                .animation(NVSpring.snappy, value: selectedTab)
            }
            .navigationTitle(tr("shield_full_title"))
            .navigationBarTitleDisplayMode(.inline)
            .background(NVColor.canvas.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(tr("done")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .alert(tr("shield_lists_import_title"), isPresented: $showAddListAlert) {
                TextField(tr("shield_lists_name_placeholder"), text: $newListName)
                TextField("https://.../list.txt", text: $newListURL)
                Button(tr("shield_lists_import_btn")) {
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

    // MARK: - Chrome-Style Sliding Pill Segment Bar

    private var tabSelectorBar: some View {
        HStack(spacing: 2) {
            ForEach(ShieldTab.allCases, id: \.self) { tab in
                let isSelected = selectedTab == tab
                Button {
                    withAnimation(NVSpring.snappy) {
                        selectedTab = tab
                    }
                    HapticsManager.shared.select()
                } label: {
                    Text(tab.title(lang))
                        .font(.subheadline.weight(isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(NVColor.card)
                                    .shadow(color: .black.opacity(0.06), radius: 3, y: 1)
                                    .matchedGeometryEffect(id: "shieldTabPill", in: tabNamespace)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(NVColor.pill, in: Capsule())
    }

    // MARK: - Overview Tab

    private var overviewSection: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                heroShieldCard
                adGuardOTACard

                if !currentHost.isEmpty {
                    currentSiteCard
                }

                engineGroupCard(title: tr("shield_group_blocking")) {
                    engineToggleRow(
                        icon: "network",
                        title: tr("shield_eng_network"),
                        isOn: $appState.settings.adBlockEnabled
                    )
                    NVDivider().padding(.leading, 50)
                    engineToggleRow(
                        icon: "sparkles.rectangle.stack",
                        title: tr("shield_eng_cosmetic"),
                        subtitle: tr("shield_eng_cosmetic_sub"),
                        isOn: $appState.settings.cosmeticFilteringEnabled
                    )
                    NVDivider().padding(.leading, 50)
                    engineToggleRow(
                        icon: "rectangle.on.rectangle.slash",
                        title: tr("shield_eng_popup"),
                        isOn: $appState.settings.popupBlockerEnabled
                    )
                    NVDivider().padding(.leading, 50)
                    engineToggleRow(
                        icon: "arrow.uturn.right",
                        title: tr("redirect_prompt_toggle"),
                        isOn: $appState.settings.redirectPromptEnabled
                    )
                }

                engineGroupCard(title: tr("shield_group_privacy")) {
                    engineToggleRow(
                        icon: "link",
                        title: tr("shield_eng_tracking"),
                        isOn: $appState.settings.trackingParamRemovalEnabled
                    )
                    NVDivider().padding(.leading, 50)
                    engineToggleRow(
                        icon: "nosign",
                        title: tr("shield_eng_cookies"),
                        isOn: $appState.settings.blockThirdPartyCookies
                    )
                    NVDivider().padding(.leading, 50)
                    engineToggleRow(
                        icon: "checkmark.shield",
                        title: tr("shield_eng_safebrowsing"),
                        isOn: $appState.settings.safeBrowsingEnabled
                    )
                    NVDivider().padding(.leading, 50)
                    engineToggleRow(
                        icon: "doc.on.clipboard",
                        title: tr("shield_eng_clipboard"),
                        isOn: $appState.settings.clipboardGuardEnabled
                    )
                    NVDivider().padding(.leading, 50)
                    engineToggleRow(
                        icon: "hand.raised",
                        title: tr("shield_eng_fingerprint"),
                        isOn: $appState.settings.antiFingerprintEnabled
                    )
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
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
    }

    // MARK: Hero Shield Card

    private var heroShieldCard: some View {
        let net = appState.adBlock.blockedNetworkCount
        let cos = appState.adBlock.hiddenCosmeticCount
        let pop = appState.adBlock.blockedPopupCount
        let cln = appState.adBlock.cleanedTrackingURLCount
        let total = appState.adBlock.totalBlockedCount
        let barTotal = max(1, net + cos + pop)

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(shieldOn ? accent.opacity(0.13) : NVColor.pill)
                        .frame(width: 44, height: 44)
                    Image(systemName: shieldOn ? "shield.lefthalf.filled" : "shield.slash")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(shieldOn ? accent : .secondary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(shieldOn ? tr("shield_status_active") : tr("shield_status_paused"))
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("\(appState.adBlock.lastCompiledRuleCount) \(tr("shield_rules_unit"))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Toggle("", isOn: $appState.settings.adBlockEnabled)
                    .labelsHidden()
                    .tint(accent)
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(total)")
                    .font(.system(size: 36, weight: .bold, design: .default).monospacedDigit())
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText())

                Text(tr("blocked"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Spacer()

                if total > 0 || cln > 0 {
                    Button {
                        withAnimation(NVSpring.snappy) {
                            appState.adBlock.resetStats()
                        }
                        HapticsManager.shared.tap()
                    } label: {
                        Text(tr("clear"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(NVColor.pill, in: Capsule())
                    }
                    .buttonStyle(NVSpringButtonStyle(scale: 0.94))
                }
            }

            // Thin single-accent proportional bar
            GeometryReader { geo in
                let activeSegments = [net, cos, pop].filter { $0 > 0 }.count
                let availW = max(0, geo.size.width - CGFloat(max(0, activeSegments - 1)) * 2)
                if total > 0 && availW > 0 {
                    HStack(spacing: 2) {
                        if net > 0 {
                            Capsule()
                                .fill(shieldOn ? accent : Color.secondary.opacity(0.45))
                                .frame(width: min(availW, max(6, availW * CGFloat(net) / CGFloat(barTotal))))
                        }
                        if cos > 0 {
                            Capsule()
                                .fill(shieldOn ? accent.opacity(0.52) : Color.secondary.opacity(0.28))
                                .frame(width: min(availW, max(6, availW * CGFloat(cos) / CGFloat(barTotal))))
                        }
                        if pop > 0 {
                            Capsule()
                                .fill(Color.primary.opacity(0.26))
                                .frame(width: min(availW, max(6, availW * CGFloat(pop) / CGFloat(barTotal))))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Capsule()
                        .fill(NVColor.pill)
                }
            }
            .frame(height: 6)

            // 2x2 clean stat tiles
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                statTile(value: net, label: tr("shield_stats_network"), dotColor: shieldOn ? accent : .secondary.opacity(0.5))
                statTile(value: cos, label: tr("shield_stats_hidden"), dotColor: shieldOn ? accent.opacity(0.52) : .secondary.opacity(0.32))
                statTile(value: cln, label: tr("shield_stats_cleaned"), dotColor: .secondary.opacity(0.5))
                statTile(value: pop, label: tr("shield_stats_popups"), dotColor: .primary.opacity(0.35))
            }
        }
        .padding(16)
        .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.card, style: .continuous))
    }

    private func statTile(value: Int, label: String, dotColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 7, height: 7)
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text("\(value)")
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(.primary)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(NVColor.canvas, in: RoundedRectangle(cornerRadius: NVRadius.tile, style: .continuous))
    }

    // MARK: AdGuard Lite OTA Card

    private var adGuardOTACard: some View {
        let isOTA = appState.adGuardUpdater.sourceKind == .ota
        let isVerified = isOTA && appState.adGuardUpdater.isVerifiedSignature
        let hasBackup = appState.adGuardUpdater.hasPreviousBackup

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                NVRowIcon(symbol: "bolt.shield", tint: accent, size: 18, boxWidth: 22)
                Text(tr("shield_ota_title"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer(minLength: 6)

                if isVerified {
                    HStack(spacing: 3) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 11))
                        Text("Ed25519")
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(accent.opacity(0.11), in: Capsule())
                }
            }

            HStack(spacing: 8) {
                Text("v\(appState.adGuardUpdater.activeVersion)")
                    .font(.title3.weight(.bold).monospacedDigit())
                    .foregroundStyle(.primary)

                Text(isOTA ? tr("shield_ota_source_ota") : tr("shield_ota_source_bundle"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(NVColor.pill, in: Capsule())

                Spacer()

                if let checked = appState.adGuardUpdater.lastCheckedAt, appState.adGuardUpdater.lastError == nil {
                    Text("\(tr("shield_ota_checked_at")) \(checked.formatted(date: .omitted, time: .shortened))")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                } else if appState.adGuardUpdater.lastError == nil {
                    Text(tr("shield_ota_never"))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }

            if let rawError = appState.adGuardUpdater.lastError {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.orange)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(friendlyOTAError(rawError))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                        Text(tr("shield_ota_err_using_local"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            HStack(spacing: 10) {
                Button {
                    Task {
                        let updated = await webManager.checkAndApplyAdGuardOTA(force: true)
                        if updated {
                            appState.showToast("\(tr("shield_ota_updated")) v\(appState.adGuardUpdater.activeVersion)")
                            HapticsManager.shared.success()
                        } else if let err = appState.adGuardUpdater.lastError {
                            appState.showToast(friendlyOTAError(err))
                        } else {
                            appState.showToast(tr("shield_ota_up_to_date"))
                        }
                    }
                } label: {
                    HStack(spacing: 7) {
                        if appState.adGuardUpdater.isUpdating {
                            ProgressView()
                                .tint(.white)
                                .scaleEffect(0.8)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        Text(appState.adGuardUpdater.isUpdating ? tr("shield_ota_checking") : tr("shield_ota_check"))
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .background(accent, in: Capsule())
                }
                .buttonStyle(NVSpringButtonStyle(scale: 0.97))
                .disabled(appState.adGuardUpdater.isUpdating)

                if hasBackup || isOTA {
                    Menu {
                        if hasBackup {
                            Button {
                                if appState.adGuardUpdater.rollbackToPrevious() {
                                    webManager.syncUserscriptsToOpenTabs()
                                    appState.showToast("v\(appState.adGuardUpdater.activeVersion)")
                                }
                            } label: {
                                Label(tr("shield_ota_rollback"), systemImage: "arrow.uturn.backward")
                            }
                        }
                        if isOTA {
                            Button(role: .destructive) {
                                appState.adGuardUpdater.resetToBundled()
                                webManager.syncUserscriptsToOpenTabs()
                                appState.showToast("v\(appState.adGuardUpdater.activeVersion)")
                            } label: {
                                Label(tr("shield_ota_reset"), systemImage: "arrow.counterclockwise")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 44, height: 42)
                            .background(NVColor.pill, in: Capsule())
                    }
                    .buttonStyle(NVSpringButtonStyle(scale: 0.94))
                }
            }
        }
        .padding(16)
        .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.card, style: .continuous))
    }

    private func friendlyOTAError(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("HTTP 5") {
            return "\(tr("shield_ota_err_server")) (\(trimmed))"
        }
        if trimmed.localizedCaseInsensitiveContains("timed out")
            || trimmed.localizedCaseInsensitiveContains("offline")
            || trimmed.localizedCaseInsensitiveContains("network")
            || trimmed.localizedCaseInsensitiveContains("connect") {
            return tr("shield_ota_err_network")
        }
        return trimmed
    }

    // MARK: Current Site Card

    private var currentSiteCard: some View {
        let prof = appState.profile(forDomain: currentHost)
        let siteURL = appState.activeTab?.urlString ?? "https://\(currentHost)"

        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                WebsiteFaviconView(urlString: siteURL, size: 28, tint: accent)
                    .frame(width: 36, height: 36)
                    .background(NVColor.canvas, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(currentHost)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(prof.adBlockEnabled ? tr("shield_site_active") : tr("shield_site_paused"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Toggle("", isOn: Binding(
                    get: { prof.adBlockEnabled },
                    set: { enabled in
                        var updated = prof
                        updated.adBlockEnabled = enabled
                        appState.upsertProfile(updated)
                        webManager.reload()
                    }
                ))
                .labelsHidden()
                .tint(accent)
            }

            HStack(spacing: 10) {
                Button {
                    dismiss()
                    webManager.startElementPicker()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "eyedropper")
                            .font(.system(size: 13, weight: .medium))
                        Text(tr("element_picker"))
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .background(NVColor.pill, in: Capsule())
                }
                .buttonStyle(NVSpringButtonStyle(scale: 0.96))

                Button(role: .destructive) {
                    Task {
                        await appState.privacy.clearWebsiteData(forDomain: currentHost)
                        appState.showToast(tr("cache_cleared_toast"))
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "trash")
                            .font(.system(size: 13, weight: .medium))
                        Text(tr("shield_clear_site_data"))
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .background(Color.red.opacity(0.09), in: Capsule())
                }
                .buttonStyle(NVSpringButtonStyle(scale: 0.96))
            }
        }
        .padding(16)
        .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.card, style: .continuous))
    }

    // MARK: Engine Toggle Cards

    private func engineGroupCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .padding(.horizontal, 6)

            VStack(spacing: 0) {
                content()
            }
            .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.card, style: .continuous))
        }
    }

    private func engineToggleRow(icon: String, title: String, subtitle: String? = nil, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 12) {
                NVRowIcon(symbol: icon, tint: .secondary, size: 16, boxWidth: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .tint(accent)
        .padding(.horizontal, 16)
        .padding(.vertical, subtitle == nil ? 12 : 10)
    }

    // MARK: - Rules Tab

    private var rulesSection: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(tr("shield_rules_add"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)

                    HStack(spacing: 8) {
                        TextField("||ads.example.com^ or ##.banner", text: $newRuleText)
                            .font(.subheadline.monospaced())
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(.horizontal, 14)
                            .frame(height: 40)
                            .background(NVColor.canvas, in: Capsule())

                        Button {
                            let r = newRuleText.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !r.isEmpty {
                                withAnimation(NVSpring.snappy) {
                                    appState.adBlock.customRules.insert(r, at: 0)
                                }
                                newRuleText = ""
                                appState.saveState()
                                HapticsManager.shared.success()
                                Task { await appState.adBlock.compileRules(disabledDomains: appState.disabledAdBlockDomains) }
                            }
                        } label: {
                            Text(tr("shield_rules_add_btn"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 16)
                                .frame(height: 40)
                                .background(accent, in: Capsule())
                        }
                        .buttonStyle(NVSpringButtonStyle(scale: 0.95))
                    }
                }
                .padding(16)
                .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.card, style: .continuous))

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(tr("shield_rules_custom"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textCase(.uppercase)
                        Spacer()
                        Text("\(appState.adBlock.customRules.count)")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(NVColor.pill, in: Capsule())
                    }
                    .padding(.horizontal, 6)

                    if appState.adBlock.customRules.isEmpty {
                        Text(tr("shield_rules_empty"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 28)
                            .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.card, style: .continuous))
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(appState.adBlock.customRules.enumerated()), id: \.offset) { idx, rule in
                                HStack(spacing: 10) {
                                    Text(rule)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.primary)
                                        .lineLimit(2)
                                    Spacer()
                                    Button {
                                        guard idx < appState.adBlock.customRules.count else { return }
                                        withAnimation(NVSpring.snappy) {
                                            appState.adBlock.customRules.remove(at: idx)
                                        }
                                        appState.saveState()
                                        Task { await appState.adBlock.compileRules(disabledDomains: appState.disabledAdBlockDomains) }
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 13))
                                            .foregroundStyle(.secondary)
                                            .frame(width: 30, height: 30)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)

                                if idx < appState.adBlock.customRules.count - 1 {
                                    NVDivider().padding(.leading, 16)
                                }
                            }
                        }
                        .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.card, style: .continuous))
                    }
                }

                if !currentHost.isEmpty {
                    let selectors = appState.profile(forDomain: currentHost).elementHidingSelectors
                    VStack(alignment: .leading, spacing: 8) {
                        Text(currentHost)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)

                        if selectors.isEmpty {
                            Text(tr("shield_rules_hidden_empty"))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 22)
                                .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.card, style: .continuous))
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(selectors.enumerated()), id: \.offset) { idx, sel in
                                    HStack(spacing: 10) {
                                        Text(sel)
                                            .font(.caption.monospaced())
                                            .lineLimit(2)
                                        Spacer()
                                        Button {
                                            var prof = appState.profile(forDomain: currentHost)
                                            guard idx < prof.elementHidingSelectors.count else { return }
                                            prof.elementHidingSelectors.remove(at: idx)
                                            appState.upsertProfile(prof)
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.system(size: 13))
                                                .foregroundStyle(.secondary)
                                                .frame(width: 30, height: 30)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)

                                    if idx < selectors.count - 1 {
                                        NVDivider().padding(.leading, 16)
                                    }
                                }
                            }
                            .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.card, style: .continuous))
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
    }

    // MARK: - Filter Lists Tab

    private var listsSection: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr("shield_lists_active_rules"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text("\(appState.adBlock.lastCompiledRuleCount)")
                                .font(.title2.weight(.bold).monospacedDigit())
                                .foregroundStyle(.primary)
                        }
                        Spacer()
                        if appState.adBlock.isCompiling {
                            ProgressView()
                        }
                    }

                    HStack(spacing: 10) {
                        Button {
                            Task {
                                await appState.adBlock.updateRemoteFilterLists()
                                appState.showToast(tr("shield_lists_updated_toast"))
                                HapticsManager.shared.success()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 13, weight: .semibold))
                                Text(tr("shield_lists_update"))
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .background(accent, in: Capsule())
                        }
                        .buttonStyle(NVSpringButtonStyle(scale: 0.97))

                        Button {
                            showAddListAlert = true
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "plus")
                                    .font(.system(size: 13, weight: .semibold))
                                Text(tr("shield_lists_add_url"))
                                    .font(.subheadline.weight(.medium))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 16)
                            .frame(height: 40)
                            .background(NVColor.pill, in: Capsule())
                        }
                        .buttonStyle(NVSpringButtonStyle(scale: 0.96))
                    }
                }
                .padding(16)
                .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.card, style: .continuous))

                VStack(alignment: .leading, spacing: 8) {
                    Text(tr("shield_lists_subscribed"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                        .padding(.horizontal, 6)

                    VStack(spacing: 0) {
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
                                    Text(list.name)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                    if let updated = list.lastUpdated {
                                        Text("\(list.ruleCount) \(tr("shield_rules_unit")) · \(updated.formatted(date: .abbreviated, time: .shortened))")
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    } else {
                                        Text(tr("shield_lists_not_downloaded"))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .tint(accent)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)

                            if idx < appState.adBlock.filterLists.count - 1 {
                                NVDivider().padding(.leading, 16)
                            }
                        }
                    }
                    .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.card, style: .continuous))
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
    }

    // MARK: - Log Tab

    private var logSection: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                if appState.adBlock.filteringLog.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "shield")
                            .font(.system(size: 30, weight: .light))
                            .foregroundStyle(.secondary)
                            .frame(width: 60, height: 60)
                            .background(NVColor.pill, in: Circle())
                        Text(tr("shield_log_empty_title"))
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text(tr("shield_log_empty_desc"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 48)
                    .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.card, style: .continuous))
                } else {
                    HStack {
                        Text("\(appState.adBlock.filteringLog.count) \(tr("shield_log_count"))")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            withAnimation(NVSpring.snappy) {
                                appState.adBlock.filteringLog.removeAll()
                            }
                            HapticsManager.shared.tap()
                        } label: {
                            Text(tr("shield_log_clear"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(NVColor.pill, in: Capsule())
                        }
                        .buttonStyle(NVSpringButtonStyle(scale: 0.94))
                    }
                    .padding(.horizontal, 4)

                    VStack(spacing: 0) {
                        ForEach(Array(appState.adBlock.filteringLog.enumerated()), id: \.element.id) { idx, entry in
                            let tone = badgeColor(for: entry.action)
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(tone)
                                        .frame(width: 6, height: 6)
                                    Text(entry.action.rawValue)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(tone)
                                    Text(entry.reason)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(entry.timestamp.formatted(date: .omitted, time: .standard))
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.tertiary)
                                }
                                Text(entry.target)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)

                            if idx < appState.adBlock.filteringLog.count - 1 {
                                NVDivider().padding(.leading, 14)
                            }
                        }
                    }
                    .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.card, style: .continuous))
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
    }

    private func badgeColor(for action: FilteringLogEntry.ActionKind) -> Color {
        switch action {
        case .blocked: return .red
        case .cosmetic: return .orange
        case .cleaned: return accent
        case .allowed: return .green
        }
    }
}
