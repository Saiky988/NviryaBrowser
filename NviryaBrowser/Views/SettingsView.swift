import SwiftUI
import PhotosUI

struct SettingsView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showImportConfigAlert: Bool = false
    @State private var importConfigJSON: String = ""
    @State private var dohTestResult: String = ""
    @State private var isTestingDoH: Bool = false
    @State private var showPCRestartAlert: Bool = false

    private var lang: AppLanguage { appState.settings.language }
    private func tr(_ key: String) -> String { L10n.t(key, lang: lang) }

    private var appVersionDisplay: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.2.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "12"
        return "\(short) (\(build))"
    }

    var body: some View {
        NavigationStack {
            List {
                // Brand Banner Header
                Section {
                    HStack(spacing: 14) {
                        Image("LaunchLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 52, height: 52)
                            .padding(6)
                            .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Nvirya Browser")
                                .font(.headline)
                            Text("iOS Native · v\(appVersionDisplay)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 4)
                }

                // General & i18n Language (VI / EN / ZH)
                Section(tr("general")) {
                    Picker(selection: $appState.settings.language) {
                        ForEach(AppLanguage.allCases) { l in
                            Text(l.displayName).tag(l)
                        }
                    } label: {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "globe", color: .blue)
                            Text(tr("language"))
                        }
                    }

                    Picker(selection: $appState.settings.searchEngine) {
                        ForEach(SearchEngine.allCases) { eng in
                            Text(eng.rawValue).tag(eng)
                        }
                    } label: {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "magnifyingglass", color: .indigo)
                            Text(tr("search_engine"))
                        }
                    }

                    if appState.settings.searchEngine == .custom {
                        TextField("https://example.com/search?q={q}", text: $appState.settings.customSearchTemplate)
                            .font(.caption.monospaced())
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    Toggle(isOn: $appState.settings.searchSuggestionsEnabled) {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "text.magnifyingglass", color: .teal)
                            Text(tr("search_suggestions"))
                        }
                    }

                    Picker(selection: $appState.settings.autoNewTabIntervalMinutes) {
                        Text(tr("auto_new_tab_off")).tag(0)
                        Text(tr("auto_new_tab_30")).tag(30)
                        Text(tr("auto_new_tab_45")).tag(45)
                        Text(tr("auto_new_tab_60")).tag(60)
                    } label: {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "timer", color: .green)
                            Text(tr("auto_new_tab"))
                        }
                    }
                }

                // Appearance & Start Page
                Section(tr("appearance")) {
                    Picker(selection: $appState.settings.theme) {
                        ForEach(ThemePreference.allCases) { t in
                            Text(t.rawValue).tag(t)
                        }
                    } label: {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "circle.lefthalf.filled", color: .purple)
                            Text(tr("theme"))
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "paintpalette.fill", color: appState.settings.accent.color)
                            Text(tr("accent_color"))
                        }
                        HStack(spacing: 12) {
                            ForEach(AccentPreset.allCases) { preset in
                                Button {
                                    withAnimation(NVSpring.bouncy) {
                                        appState.settings.accent = preset
                                        appState.saveState()
                                    }
                                    HapticsManager.shared.select()
                                } label: {
                                    Circle()
                                        .fill(preset.color)
                                        .frame(width: 28, height: 28)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(Color.primary, lineWidth: appState.settings.accent == preset ? 2.5 : 0)
                                                .padding(-3)
                                        )
                                }
                                .buttonStyle(NVSpringButtonStyle())
                            }
                        }
                        .padding(.leading, 40)
                    }
                    .padding(.vertical, 4)

                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "photo.fill", color: .pink)
                            Text(tr("choose_bg"))
                                .foregroundStyle(.primary)
                        }
                    }

                    if appState.homeBackgroundImage != nil {
                        Button(role: .destructive) {
                            appState.saveHomeBackground(nil)
                        } label: {
                            HStack(spacing: 12) {
                                NVSettingsIcon(symbol: "trash.fill", color: .red)
                                Text(tr("remove_bg"))
                            }
                        }
                    }
                }

                // Browser Desktop Mode (PC Scale + Landscape) & Layout
                Section(tr("layout_feel")) {
                    Toggle(isOn: Binding(
                        get: { appState.settings.isDesktopWindowMode },
                        set: { newVal in
                            appState.settings.isDesktopWindowMode = newVal
                            OrientationManager.applyDesktopMode(newVal)
                            webManager.applyDesktopViewportScale(enabled: newVal, zoom: appState.settings.desktopPageZoom)
                            appState.saveState()
                            showPCRestartAlert = true
                        }
                    )) {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "desktopcomputer", color: .cyan)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(tr("desktop_mode"))
                                Text(tr("pc_mode_desc"))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    if appState.settings.isDesktopWindowMode {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(tr("desktop_scale"))
                                    .font(.subheadline)
                                Spacer()
                                Text("\(Int(appState.settings.desktopPageZoom * 100))%")
                                    .font(.subheadline.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(appState.settings.accent.color)
                            }
                            Slider(value: $appState.settings.desktopPageZoom, in: 0.50...3.00, step: 0.05) { editing in
                                if !editing {
                                    webManager.applyDesktopViewportScale(enabled: true, zoom: appState.settings.desktopPageZoom)
                                    appState.saveState()
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }

                    Picker(selection: $appState.settings.toolbarPosition) {
                        ForEach(ToolbarPosition.allCases) { pos in
                            Text(pos.rawValue).tag(pos)
                        }
                    } label: {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "dock.rectangle", color: .blue)
                            Text(tr("address_bar_pos"))
                        }
                    }

                    Toggle(isOn: $appState.settings.toolbarAutoHide) {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "arrow.up.and.down", color: .orange)
                            Text(tr("auto_hide_bar"))
                        }
                    }

                    Toggle(isOn: $appState.settings.showFloatingActionButton) {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "command", color: .mint)
                            Text(tr("fab_toggle"))
                        }
                    }

                    Toggle(isOn: $appState.settings.showDevToolsFloatingButton) {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "hammer.fill", color: .gray)
                            Text(tr("devtools_fab"))
                        }
                    }

                    Toggle(isOn: $appState.settings.hapticsEnabled) {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "iphone.radiowaves.left.and.right", color: .green)
                            Text(tr("haptics"))
                        }
                    }

                    NavigationLink {
                        ToolbarCustomizerView()
                    } label: {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "slider.horizontal.3", color: .indigo)
                            Text(tr("customize_toolbar"))
                        }
                    }
                }

                // Background Execution (YouTube Background Audio & Countdown Keep-Alive)
                Section {
                    Toggle(isOn: $appState.settings.backgroundKeepAliveEnabled) {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "waveform.circle.fill", color: .purple)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tr("bg_keep_alive"))
                                Text(tr("bg_keep_alive_desc"))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    if appState.settings.backgroundKeepAliveEnabled {
                        Picker(selection: $appState.settings.maxBackgroundActiveTabs) {
                            ForEach([1, 2, 3, 5, 8, 10], id: \.self) { count in
                                Text("\(count) \(tr("bg_tabs_unit"))").tag(count)
                            }
                        } label: {
                            HStack(spacing: 12) {
                                NVSettingsIcon(symbol: "square.stack.3d.up.fill", color: .indigo)
                                Text(tr("bg_max_tabs"))
                            }
                        }
                    }
                } header: {
                    Text(tr("bg_section"))
                }

                // Privacy & Security (Working Quad9 + AdGuard RFC 8484 DoH!)
                Section(tr("privacy_security")) {
                    NavigationLink {
                        CacheDataManagerView()
                    } label: {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "internaldrive.fill", color: .cyan)
                            Text(tr("cache_data_nav"))
                        }
                    }

                    NavigationLink {
                        UserscriptManagerView(isEmbeddedInNavigation: true)
                    } label: {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "scroll.fill", color: .indigo)
                            Text(tr("userscripts_nav"))
                            Spacer()
                            let activeCount = appState.userscripts.filter { $0.isEnabled }.count
                            if activeCount > 0 {
                                Text("\(activeCount)")
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    Toggle(isOn: $appState.settings.redirectPromptEnabled) {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "arrow.uturn.right.circle.fill", color: .orange)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(tr("redirect_prompt_toggle"))
                                Text(tr("redirect_prompt_desc"))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    Toggle(isOn: $appState.settings.lockPrivateTabsWithFaceID) {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "faceid", color: .green)
                            Text(tr("faceid_private"))
                        }
                    }

                    Toggle(isOn: $appState.settings.autoClearOnExit) {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "flame.fill", color: .orange)
                            Text(tr("autoclear_exit"))
                        }
                    }

                    Picker(selection: $appState.settings.dohProvider) {
                        ForEach(DoHProvider.allCases) { p in
                            Text(p.rawValue).tag(p)
                        }
                    } label: {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "network.badge.shield.half.filled", color: .blue)
                            Text(tr("doh_label"))
                        }
                    }

                    Button {
                        Task {
                            isTestingDoH = true
                            let ips = await appState.privacy.resolveDomainViaDoH(domain: "apple.com", provider: appState.settings.dohProvider)
                            isTestingDoH = false
                            dohTestResult = ips.isEmpty ? "No response" : "apple.com → \(ips.first!)"
                        }
                    } label: {
                        HStack {
                            Text(tr("test_doh"))
                            Spacer()
                            if isTestingDoH {
                                ProgressView()
                            } else if !dohTestResult.isEmpty {
                                Text(dohTestResult)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    Button(role: .destructive) {
                        Task {
                            await appState.privacy.clearAllWebsiteData()
                            appState.history.removeAll()
                            appState.saveState()
                            appState.showToast("All browsing data cleared")
                        }
                    } label: {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "trash.fill", color: .red)
                            Text(tr("clear_all_data"))
                        }
                    }
                }

                // Backup & Portable Config
                Section(tr("backup_section")) {
                    Button {
                        if let json = appState.exportPortableConfigJSON(),
                           let data = json.data(using: .utf8) {
                            _ = appState.downloads.saveExportedData(data, filename: "nvirya_config_backup.json", mime: "application/json")
                            appState.copyToClipboard(json, sourceHost: "nvirya")
                            appState.showToast("Config exported to Downloads & copied")
                        }
                    } label: {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "square.and.arrow.up", color: .blue)
                            Text(tr("export_config"))
                        }
                    }

                    Button {
                        showImportConfigAlert = true
                    } label: {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "square.and.arrow.down", color: .teal)
                            Text(tr("restore_config"))
                        }
                    }
                }

                // About Section (No Bundle ID, includes Privacy Notice & Terms of Use)
                Section(tr("about")) {
                    LabeledContent(tr("developer"), value: "Saiky988 (Tuấn Khang)")
                    Link(destination: URL(string: "mailto:support@nvirya.com")!) {
                        LabeledContent(tr("support"), value: "support@nvirya.com")
                    }
                    LabeledContent(tr("version"), value: appVersionDisplay)
                    NavigationLink {
                        PrivacyNoticeDocumentView()
                    } label: {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "hand.raised.fill", color: .blue)
                            Text(tr("privacy_notice"))
                        }
                    }
                    NavigationLink {
                        TermsOfUseDocumentView()
                    } label: {
                        HStack(spacing: 12) {
                            NVSettingsIcon(symbol: "doc.text.fill", color: .gray)
                            Text(tr("terms_of_use"))
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(tr("settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(tr("done")) {
                        appState.saveState()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onChange(of: appState.settings) { _, newVal in
                HapticsManager.shared.isEnabled = newVal.hapticsEnabled
                appState.saveState()
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                Task {
                    if let data = try? await newItem?.loadTransferable(type: Data.self),
                       let uiImg = UIImage(data: data) {
                        appState.saveHomeBackground(uiImg)
                        appState.showToast("Start Page background updated")
                    }
                }
            }
            .alert(tr("pc_restart_title"), isPresented: $showPCRestartAlert) {
                Button(tr("pc_restart_now")) {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        appState.restartInterfaceForPCMode()
                    }
                }
                Button(tr("pc_restart_later"), role: .cancel) {}
            } message: {
                Text(tr("pc_restart_msg"))
            }
            .alert("Restore Portable Config", isPresented: $showImportConfigAlert) {
                TextField("Paste exported JSON", text: $importConfigJSON)
                Button("Restore") {
                    let ok = appState.importPortableConfigJSON(importConfigJSON)
                    appState.showToast(ok ? "Configuration restored" : "Invalid JSON config")
                    importConfigJSON = ""
                }
                Button(tr("cancel"), role: .cancel) {}
            }
        }
    }
}

