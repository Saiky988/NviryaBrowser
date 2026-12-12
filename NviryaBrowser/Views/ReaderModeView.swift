import SwiftUI
import AVFoundation

struct ReaderModeView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    @State private var showReadingList: Bool = false
    @State private var isSpeaking: Bool = false
    @State private var synthesizer = AVSpeechSynthesizer()
    @State private var offlineArticleOverride: ReadingListItem?

    var body: some View {
        NavigationStack {
            Group {
                if showReadingList {
                    readingListView
                } else if let offline = offlineArticleOverride {
                    offlineReaderView(offline)
                } else if let article = webManager.currentReaderArticle, !article.blocks.isEmpty {
                    liveArticleView(article)
                } else {
                    ContentUnavailableView(
                        "Reader View Unavailable",
                        systemImage: "doc.plaintext",
                        description: Text("Open an article page or switch to your Reading List for offline reading.")
                    )
                }
            }
            .navigationTitle(showReadingList ? "Reading List" : "Reader")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        withAnimation(NVSpring.snappy) {
                            showReadingList.toggle()
                            offlineArticleOverride = nil
                        }
                    } label: {
                        Label(showReadingList ? "Article" : "List", systemImage: showReadingList ? "doc.plaintext" : "eyeglasses")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        Button {
                            toggleSpeech()
                        } label: {
                            Image(systemName: isSpeaking ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        }
                        Menu {
                            Section("Font Size") {
                                Button("Smaller (A-)") {
                                    appState.settings.readerFontSize = max(13, appState.settings.readerFontSize - 2)
                                    appState.saveState()
                                }
                                Button("Larger (A+)") {
                                    appState.settings.readerFontSize = min(30, appState.settings.readerFontSize + 2)
                                    appState.saveState()
                                }
                            }
                            Section("Font Family") {
                                ForEach(ReaderFontFamily.allCases) { family in
                                    Button(family.rawValue) {
                                        appState.settings.readerFontFamily = family
                                        appState.saveState()
                                    }
                                }
                            }
                            Section("Line Height") {
                                Button("Compact (1.3×)") { appState.settings.readerLineHeight = 1.3; appState.saveState() }
                                Button("Comfortable (1.6×)") { appState.settings.readerLineHeight = 1.6; appState.saveState() }
                                Button("Relaxed (1.9×)") { appState.settings.readerLineHeight = 1.9; appState.saveState() }
                            }
                        } label: {
                            Image(systemName: "textformat.size")
                        }
                        Button("Done") {
                            synthesizer.stopSpeaking(at: .immediate)
                            dismiss()
                        }
                        .fontWeight(.semibold)
                    }
                }
            }
            .onDisappear {
                synthesizer.stopSpeaking(at: .immediate)
                isSpeaking = false
            }
        }
    }

    private func liveArticleView(_ article: ReaderArticle) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CGFloat(appState.settings.readerFontSize * (appState.settings.readerLineHeight - 0.8))) {
                Text(article.title)
                    .font(.system(size: appState.settings.readerFontSize + 8, weight: .bold, design: appState.settings.readerFontFamily.design))

                HStack {
                    Text(article.byline)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Save Offline") {
                        let txt = article.blocks.map(\.text).joined(separator: "\n\n")
                        appState.addToReadingList(title: article.title, urlString: article.urlString, offlineText: txt)
                    }
                    .font(.caption.weight(.semibold))
                }

                NVDivider()

                ForEach(article.blocks) { block in
                    if block.tag.hasPrefix("h") {
                        Text(block.text)
                            .font(.system(size: appState.settings.readerFontSize + 3, weight: .semibold, design: appState.settings.readerFontFamily.design))
                            .padding(.top, 6)
                    } else if block.tag == "blockquote" {
                        Text(block.text)
                            .font(.system(size: appState.settings.readerFontSize, design: appState.settings.readerFontFamily.design))
                            .italic()
                            .padding(.leading, 12)
                            .overlay(alignment: .leading) {
                                Rectangle().fill(appState.settings.accent.color).frame(width: 3)
                            }
                    } else {
                        Text(block.text)
                            .font(.system(size: appState.settings.readerFontSize, design: appState.settings.readerFontFamily.design))
                            .lineSpacing(CGFloat(appState.settings.readerFontSize * (appState.settings.readerLineHeight - 1.0)))
                    }
                }
            }
            .padding(22)
        }
    }

    private func offlineReaderView(_ item: ReadingListItem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(item.title)
                    .font(.system(size: appState.settings.readerFontSize + 6, weight: .bold, design: appState.settings.readerFontFamily.design))
                Text("Offline Saved · \(item.savedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                NVDivider()
                Text(item.offlineText ?? item.excerpt)
                    .font(.system(size: appState.settings.readerFontSize, design: appState.settings.readerFontFamily.design))
                    .lineSpacing(CGFloat(appState.settings.readerFontSize * (appState.settings.readerLineHeight - 1.0)))
            }
            .padding(22)
        }
    }

    private var readingListView: some View {
        List {
            if appState.readingList.isEmpty {
                ContentUnavailableView("Reading List Empty", systemImage: "eyeglasses", description: Text("Save articles from the page menu to read offline anytime."))
            } else {
                ForEach(appState.readingList) { item in
                    Button {
                        if item.offlineText != nil {
                            offlineArticleOverride = item
                            showReadingList = false
                        } else if let url = URL(string: item.urlString), let activeID = appState.activeTabID {
                            webManager.load(url: url, in: activeID)
                            dismiss()
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(item.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                Spacer()
                                if item.offlineText != nil {
                                    Text("Offline").font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(appState.settings.accent.color.opacity(0.15), in: Capsule())
                                }
                            }
                            if !item.excerpt.isEmpty {
                                Text(item.excerpt).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }
                    }
                }
                .onDelete { offsets in
                    appState.readingList.remove(atOffsets: offsets)
                    appState.saveState()
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private func toggleSpeech() {
        if isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
            isSpeaking = false
            return
        }
        let text: String
        if let offline = offlineArticleOverride {
            text = offline.offlineText ?? offline.title
        } else if let art = webManager.currentReaderArticle {
            text = art.title + ". " + art.blocks.map(\.text).joined(separator: " ")
        } else {
            return
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        synthesizer.speak(utterance)
        isSpeaking = true
    }
}
