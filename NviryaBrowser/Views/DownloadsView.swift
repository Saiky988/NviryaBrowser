import SwiftUI
import QuickLook

// MARK: - Remade Native iOS 18/26 Downloads Manager

struct DownloadsView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var previewURL: URL?
    @State private var shareURL: URL?
    @State private var searchText: String = ""

    private var lang: AppLanguage { appState.settings.language }
    private func tr(_ key: String) -> String { L10n.t(key, lang: lang) }

    private var filteredDownloads: [DownloadRecord] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return appState.downloads.downloads }
        return appState.downloads.downloads.filter {
            $0.filename.lowercased().contains(q) || $0.sourceURL.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if appState.downloads.downloads.isEmpty {
                    ContentUnavailableView(
                        tr("empty_downloads"),
                        systemImage: "arrow.down.circle",
                        description: Text("Files, PDFs, images, and web exports saved by Nvirya Browser appear here.")
                    )
                } else {
                    List {
                        ForEach(filteredDownloads) { record in
                            downloadRow(record)
                        }
                        .onDelete { offsets in
                            for idx in offsets where idx < filteredDownloads.count {
                                appState.downloads.deleteDownload(id: filteredDownloads[idx].id)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .searchable(text: $searchText, prompt: tr("downloads"))
                }
            }
            .navigationTitle(tr("downloads"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !appState.downloads.downloads.isEmpty {
                        Button(tr("clear"), role: .destructive) {
                            for r in appState.downloads.downloads {
                                appState.downloads.deleteDownload(id: r.id)
                            }
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(tr("done")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .quickLookPreview($previewURL)
            .sheet(isPresented: Binding(get: { shareURL != nil }, set: { if !$0 { shareURL = nil } })) {
                if let shareURL {
                    ActivityShareSheet(items: [shareURL])
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func downloadRow(_ record: DownloadRecord) -> some View {
        let meta = fileVisualMeta(for: record.filename, mime: record.mimeType)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                NVRowIcon(symbol: meta.icon, tint: .secondary, size: 19, boxWidth: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text(record.filename)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Text(record.state.rawValue)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(record.state == .completed ? Color.green : (record.state == .failed ? Color.red : appState.settings.accent.color))

                        if record.totalBytes > 0 {
                            Text("· \(ByteCountFormatter.string(fromByteCount: record.totalBytes, countStyle: .file))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        } else if record.receivedBytes > 0 {
                            Text("· \(ByteCountFormatter.string(fromByteCount: record.receivedBytes, countStyle: .file))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Spacer()

                if record.state == .completed, let url = appState.downloads.localFileURL(for: record) {
                    HStack(spacing: 8) {
                        Button {
                            previewURL = url
                            HapticsManager.shared.tap()
                        } label: {
                            Image(systemName: "eye.fill")
                                .font(.caption.weight(.semibold))
                                .frame(width: 30, height: 30)
                                .background(appState.settings.accent.color.opacity(0.14), in: Circle())
                                .foregroundStyle(appState.settings.accent.color)
                        }
                        .buttonStyle(.plain)

                        Button {
                            shareURL = url
                            HapticsManager.shared.tap()
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                                .font(.caption.weight(.semibold))
                                .frame(width: 30, height: 30)
                                .background(Color.secondary.opacity(0.14), in: Circle())
                                .foregroundStyle(.primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if record.state == .inProgress {
                ProgressView(value: record.progress)
                    .tint(appState.settings.accent.color)
            }
        }
        .padding(.vertical, 3)
    }

    private func fileVisualMeta(for filename: String, mime: String) -> (icon: String, color: Color) {
        let ext = (filename as NSString).pathExtension.lowercased()
        switch ext {
        case "pdf": return ("doc.richtext.fill", .red)
        case "jpg", "jpeg", "png", "webp", "heic", "gif": return ("photo.fill", .pink)
        case "zip", "rar", "7z", "tar", "gz": return ("archivebox.fill", .orange)
        case "mp4", "mov", "mkv", "webm": return ("film.fill", .purple)
        case "mp3", "m4a", "wav", "flac": return ("music.note", .indigo)
        case "json", "js", "html", "css", "swift", "txt": return ("doc.text.fill", .teal)
        default: return ("doc.fill", .blue)
        }
    }
}

// MARK: - Remade Bookmarks, Reading List & History Hub (Real Cached Favicons)

struct BookmarksHistoryView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    @State private var section: LibrarySection = .bookmarks
    @State private var searchText: String = ""
    @State private var showImportAlert: Bool = false
    @State private var importHTMLText: String = ""

    enum LibrarySection: Int, CaseIterable {
        case bookmarks = 0
        case readingList = 1
        case history = 2
    }

    private var lang: AppLanguage { appState.settings.language }
    private func tr(_ key: String) -> String { L10n.t(key, lang: lang) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Library", selection: $section) {
                    Text(tr("bookmarks")).tag(LibrarySection.bookmarks)
                    Text(tr("reading_list")).tag(LibrarySection.readingList)
                    Text(tr("history")).tag(LibrarySection.history)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                switch section {
                case .bookmarks: bookmarksList
                case .readingList: readingListSection
                case .history: historyList
                }
            }
            .searchable(text: $searchText, prompt: tr("search_placeholder"))
            .navigationTitle(sectionTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if section == .bookmarks {
                        Menu {
                            Button("Export HTML", systemImage: "square.and.arrow.up") {
                                let html = appState.exportBookmarksHTML()
                                appState.copyToClipboard(html, sourceHost: "bookmarks.html")
                                if let data = html.data(using: .utf8) {
                                    _ = appState.downloads.saveExportedData(data, filename: "nvirya_bookmarks.html", mime: "text/html")
                                }
                                appState.showToast("Bookmarks exported")
                            }
                            Button("Import HTML", systemImage: "square.and.arrow.down") {
                                showImportAlert = true
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                    } else if section == .history && !appState.history.isEmpty {
                        Button(tr("clear"), role: .destructive) {
                            appState.history.removeAll()
                            appState.saveState()
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(tr("done")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .alert("Import Bookmarks HTML", isPresented: $showImportAlert) {
                TextField("Paste Netscape HTML", text: $importHTMLText)
                Button("Import") {
                    let count = appState.importBookmarksHTML(importHTMLText)
                    appState.showToast("Imported \(count) bookmarks")
                    importHTMLText = ""
                }
                Button(tr("cancel"), role: .cancel) {}
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear {
            if let target = LibrarySection(rawValue: appState.preferredLibrarySection) {
                section = target
            }
        }
    }

    private var sectionTitle: String {
        switch section {
        case .bookmarks: return tr("bookmarks")
        case .readingList: return tr("reading_list")
        case .history: return tr("history")
        }
    }

    private var bookmarksList: some View {
        let items = appState.bookmarks.filter {
            searchText.isEmpty || $0.title.localizedCaseInsensitiveContains(searchText) || $0.urlString.localizedCaseInsensitiveContains(searchText)
        }
        return Group {
            if items.isEmpty {
                ContentUnavailableView(tr("empty_bookmarks"), systemImage: "bookmark", description: Text("Save your favorite pages from the Page Menu."))
            } else {
                List {
                    ForEach(items) { bm in
                        Button { openURLString(bm.urlString) } label: {
                            siteListRow(title: bm.title, urlString: bm.urlString, subtitle: URL(string: bm.urlString)?.host ?? bm.urlString)
                        }
                    }
                    .onDelete { offsets in
                        for idx in offsets where idx < items.count {
                            let id = items[idx].id
                            appState.bookmarks.removeAll { $0.id == id }
                        }
                        appState.saveState()
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
    }

    private var readingListSection: some View {
        let items = appState.readingList.filter {
            searchText.isEmpty || $0.title.localizedCaseInsensitiveContains(searchText) || $0.urlString.localizedCaseInsensitiveContains(searchText)
        }
        return Group {
            if items.isEmpty {
                ContentUnavailableView(tr("empty_reading_list"), systemImage: "eyeglasses", description: Text("Save articles to read offline or later."))
            } else {
                List {
                    ForEach(items) { item in
                        Button { openURLString(item.urlString) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                siteListRow(title: item.title, urlString: item.urlString, subtitle: URL(string: item.urlString)?.host ?? item.urlString)
                                if !item.excerpt.isEmpty {
                                    Text(item.excerpt)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                        .padding(.leading, 40)
                                }
                            }
                        }
                    }
                    .onDelete { offsets in
                        for idx in offsets where idx < items.count {
                            let id = items[idx].id
                            appState.readingList.removeAll { $0.id == id }
                        }
                        appState.saveState()
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
    }

    private var historyList: some View {
        let items = appState.history.filter {
            searchText.isEmpty || $0.title.localizedCaseInsensitiveContains(searchText) || $0.urlString.localizedCaseInsensitiveContains(searchText)
        }
        return Group {
            if items.isEmpty {
                ContentUnavailableView(tr("empty_history"), systemImage: "clock.arrow.circlepath", description: Text("Visited pages from regular tabs appear here. Private tabs are never recorded."))
            } else {
                List {
                    ForEach(items) { item in
                        Button { openURLString(item.urlString) } label: {
                            siteListRow(
                                title: item.title,
                                urlString: item.urlString,
                                subtitle: "\(URL(string: item.urlString)?.host ?? item.urlString) · \(item.visitedAt.formatted(date: .omitted, time: .shortened))"
                            )
                        }
                    }
                    .onDelete { offsets in
                        for idx in offsets where idx < items.count {
                            let id = items[idx].id
                            appState.history.removeAll { $0.id == id }
                        }
                        appState.saveState()
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
    }

    private func siteListRow(title: String, urlString: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            WebsiteFaviconView(
                urlString: urlString,
                fallbackSymbol: "globe",
                size: 28,
                tint: appState.settings.accent.color
            )
            VStack(alignment: .leading, spacing: 2) {
                Text(title.isEmpty ? urlString : title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(.vertical, 2)
    }

    private func openURLString(_ str: String) {
        if let url = URL(string: str), let tabID = appState.activeTabID {
            webManager.load(url: url, in: tabID)
            dismiss()
        }
    }
}
