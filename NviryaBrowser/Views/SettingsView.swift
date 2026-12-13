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
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "7"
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
                            NVSettingsIcon(symbol: "clock.badge.plus", color: .green)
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

                // Privacy & Security (Working Quad9 + AdGuard RFC 8484 DoH!)
                Section(tr("privacy_security")) {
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