struct ToolbarCustomizerView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        List {
            Section("Active Buttons (Drag to Reorder)") {
                ForEach(appState.settings.toolbarItems) { item in
                    Label(item.rawValue, systemImage: item.systemImage)
                }
                .onMove { from, to in
                    appState.settings.toolbarItems.move(fromOffsets: from, toOffset: to)
                    appState.saveState()
                }
                .onDelete { offsets in
                    guard appState.settings.toolbarItems.count > 2 else { return }
                    appState.settings.toolbarItems.remove(atOffsets: offsets)
                    appState.saveState()
                }
            }

            Section("Available Buttons") {
                ForEach(ToolbarActionItem.allCases.filter { !appState.settings.toolbarItems.contains($0) }) { item in
                    Button {
                        guard appState.settings.toolbarItems.count < 6 else { return }
                        appState.settings.toolbarItems.append(item)
                        appState.saveState()
                    } label: {
                        Label("Add \(item.rawValue)", systemImage: item.systemImage)
                    }
                }
            }
        }
        .navigationTitle("Toolbar Layout")
        .toolbar { EditButton() }
    }
}


// MARK: - Telegram-Style Cache & Website Data Manager (Interactive Donut Chart)

struct CacheDataManagerView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    private enum StorageCategory: String, CaseIterable, Identifiable {
        case webCache
        case appCache
        case siteData
        case cookies
        case history

