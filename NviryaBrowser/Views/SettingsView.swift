import SwiftUI
import PhotosUI

struct SettingsView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showImportConfigAlert: Bool = false
    @State private var importConfigJSON: String = ""
    @State private var dohTestResult: String = ""

    var body: some View {
        NavigationStack {
            Form {
                // Appearance (#106, #107)
                Section("Appearance") {
                    Picker("Theme", selection: $appState.settings.theme) {
                        ForEach(ThemePreference.allCases) { t in
                            Text(t.rawValue).tag(t)
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Accent Color")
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
                                        .frame(width: 30, height: 30)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(Color.primary, lineWidth: appState.settings.accent == preset ? 2.5 : 0)
                                                .padding(-3)
                                        )
                                }
                                .buttonStyle(NVSpringButtonStyle())
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                // Layout & Controls (#108–#115)
                Section("Layout & Feel") {
                    Picker("Address Bar Position", selection: $appState.settings.toolbarPosition) {
                        ForEach(ToolbarPosition.allCases) { pos in
                            Text(pos.rawValue).tag(pos)
                        }
                    }
                    Toggle("Browser Desktop Mode (Landscape)", isOn: Binding(
                        get: { appState.settings.isDesktopWindowMode },
                        set: { newVal in
                            appState.settings.isDesktopWindowMode = newVal
                            OrientationManager.applyDesktopMode(newVal)
                            appState.saveState()
                        }
                    ))
                    Toggle("Auto-hide Toolbar on Scroll", isOn: $appState.settings.toolbarAutoHide)
                    Toggle("Floating Action Button", isOn: $appState.settings.showFloatingActionButton)
                    Toggle("DevTools Floating Button", isOn: $appState.settings.showDevToolsFloatingButton)
                    Toggle("Auto-hide DevTools on Navigate", isOn: $appState.settings.devToolsAutoHide)
                    Toggle("Haptic Feedback", isOn: $appState.settings.hapticsEnabled)

                    NavigationLink("Customize Toolbar Buttons") {
                        ToolbarCustomizerView()
                    }
                }

                // Home Page Customization (#111, #112)
                Section("Start Page") {
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Label("Choose Custom Background", systemImage: "photo.on.rectangle.angled")
                    }
                    if appState.homeBackgroundImage != nil {
                        Button("Remove Custom Background", role: .destructive) {
                            appState.saveHomeBackground(nil)
                        }
                    }
                }

                // Search (#12, #13)
                Section("Search") {
                    Picker("Search Engine", selection: $appState.settings.searchEngine) {
                        ForEach(SearchEngine.allCases) { eng in
                            Text(eng.rawValue).tag(eng)
                        }
                    }
                    if appState.settings.searchEngine == .custom {
                        TextField("https://example.com/search?q={q}", text: $appState.settings.customSearchTemplate)
                            .font(.caption.monospaced())
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    Toggle("Search Suggestions", isOn: $appState.settings.searchSuggestionsEnabled)
                }

                // Privacy & Security (#67–#75)
                Section("Privacy & Security") {
                    Toggle("Lock Private Tabs with Face ID", isOn: $appState.settings.lockPrivateTabsWithFaceID)
                    Toggle("Auto-Clear Data on Exit", isOn: $appState.settings.autoClearOnExit)

                    Picker("DNS over HTTPS (DoH)", selection: $appState.settings.dohProvider) {
                        ForEach(DoHProvider.allCases) { p in
                            Text(p.rawValue).tag(p)
                        }
                    }

                    Button("Test DoH Resolver") {
                        Task {
                            let ips = await appState.privacy.resolveDomainViaDoH(domain: "apple.com", provider: appState.settings.dohProvider)
                            dohTestResult = ips.isEmpty ? "No response" : "Resolved apple.com → \(ips.first!)"
                        }
                    }
                    if !dohTestResult.isEmpty {
                        Text(dohTestResult).font(.caption.monospaced()).foregroundStyle(.secondary)
                    }

                    Button("Clear All Browsing Data", role: .destructive) {
                        Task {
                            await appState.privacy.clearAllWebsiteData()
                            appState.history.removeAll()
                            appState.saveState()
                            appState.showToast("All browsing data cleared")
                        }
                    }
                }

                // Portable Browser Configuration (#119, #132)
                Section("Backup & Portable Config") {
                    Button {
                        if let json = appState.exportPortableConfigJSON(),
                           let data = json.data(using: .utf8) {
                            _ = appState.downloads.saveExportedData(data, filename: "nvirya_config_backup.json", mime: "application/json")
                            appState.copyToClipboard(json, sourceHost: "nvirya")
                            appState.showToast("Config exported to Downloads & copied")
                        }
                    } label: {
                        Label("Export Portable Config (JSON)", systemImage: "square.and.arrow.up")
                    }

                    Button {
                        showImportConfigAlert = true
                    } label: {
                        Label("Restore Config from JSON", systemImage: "square.and.arrow.down")
                    }
                }

                Section("About") {
                    LabeledContent("Bundle ID", value: "com.nvirya.browser")
                    LabeledContent("Version", value: "1.0.0")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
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
            .alert("Restore Portable Config", isPresented: $showImportConfigAlert) {
                TextField("Paste exported JSON", text: $importConfigJSON)
                Button("Restore") {
                    let ok = appState.importPortableConfigJSON(importConfigJSON)
                    appState.showToast(ok ? "Configuration restored" : "Invalid JSON config")
                    importConfigJSON = ""
                }
                Button("Cancel", role: .cancel) {}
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
