import SwiftUI

struct TabSwitcherView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    @State private var searchQuery: String = ""
    @State private var showNewGroupAlert: Bool = false
    @State private var newGroupName: String = ""

    private var filteredTabs: [BrowserTab] {
        let base = appState.visibleTabs
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return base }
        return base.filter {
            $0.title.lowercased().contains(q) || $0.urlString.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(uiColor: .systemGroupedBackground).ignoresSafeArea()

                if appState.isPrivateMode && appState.settings.lockPrivateTabsWithFaceID && !appState.privacy.isPrivateBrowsingUnlocked {
                    privateLockGateView
                } else {
                    VStack(spacing: 0) {
                        // Tab Groups Bar (#2)
                        tabGroupsBar

                        ScrollView {
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                                ForEach(filteredTabs) { tab in
                                    tabCard(for: tab)
                                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                                }
                            }
                            .padding(16)
                            .animation(NVSpring.bouncy, value: filteredTabs.map(\.id))
                        }
                    }
                }
            }
            .navigationTitle(appState.isPrivateMode ? "Private Tabs" : "Tabs")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchQuery, prompt: "Search open tabs") // Tab Search (#10)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        withAnimation(NVSpring.bouncy) {
                            appState.isPrivateMode.toggle()
                            if appState.isPrivateMode && appState.visibleTabs.isEmpty {
                                _ = appState.createNewTab(isPrivate: true)
                            }
                        }
                        HapticsManager.shared.select()
                    } label: {
                        Label(appState.isPrivateMode ? "Private" : "Normal",
                              systemImage: appState.isPrivateMode ? "hand.raised.fill" : "hand.raised")
                            .font(.subheadline.weight(.semibold))
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        if !appState.recentlyClosedTabs.isEmpty {
                            Menu {
                                ForEach(appState.recentlyClosedTabs.prefix(8)) { closed in
                                    Button(closed.title) {
                                        var copy = closed
                                        copy.id = UUID()
                                        appState.tabs.append(copy)
                                        appState.activeTabID = copy.id
                                        appState.recentlyClosedTabs.removeAll { $0.id == closed.id }
                                        dismiss()
                                    }
                                }
                            } label: {
                                Image(systemName: "clock.arrow.circlepath")
                            }
                        }
                        Button {
                            _ = appState.createNewTab()
                            dismiss()
                        } label: {
                            Image(systemName: "plus")
                                .font(.headline)
                        }
                        Button("Done") { dismiss() }
                            .fontWeight(.semibold)
                    }
                }
            }
            .alert("New Tab Group", isPresented: $showNewGroupAlert) {
                TextField("Group name", text: $newGroupName)
                Button("Create") {
                    let trimmed = newGroupName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        let g = TabGroup(name: trimmed, icon: "folder", accent: appState.settings.accent)
                        appState.tabGroups.append(g)
                        appState.selectedGroupID = g.id
                        appState.saveState()
                    }
                    newGroupName = ""
                }
                Button("Cancel", role: .cancel) { newGroupName = "" }
            }
        }
    }

    private var tabGroupsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if !appState.isPrivateMode {
                    ForEach(appState.tabGroups) { group in
                        let selected = appState.selectedGroupID == group.id
                        Button {
                            withAnimation(NVSpring.bouncy) {
                                appState.selectedGroupID = group.id
                            }
                            HapticsManager.shared.select()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: group.icon)
                                    .font(.caption)
                                Text(group.name)
                                    .font(.caption.weight(.semibold))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(selected ? group.accent.color : Color.secondary.opacity(0.14), in: Capsule())
                            .foregroundStyle(selected ? .white : .primary)
                        }
                        .buttonStyle(NVSpringButtonStyle())
                    }
                    Button {
                        showNewGroupAlert = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.caption.weight(.bold))
                            .frame(width: 28, height: 28)
                            .background(Color.secondary.opacity(0.14), in: Circle())
                    }
                    .buttonStyle(NVSpringButtonStyle())
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }

    private func tabCard(for tab: BrowserTab) -> some View {
        let isActive = tab.id == appState.activeTabID
        return VStack(spacing: 0) {
            // Card Header
            HStack(spacing: 6) {
                if tab.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.caption2)
                        .foregroundStyle(appState.settings.accent.color)
                }
                Text(tab.title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Button {
                    webManager.removeWebView(for: tab.id)
                    appState.closeTab(id: tab.id)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color(uiColor: .secondarySystemGroupedBackground))

            // Thumbnail Preview (#3)
            ZStack {
                if let thumb = webManager.thumbnails[tab.id] {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFill()
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: tab.isStartPage ? "safari" : "globe")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                        Text(tab.host.isEmpty ? "Start Page" : tab.host)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(uiColor: .tertiarySystemGroupedBackground))
                }
            }
            .frame(height: 145)
            .clipped()
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isActive ? appState.settings.accent.color : Color.primary.opacity(0.08), lineWidth: isActive ? 2.5 : 0.75)
        )
        .shadow(color: Color.black.opacity(0.08), radius: 8, y: 4)
        .onTapGesture {
            withAnimation(NVSpring.snappy) {
                appState.activeTabID = tab.id
            }
            HapticsManager.shared.tap()
            dismiss()
        }
        .contextMenu {
            Button(tab.isPinned ? "Unpin Tab" : "Pin Tab", systemImage: tab.isPinned ? "pin.slash" : "pin") {
                appState.togglePinTab(id: tab.id)
            }
            Button("Duplicate Tab", systemImage: "plus.square.on.square") {
                appState.duplicateTab(id: tab.id)
            }
            Button("Open in Split View", systemImage: "rectangle.split.2x1") {
                appState.secondaryTabID = tab.id
                appState.isSplitViewEnabled = true
                dismiss()
            }
            Button("Close Tab", systemImage: "xmark", role: .destructive) {
                webManager.removeWebView(for: tab.id)
                appState.closeTab(id: tab.id)
            }
        }
    }

    private var privateLockGateView: some View {
        VStack(spacing: 16) {
            Image(systemName: "faceid")
                .font(.system(size: 48))
                .foregroundStyle(appState.settings.accent.color)
            Text("Private Browsing Locked")
                .font(.title3.bold())
            Text("Authenticate with Face ID or Passcode to view your private tabs.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button("Unlock Private Tabs") {
                Task {
                    _ = await appState.privacy.authenticatePrivateBrowsing()
                }
            }
            .buttonStyle(.borderedProminent)
        }
    }
}
