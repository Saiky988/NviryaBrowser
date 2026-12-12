import SwiftUI
import QuickLook

struct DownloadsView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var previewURL: URL?
    @State private var renameTarget: DownloadRecord?
    @State private var renameText: String = ""
    @State private var shareFileURL: URL?

    var body: some View {
        NavigationStack {
            List {
                if appState.downloads.downloads.isEmpty {
                    ContentUnavailableView("No Downloads", systemImage: "arrow.down.circle", description: Text("Downloaded files, exported PDFs, and Web Archives appear here."))
                } else {
                    ForEach(appState.downloads.downloads) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Image(systemName: iconForMIME(item.mimeType))
                                    .foregroundStyle(appState.settings.accent.color)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.filename)
                                        .font(.subheadline.weight(.semibold))
                                        .lineLimit(1)
                                    Text("\(item.mimeType) · \(formattedBytes(item.receivedBytes))")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                statusControls(for: item)
                            }

                            if item.state == .inProgress || item.state == .paused {
                                ProgressView(value: item.progress)
                                    .tint(appState.settings.accent.color)
                            }
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if let url = appState.downloads.localFileURL(for: item) {
                                previewURL = url
                            }
                        }
                        .contextMenu {
                            if let url = appState.downloads.localFileURL(for: item) {
                                Button("Preview", systemImage: "eye") { previewURL = url }
                                Button("Share / Save to Files", systemImage: "square.and.arrow.up") { shareFileURL = url }
                            }
                            Button("Rename", systemImage: "pencil") {
                                renameTarget = item
                                renameText = item.filename
                            }
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                appState.downloads.deleteDownload(id: item.id)
                            }
                        }
                    }
                    .onDelete { offsets in
                        for idx in offsets {
                            appState.downloads.deleteDownload(id: appState.downloads.downloads[idx].id)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Downloads")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .quickLookPreview($previewURL)
            .sheet(item: Binding(
                get: { shareFileURL.map { IdentifiableURL(url: $0) } },
                set: { shareFileURL = $0?.url }
            )) { item in
                ActivityShareSheet(items: [item.url])
            }
            .alert("Rename File", isPresented: Binding(
                get: { renameTarget != nil },
                set: { if !$0 { renameTarget = nil } }
            )) {
                TextField("Filename", text: $renameText)
                Button("Save") {
                    if let target = renameTarget {
                        appState.downloads.renameDownload(id: target.id, newName: renameText)
                    }
                    renameTarget = nil
                }
                Button("Cancel", role: .cancel) { renameTarget = nil }
            }
        }
    }

    @ViewBuilder
    private func statusControls(for item: DownloadRecord) -> some View {
        switch item.state {
        case .inProgress:
            Button {
                appState.downloads.pauseDownload(id: item.id)
            } label: {
                Image(systemName: "pause.circle.fill")
                    .font(.title3)
            }
            .buttonStyle(.plain)
        case .paused, .failed:
            Button {
                appState.downloads.resumeDownload(id: item.id)
            } label: {
                Image(systemName: "play.circle.fill")
                    .font(.title3)
            }
            .buttonStyle(.plain)
        case .completed:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        }
    }

    private func iconForMIME(_ mime: String) -> String {
        if mime.contains("pdf") { return "doc.richtext" }
        if mime.contains("image") { return "photo" }
        if mime.contains("video") { return "film" }
        if mime.contains("audio") { return "music.note" }
        if mime.contains("zip") || mime.contains("archive") { return "archivebox" }
        return "doc"
    }

    private func formattedBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