        var id: String { rawValue }

        var color: Color {
            switch self {
            case .webCache: return .blue
            case .appCache: return .orange
            case .siteData: return .purple
            case .cookies: return .pink
            case .history: return .teal
            }
        }

        var icon: String {
            switch self {
            case .webCache: return "globe"
            case .appCache: return "photo.stack.fill"
            case .siteData: return "cylinder.split.1x2.fill"
            case .cookies: return "key.fill"
            case .history: return "clock.fill"
            }
        }
    }

    @State private var breakdown = PrivacyManager.StorageBreakdown()
    @State private var records: [PrivacyManager.WebsiteDataRecordItem] = []
    @State private var isLoading: Bool = true
    @State private var searchText: String = ""
    @State private var showConfirmClearAll: Bool = false
    @State private var selectedCategories: Set<StorageCategory> = [.webCache, .appCache]
    @State private var highlightedCategory: StorageCategory? = nil
    @State private var chartAnimated: Bool = false

    private var lang: AppLanguage { appState.settings.language }
    private func tr(_ key: String) -> String { L10n.t(key, lang: lang) }

    private var filteredRecords: [PrivacyManager.WebsiteDataRecordItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return records }
        return records.filter { $0.displayName.lowercased().contains(q) }
    }

    private func bytes(for cat: StorageCategory) -> Int64 {
        switch cat {
        case .webCache: return breakdown.webCacheBytes
        case .appCache: return breakdown.appCacheBytes
        case .siteData: return breakdown.siteDataBytes
        case .cookies: return max(0, Int64(records.filter { $0.dataTypeLabels.contains("Cookies") }.count) * 4096)
        case .history: return breakdown.historyStateBytes
        }
    }

    private func label(for cat: StorageCategory) -> String {
        switch cat {
        case .webCache: return tr("storage_cat_webcache")
        case .appCache: return tr("storage_cat_appcache")
        case .siteData: return tr("storage_cat_sitedata")
        case .cookies: return tr("storage_cat_cookies")
        case .history: return tr("storage_cat_history")
        }
    }

    private var totalChartBytes: Int64 {
        let sum = StorageCategory.allCases.reduce(Int64(0)) { $0 + bytes(for: $1) } + breakdown.downloadsBytes
        return max(1, sum)
    }

    private var selectedClearBytes: Int64 {
        selectedCategories.reduce(Int64(0)) { $0 + bytes(for: $1) }
    }

    private struct DonutSlice: Identifiable {
        let id: String
        let category: StorageCategory?
        let color: Color
        let start: CGFloat
        let end: CGFloat
    }

    private var donutSlices: [DonutSlice] {
        var entries: [(id: String, cat: StorageCategory?, color: Color, val: Int64)] = StorageCategory.allCases.map {
            ($0.rawValue, $0, $0.color, bytes(for: $0))
        }
        if breakdown.downloadsBytes > 0 {
            entries.append(("downloads", nil, .green, breakdown.downloadsBytes))
        }
        let nonZero = entries.filter { $0.val > 0 }
        guard !nonZero.isEmpty else { return [] }
        let rawTotal = CGFloat(nonZero.reduce(Int64(0)) { $0 + $1.val })
        let minVisualFrac: CGFloat = 0.012
        let rawFracs = nonZero.map { max(minVisualFrac, CGFloat($0.val) / rawTotal) }
        let normSum = rawFracs.reduce(0, +)
        let gap: CGFloat = nonZero.count > 1 ? 0.005 : 0

        var cursor: CGFloat = 0
        var result: [DonutSlice] = []
        for (idx, item) in nonZero.enumerated() {
            let frac = rawFracs[idx] / max(0.001, normSum)
            let s = cursor + gap / 2
            let e = min(1.0, cursor + frac - gap / 2)
            if e > s {
                result.append(DonutSlice(id: item.id, category: item.cat, color: item.color, start: s, end: e))
            }
            cursor += frac
        }
        return result
    }

    var body: some View {
        List {
            // Telegram-Style Interactive Donut Chart Header
            Section {
                VStack(spacing: 16) {
                    ZStack {
                        // Subtle track ring
                        Circle()
                            .stroke(Color.secondary.opacity(0.12), lineWidth: 20)
                            .frame(width: 184, height: 184)

                        // Precision geometric slices (lineCap: .butt prevents small-slice bulbous overlap!)
                        ForEach(donutSlices) { slice in
                            let isSelectedSlice = (highlightedCategory == slice.category && highlightedCategory != nil)
                            let isHighlighted = (highlightedCategory == nil) || (highlightedCategory == slice.category)
                            Circle()
                                .trim(from: slice.start, to: chartAnimated ? slice.end : slice.start)
                                .stroke(
                                    slice.color,
                                    style: StrokeStyle(
                                        lineWidth: isSelectedSlice ? 25 : 20,
                                        lineCap: .butt
                                    )
                                )
                                .rotationEffect(.degrees(-90))
                                .frame(width: 184, height: 184)
                                .opacity(isHighlighted ? 1.0 : 0.26)
                                .animation(.spring(response: 0.55, dampingFraction: 0.84), value: chartAnimated)
                                .animation(NVSpring.snappy, value: highlightedCategory)
                        }

                        // Center Total Readout
                        VStack(spacing: 3) {
                            if let hl = highlightedCategory {
                                Text(PrivacyManager.StorageBreakdown.format(bytes(for: hl)))
                                    .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(hl.color)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                Text(label(for: hl))
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .frame(maxWidth: 112)
                            } else {
                                Text(breakdown.formattedTotal)
                                    .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                Text(tr("storage_used"))
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                                Text("\(breakdown.websiteCount) \(tr("cache_sites_count").lowercased())")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .onTapGesture {
                            withAnimation(NVSpring.snappy) { highlightedCategory = nil }
                        }
                    }
                    .padding(.top, 8)

                    // Telegram-Style Primary Clear Selected Button
                    Button {
                        Task { await clearSelectedCategories() }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "sparkles")
                                .font(.subheadline.weight(.semibold))
                            Text("\(tr("storage_clear_selected")) (\(PrivacyManager.StorageBreakdown.format(selectedClearBytes)))")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(
                            selectedCategories.isEmpty ? Color.secondary.opacity(0.35) : appState.settings.accent.color,
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                    }
                    .buttonStyle(NVSpringButtonStyle(scale: 0.98))
                    .disabled(selectedCategories.isEmpty)
                    .padding(.horizontal, 4)
                }
                .padding(.vertical, 6)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
            }

            // Color-Coded Selectable Categories (Telegram Legend + Checkboxes)
            Section {
                ForEach(StorageCategory.allCases) { cat in
                    let isChecked = selectedCategories.contains(cat)
                    let catBytes = bytes(for: cat)
                    let pct = Int((Double(catBytes) / Double(totalChartBytes) * 100).rounded())

                    Button {
                        withAnimation(NVSpring.snappy) {
                            if isChecked {
                                selectedCategories.remove(cat)
                            } else {
                                selectedCategories.insert(cat)
                            }
                            highlightedCategory = cat
                        }
                        HapticsManager.shared.select()
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundStyle(isChecked ? cat.color : cat.color.opacity(0.55))

                            VStack(alignment: .leading, spacing: 1) {
                                Text(label(for: cat))
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                if cat == .webCache {
                                    Text(tr("cache_clear_only_desc"))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }

                            Spacer()

                            VStack(alignment: .trailing, spacing: 1) {
                                Text(PrivacyManager.StorageBreakdown.format(catBytes))
                                    .font(.subheadline.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(.primary)
                                Text("\(pct)%")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                // Downloads Readout Row (not auto-wiped to protect user files)
                HStack(spacing: 12) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(.green)
                    Text(tr("cache_downloads_size"))
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    Text(PrivacyManager.StorageBreakdown.format(breakdown.downloadsBytes))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Button(role: .destructive) {
                    showConfirmClearAll = true
                } label: {
                    HStack(spacing: 12) {
                        NVSettingsIcon(symbol: "trash.fill", color: .red)
                        Text(tr("clear_all_data"))
                    }
                }
            }

            // Per-Website Data Records
            Section(tr("cache_websites_section")) {
                if isLoading {
                    HStack {
                        Spacer()
                        ProgressView()
                        Spacer()
                    }
                    .padding(.vertical, 12)
                } else if filteredRecords.isEmpty {
                    Text(tr("cache_no_sites"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(filteredRecords) { item in
                        HStack(spacing: 10) {
                            WebsiteFaviconView(
                                urlString: "https://\(item.displayName)",
                                fallbackSymbol: "globe",
                                size: 22,
                                tint: appState.settings.accent.color
                            )
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.displayName)
                                    .font(.subheadline.weight(.medium))
                                    .lineLimit(1)
                                HStack(spacing: 4) {
                                    ForEach(item.dataTypeLabels, id: \.self) { badge in
                                        Text(badge)
                                            .font(.system(size: 10, weight: .semibold))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.secondary.opacity(0.14), in: Capsule())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            Spacer()
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                Task {
                                    await appState.privacy.deleteWebsiteDataRecord(item)
                                    await reloadStats()
                                }
                            } label: {
                                Label(tr("clear"), systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(tr("cache_data_title"))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: tr("cache_search_sites"))
        .refreshable {
            await reloadStats()
        }
        .task {
            await reloadStats()
        }
        .alert(tr("clear_all_data"), isPresented: $showConfirmClearAll) {
            Button(tr("cancel"), role: .cancel) {}
            Button(tr("clear"), role: .destructive) {
                Task {
                    await appState.privacy.clearAllWebsiteData()
                    appState.history.removeAll()
                    webManager.thumbnails.removeAll()
                    appState.saveState()
                    appState.showToast(tr("clear_all_data"))
                    await reloadStats()
                }
            }
        }
    }

    private func clearSelectedCategories() async {
        if selectedCategories.contains(.webCache) {
            await appState.privacy.clearCacheOnly()
        }
        if selectedCategories.contains(.appCache) {
            await appState.privacy.clearAppCacheOnly()
            webManager.thumbnails.removeAll()
        }
        if selectedCategories.contains(.cookies) {
            await appState.privacy.clearCookiesOnly()
        }
        if selectedCategories.contains(.siteData) {
            await appState.privacy.clearSiteStorageOnly()
        }
        if selectedCategories.contains(.history) {
            appState.history.removeAll()
            appState.saveState()
        }
        HapticsManager.shared.success()
        appState.showToast(tr("storage_selected_cleared"))
        await reloadStats()
    }

    private func reloadStats() async {
        isLoading = true
        chartAnimated = false
        async let b = appState.privacy.computeStorageBreakdown()
        async let r = appState.privacy.fetchWebsiteDataRecords()
        breakdown = await b
        records = await r
        isLoading = false
        withAnimation(.spring(response: 0.6, dampingFraction: 0.82)) {
            chartAnimated = true
        }
    }
}
