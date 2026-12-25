import SwiftUI
import PhotosUI

struct SettingsView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var pendingWallpaperImage: UIImage?
    @State private var showImportConfigAlert = false
    @State private var importConfigJSON = ""
    @State private var dohTestResult = ""
    @State private var isTestingDoH = false
    @State private var showPCRestartAlert = false

    private var lang: AppLanguage { appState.settings.language }
    private func tr(_ key: String) -> String { L10n.t(key, lang: lang) }

    private var appVersionDisplay: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.1.240"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        NavigationStack {
            List {
                // Quiet General Section
                Section(tr("general")) {
                    Picker(selection: $appState.settings.language) {
                        ForEach(AppLanguage.allCases) { l in
                            Text(l.displayName).tag(l)
                        }
                    } label: {
                        rowLabel(tr("language"), icon: "globe")
                    }

                    Picker(selection: $appState.settings.searchEngine) {
                        ForEach(SearchEngine.allCases) { eng in
                            Text(eng.rawValue).tag(eng)
                        }
                    } label: {
                        rowLabel(tr("search_engine"), icon: "magnifyingglass")
                    }

                    if appState.settings.searchEngine == .custom {
                        TextField("https://example.com/search?q={q}", text: $appState.settings.customSearchTemplate)
                            .font(.caption.monospaced())
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    Toggle(isOn: $appState.settings.searchSuggestionsEnabled) {
                        rowLabel(tr("search_suggestions"), icon: "text.magnifyingglass")
                    }

                    Picker(selection: $appState.settings.autoNewTabIntervalMinutes) {
                        Text(tr("auto_new_tab_off")).tag(0)
                        Text(tr("auto_new_tab_30")).tag(30)
                        Text(tr("auto_new_tab_45")).tag(45)
                        Text(tr("auto_new_tab_60")).tag(60)
                    } label: {
                        rowLabel(tr("auto_new_tab"), icon: "clock")
                    }
                }

                // Appearance
                Section(tr("appearance")) {
                    Picker(selection: $appState.settings.theme) {
                        ForEach(ThemePreference.allCases) { t in
                            Text(t.localizedName(lang)).tag(t)
                        }
                    } label: {
                        rowLabel(tr("theme"), icon: "circle.lefthalf.filled")
                    }

                    HStack {
                        rowLabel(tr("accent_color"), icon: "paintpalette")
                        Spacer()
                        HStack(spacing: 10) {
                            ForEach(AccentPreset.allCases) { preset in
                                let selected = appState.settings.accent == preset
                                Button {
                                    withAnimation(NVSpring.snappy) {
                                        appState.settings.accent = preset
                                        appState.saveState()
                                    }
                                    HapticsManager.shared.select()
                                } label: {
                                    Circle()
                                        .fill(preset.color)
                                        .frame(width: 22, height: 22)
                                        .overlay {
                                            if selected {
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 10, weight: .bold))
                                                    .foregroundStyle(.white)
                                            }
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        rowLabel(tr("choose_bg"), icon: "photo")
                            .foregroundStyle(.primary)
                    }

                    if appState.homeBackgroundImage != nil {
                        Button(role: .destructive) {
                            appState.saveHomeBackground(nil)
                        } label: {
                            HStack(spacing: 12) {
                                NVRowIcon(symbol: "trash", tint: .red)
                                Text(tr("remove_bg"))
                            }
                        }
                    }
                }

                // Layout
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
                        rowLabel(tr("desktop_mode"), icon: "desktopcomputer")
                    }

                    if appState.settings.isDesktopWindowMode {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(tr("desktop_scale")).font(.subheadline)
                                Spacer()
                                Text("\(Int(appState.settings.desktopPageZoom * 100))%")
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Slider(value: $appState.settings.desktopPageZoom, in: 0.50...3.00, step: 0.05) { editing in
                                if !editing {
                                    webManager.applyDesktopViewportScale(enabled: true, zoom: appState.settings.desktopPageZoom)
                                    appState.saveState()
                                }
                            }
                        }
                    }

                    Picker(selection: $appState.settings.toolbarPosition) {
                        ForEach(ToolbarPosition.allCases) { pos in
                            Text(pos.localizedName(lang)).tag(pos)
                        }
                    } label: {
                        rowLabel(tr("address_bar_pos"), icon: "dock.rectangle")
                    }

                    Toggle(isOn: $appState.settings.toolbarAutoHide) {
                        rowLabel(tr("auto_hide_bar"), icon: "arrow.up.and.down")
                    }

                    Toggle(isOn: $appState.settings.showFloatingActionButton) {
                        rowLabel(tr("fab_toggle"), icon: "command")
                    }

                    Toggle(isOn: $appState.settings.showDevToolsFloatingButton) {
                        rowLabel(tr("devtools_fab"), icon: "hammer")
                    }

                    Toggle(isOn: $appState.settings.hapticsEnabled) {
                        rowLabel(tr("haptics"), icon: "iphone.radiowaves.left.and.right")
                    }

                    NavigationLink {
                        ToolbarCustomizerView()
                    } label: {
                        rowLabel(tr("customize_toolbar"), icon: "slider.horizontal.3")
                    }
                }

                // Background & Memory
                Section(tr("bg_section")) {
                    Toggle(isOn: $appState.settings.backgroundKeepAliveEnabled) {
                        rowLabel(tr("bg_keep_alive"), icon: "waveform")
                    }

                    if appState.settings.backgroundKeepAliveEnabled {
                        Picker(selection: $appState.settings.maxBackgroundActiveTabs) {
                            ForEach([1, 2, 3, 5, 8, 10], id: \.self) { count in
                                Text("\(count) \(tr("bg_tabs_unit"))").tag(count)
                            }
                        } label: {
                            rowLabel(tr("bg_max_tabs"), icon: "square.stack")
                        }
                    }

                    Picker(selection: $appState.settings.tabSleepTimeoutMinutes) {
                        Text(tr("tab_sleep_off")).tag(0)
                        Text(tr("tab_sleep_5")).tag(5)
                        Text(tr("tab_sleep_15")).tag(15)
                        Text(tr("tab_sleep_30")).tag(30)
                        Text(tr("tab_sleep_60")).tag(60)
                    } label: {
                        rowLabel(tr("tab_sleep"), icon: "moon.zzz")
                    }
                }

                // Privacy & Security
                Section(tr("privacy_security")) {
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                            appState.activeSheet = .adBlock
                        }
                    } label: {
                        HStack {
                            rowLabel(tr("shield_ota_title"), icon: "shield.lefthalf.filled")
                            Spacer()
                            Text("v\(appState.adGuardUpdater.activeVersion)")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        CacheDataManagerView()
                    } label: {
                        rowLabel(tr("cache_data_nav"), icon: "internaldrive")
                    }

                    NavigationLink {
                        UserscriptManagerView(isEmbeddedInNavigation: true)
                    } label: {
                        rowLabel(tr("userscripts_nav"), icon: "scroll")
                    }

                    Toggle(isOn: $appState.settings.redirectPromptEnabled) {
                        rowLabel(tr("redirect_prompt_toggle"), icon: "arrow.uturn.right")
                    }

                    Toggle(isOn: $appState.settings.lockPrivateTabsWithFaceID) {
                        rowLabel(tr("faceid_private"), icon: "faceid")
                    }

                    Toggle(isOn: $appState.settings.autoClearOnExit) {
                        rowLabel(tr("autoclear_exit"), icon: "flame")
                    }

                    Picker(selection: $appState.settings.dohProvider) {
                        ForEach(DoHProvider.allCases) { doh in
                            Text(doh.rawValue).tag(doh)
                        }
                    } label: {
                        rowLabel(tr("doh_label"), icon: "network")
                    }

                    if appState.settings.dohProvider != .system {
                        Button {
                            Task { await testDoH() }
                        } label: {
                            HStack {
                                rowLabel(tr("test_doh"), icon: "checkmark.shield")
                                Spacer()
                                if isTestingDoH {
                                    ProgressView().controlSize(.small)
                                } else if !dohTestResult.isEmpty {
                                    Text(dohTestResult)
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(dohTestResult.hasPrefix("OK") ? Color.green : Color.red)
                                }
                            }
                        }
                    }

                    Button(role: .destructive) {
                        Task {
                            await appState.privacy.clearAllWebsiteData()
                            appState.history.removeAll()
                            appState.saveState()
                            appState.showToast(tr("cache_cleared_toast"))
                        }
                    } label: {
                        HStack(spacing: 12) {
                            NVRowIcon(symbol: "trash", tint: .red)
                            Text(tr("clear_all_data"))
                        }
                    }
                }

                // Backup
                Section(tr("backup_section")) {
                    Button {
                        if let json = appState.exportPortableConfigJSON() {
                            appState.copyToClipboard(json, sourceHost: "nvirya-config")
                            appState.showToast("JSON copied")
                        }
                    } label: {
                        rowLabel(tr("export_config"), icon: "square.and.arrow.up")
                            .foregroundStyle(.primary)
                    }

                    Button {
                        showImportConfigAlert = true
                    } label: {
                        rowLabel(tr("restore_config"), icon: "square.and.arrow.down")
                            .foregroundStyle(.primary)
                    }
                }

                // About
                Section(tr("about")) {
                    HStack {
                        Text(tr("version"))
                        Spacer()
                        Text(appVersionDisplay)
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                            appState.activeSheet = .privacyNotice
                        }
                    } label: {
                        rowLabel(tr("privacy_notice"), icon: "hand.raised")
                            .foregroundStyle(.primary)
                    }

                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                            appState.activeSheet = .termsOfUse
                        }
                    } label: {
                        rowLabel(tr("terms_of_use"), icon: "doc.text")
                            .foregroundStyle(.primary)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(NVColor.canvas)
            .navigationTitle(tr("settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(tr("done")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self),
                       let img = UIImage(data: data) {
                        pendingWallpaperImage = img
                    }
                    selectedPhotoItem = nil
                }
            }
            .sheet(isPresented: Binding(
                get: { pendingWallpaperImage != nil },
                set: { if !$0 { pendingWallpaperImage = nil } }
            )) {
                if let img = pendingWallpaperImage {
                    WallpaperPreviewSheet(
                        image: img,
                        dimAmount: appState.settings.homeBackgroundDim,
                        lang: lang,
                        onApply: { dim in
                            appState.settings.homeBackgroundDim = dim
                            appState.saveHomeBackground(img)
                            pendingWallpaperImage = nil
                            HapticsManager.shared.success()
                        },
                        onCancel: {
                            pendingWallpaperImage = nil
                        }
                    )
                }
            }
            .onChange(of: appState.settings) { _, updated in
                HapticsManager.shared.isEnabled = updated.hapticsEnabled
                appState.saveState()
            }
            .alert(tr("pc_restart_title"), isPresented: $showPCRestartAlert) {
                Button(tr("pc_restart_now")) {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                        appState.restartInterfaceForPCMode()
                    }
                }
                Button(tr("pc_restart_later"), role: .cancel) {}
            } message: {
                Text(tr("pc_restart_msg"))
            }
            .alert(tr("restore_config"), isPresented: $showImportConfigAlert) {
                TextField("JSON", text: $importConfigJSON)
                Button("Restore") {
                    let ok = appState.importPortableConfigJSON(importConfigJSON)
                    appState.showToast(ok ? "Restored" : "Invalid JSON")
                    importConfigJSON = ""
                }
                Button(tr("cancel"), role: .cancel) {}
            }
        }
    }

    private func rowLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 12) {
            NVRowIcon(symbol: icon, tint: .secondary)
            Text(title)
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
    }

    private func testDoH() async {
        isTestingDoH = true
        defer { isTestingDoH = false }
        let ips = await appState.privacy.resolveDomainViaDoH(domain: "example.com", provider: appState.settings.dohProvider)
        dohTestResult = ips.isEmpty ? "Failed" : "OK (\(ips.first ?? ""))"
    }
}

struct ToolbarCustomizerView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        List {
            Section("Active Buttons") {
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

            Section("Available") {
                ForEach(ToolbarActionItem.allCases.filter { !appState.settings.toolbarItems.contains($0) }) { item in
                    Button {
                        guard appState.settings.toolbarItems.count < 6 else { return }
                        appState.settings.toolbarItems.append(item)
                        appState.saveState()
                    } label: {
                        Label(item.rawValue, systemImage: item.systemImage)
                    }
                }
            }
        }
        .navigationTitle("Toolbar")
        .toolbar { EditButton() }
    }
}

// MARK: - Storage & Website Data Manager

struct CacheDataManagerView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager

    private enum StorageCategory: String, CaseIterable, Identifiable {
        case webCache, appCache, siteData, cookies, history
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
    }

    @State private var breakdown = PrivacyManager.StorageBreakdown()
    @State private var records: [PrivacyManager.WebsiteDataRecordItem] = []
    @State private var isLoading = true
    @State private var searchText = ""
    @State private var showConfirmClearAll = false
    @State private var selectedCategories: Set<StorageCategory> = [.webCache, .appCache]
    @State private var highlightedCategory: StorageCategory? = nil
    @State private var chartAnimated = false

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
        max(1, StorageCategory.allCases.reduce(Int64(0)) { $0 + bytes(for: $1) } + breakdown.downloadsBytes)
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
        let rawFracs = nonZero.map { max(0.012, CGFloat($0.val) / rawTotal) }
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
            Section {
                VStack(spacing: 16) {
                    ZStack {
                        Circle()
                            .stroke(Color.secondary.opacity(0.12), lineWidth: 18)
                            .frame(width: 176, height: 176)

                        ForEach(donutSlices) { slice in
                            let isSelected = (highlightedCategory == slice.category && highlightedCategory != nil)
                            let isActive = (highlightedCategory == nil) || (highlightedCategory == slice.category)
                            Circle()
                                .trim(from: slice.start, to: chartAnimated ? slice.end : slice.start)
                                .stroke(slice.color, style: StrokeStyle(lineWidth: isSelected ? 22 : 18, lineCap: .butt))
                                .rotationEffect(.degrees(-90))
                                .frame(width: 176, height: 176)
                                .opacity(isActive ? 1.0 : 0.25)
                                .animation(.spring(response: 0.5, dampingFraction: 0.85), value: chartAnimated)
                        }

                        VStack(spacing: 2) {
                            if let hl = highlightedCategory {
                                Text(PrivacyManager.StorageBreakdown.format(bytes(for: hl)))
                                    .font(.system(size: 22, weight: .semibold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(hl.color)
                                Text(label(for: hl))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            } else {
                                Text(breakdown.formattedTotal)
                                    .font(.system(size: 24, weight: .semibold, design: .rounded).monospacedDigit())
                                Text(tr("storage_used"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .onTapGesture { withAnimation(NVSpring.snappy) { highlightedCategory = nil } }
                    }
                    .padding(.top, 6)

                    Button {
                        Task { await clearSelectedCategories() }
                    } label: {
                        Text("\(tr("storage_clear_selected")) (\(PrivacyManager.StorageBreakdown.format(selectedClearBytes)))")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(
                                selectedCategories.isEmpty ? Color.secondary.opacity(0.35) : appState.settings.accent.color,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                    }
                    .buttonStyle(NVSpringButtonStyle(scale: 0.98))
                    .disabled(selectedCategories.isEmpty)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
            }

            // Auto Cache Limit & Optimization Card
            Section(tr("cache_auto_title")) {
                Picker(selection: $appState.settings.cacheLimitMB) {
                    Text("50 MB").tag(50)
                    Text("100 MB").tag(100)
                    Text("200 MB").tag(200)
                    Text("500 MB").tag(500)
                    Text(tr("cache_limit_unlimited")).tag(0)
                } label: {
                    HStack(spacing: 12) {
                        NVRowIcon(symbol: "gauge.with.dots.needle.67percent", tint: .secondary)
                        Text(tr("cache_limit_label"))
                    }
                }
                .onChange(of: appState.settings.cacheLimitMB) { _, newLimit in
                    appState.privacy.applyCacheLimits(limitMB: newLimit)
                    appState.saveState()
                }

                Toggle(isOn: $appState.settings.autoTrimCacheEnabled) {
                    HStack(spacing: 12) {
                        NVRowIcon(symbol: "sparkles", tint: .secondary)
                        Text(tr("cache_auto_trim"))
                    }
                }
                .onChange(of: appState.settings.autoTrimCacheEnabled) { _, _ in
                    appState.saveState()
                }

                if appState.settings.cacheLimitMB > 0 {
                    let cacheMB = Double(breakdown.webCacheBytes + breakdown.appCacheBytes) / (1024 * 1024)
                    let ratio = cacheMB / Double(appState.settings.cacheLimitMB)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(ratio > 0.85 ? tr("cache_near_limit") : tr("cache_within_limit"))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(ratio > 0.85 ? Color.orange : Color.secondary)
                            Spacer()
                            Text(String(format: "%.1f / %d MB", cacheMB, appState.settings.cacheLimitMB))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        ProgressView(value: min(1.0, max(0.0, ratio)))
                            .tint(ratio > 0.85 ? Color.orange : appState.settings.accent.color)
                    }
                    .padding(.vertical, 2)
                }

                Button {
                    Task {
                        await appState.privacy.clearCacheOnly()
                        await appState.privacy.clearAppCacheOnly()
                        webManager.thumbnails.removeAll()
                        appState.showToast(tr("cache_optimized_toast"))
                        await reloadStats()
                    }
                } label: {
                    HStack(spacing: 12) {
                        NVRowIcon(symbol: "bolt.circle", tint: appState.settings.accent.color)
                        Text(tr("cache_optimize_now"))
                            .foregroundStyle(appState.settings.accent.color)
                            .fontWeight(.medium)
                    }
                }
            }

            // Quick Clear by Time Range
            Section(tr("cache_quick_range")) {
                HStack(spacing: 8) {
                    rangeButton(tr("cache_range_1h"), since: Date().addingTimeInterval(-3600))
                    rangeButton(tr("cache_range_24h"), since: Date().addingTimeInterval(-86400))
                    rangeButton(tr("cache_range_7d"), since: Date().addingTimeInterval(-604800))
                    rangeButton(tr("cache_range_all"), since: .distantPast)
                }
                .padding(.vertical, 2)
            }

            Section {
                ForEach(StorageCategory.allCases) { cat in
                    let checked = selectedCategories.contains(cat)
                    let val = bytes(for: cat)
                    let pct = Int((Double(val) / Double(totalChartBytes) * 100).rounded())

                    Button {
                        withAnimation(NVSpring.snappy) {
                            if checked { selectedCategories.remove(cat) } else { selectedCategories.insert(cat) }
                            highlightedCategory = cat
                        }
                        HapticsManager.shared.select()
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 20))
                                .foregroundStyle(checked ? cat.color : Color.secondary.opacity(0.45))

                            Text(label(for: cat))
                                .font(.subheadline)
                                .foregroundStyle(.primary)

                            Spacer()

                            VStack(alignment: .trailing, spacing: 1) {
                                Text(PrivacyManager.StorageBreakdown.format(val))
                                    .font(.subheadline.monospacedDigit())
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

                HStack {
                    NVRowIcon(symbol: "arrow.down.circle", tint: .secondary)
                    Text(tr("cache_downloads_size")).font(.subheadline)
                    Spacer()
                    Text(PrivacyManager.StorageBreakdown.format(breakdown.downloadsBytes))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Button(role: .destructive) {
                    showConfirmClearAll = true
                } label: {
                    HStack(spacing: 12) {
                        NVRowIcon(symbol: "trash", tint: .red)
                        Text(tr("clear_all_data"))
                    }
                }
            }

            Section(tr("cache_websites_section")) {
                if isLoading {
                    HStack { Spacer(); ProgressView(); Spacer() }
                } else if filteredRecords.isEmpty {
                    Text(tr("cache_no_sites")).font(.subheadline).foregroundStyle(.secondary)
                } else {
                    ForEach(filteredRecords) { item in
                        HStack(spacing: 10) {
                            WebsiteFaviconView(urlString: "https://\(item.displayName)", size: 20, tint: .secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.displayName).font(.subheadline).lineLimit(1)
                                Text(item.dataTypeLabels.joined(separator: " · "))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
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
        .refreshable { await reloadStats() }
        .task { await reloadStats() }
        .alert(tr("clear_all_data"), isPresented: $showConfirmClearAll) {
            Button(tr("cancel"), role: .cancel) {}
            Button(tr("clear"), role: .destructive) {
                Task {
                    await appState.privacy.clearAllWebsiteData()
                    appState.history.removeAll()
                    webManager.thumbnails.removeAll()
                    appState.saveState()
                    appState.showToast(tr("cache_cleared_toast"))
                    await reloadStats()
                }
            }
        }
    }

    private func rangeButton(_ title: String, since: Date) -> some View {
        Button {
            Task {
                await appState.privacy.clearCache(modifiedSince: since)
                appState.showToast(tr("cache_cleared_toast"))
                await reloadStats()
            }
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(NVColor.pill, in: Capsule())
        }
        .buttonStyle(NVSpringButtonStyle())
    }

    private func clearSelectedCategories() async {
        if selectedCategories.contains(.webCache) { await appState.privacy.clearCacheOnly() }
        if selectedCategories.contains(.appCache) {
            await appState.privacy.clearAppCacheOnly()
            webManager.thumbnails.removeAll()
        }
        if selectedCategories.contains(.cookies) { await appState.privacy.clearCookiesOnly() }
        if selectedCategories.contains(.siteData) { await appState.privacy.clearSiteStorageOnly() }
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
        withAnimation(.spring(response: 0.55, dampingFraction: 0.84)) {
            chartAnimated = true
        }
    }
}
