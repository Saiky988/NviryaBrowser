import SwiftUI
import AVFoundation
import CoreImage.CIFilterBuiltins

struct AddressBarOverlayView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    @State private var queryText: String = ""
    @State private var suggestions: [String] = []
    @State private var showQRScanner: Bool = false
    @FocusState private var isFieldFocused: Bool

    private var matchingBookmarks: [BookmarkItem] {
        let q = queryText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return Array(appState.bookmarks.prefix(4)) }
        return appState.bookmarks.filter {
            $0.title.lowercased().contains(q) || $0.urlString.lowercased().contains(q)
        }.prefix(4).map { $0 }
    }

    private var matchingHistory: [HistoryItem] {
        let q = queryText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return Array(appState.history.prefix(6)) }
        return appState.history.filter {
            $0.title.lowercased().contains(q) || $0.urlString.lowercased().contains(q)
        }.prefix(6).map { $0 }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Input Capsule
                HStack(spacing: 10) {
                    Image(systemName: looksLikeURL ? "globe" : "magnifyingglass")
                        .foregroundStyle(appState.settings.accent.color)

                    TextField("Search or enter website", text: $queryText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.webSearch)
                        .submitLabel(.go)
                        .focused($isFieldFocused)
                        .onSubmit { submit(queryText) }

                    if !queryText.isEmpty {
                        Button {
                            queryText = ""
                            suggestions = []
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                    }

                    Button {
                        showQRScanner = true
                    } label: {
                        Image(systemName: "qrcode.viewfinder")
                            .foregroundStyle(.primary)
                    }
                    .buttonStyle(NVSpringButtonStyle())
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .nvGlassCapsule(interactive: false)
                .padding(.horizontal, 16)
                .padding(.top, 10)

                // Search Engine Quick Pills (#12)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(SearchEngine.allCases) { engine in
                            let selected = appState.settings.searchEngine == engine
                            Button {
                                withAnimation(NVSpring.bouncy) {
                                    appState.settings.searchEngine = engine
                                    appState.saveState()
                                }
                                HapticsManager.shared.select()
                            } label: {
                                Text(engine.rawValue)
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(selected ? appState.settings.accent.color : Color.secondary.opacity(0.14), in: Capsule())
                                    .foregroundStyle(selected ? .white : .primary)
                            }
                            .buttonStyle(NVSpringButtonStyle())
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }

                List {
                    if !suggestions.isEmpty {
                        Section("Suggestions") {
                            ForEach(suggestions, id: \.self) { sug in
                                Button {
                                    submit(sug)
                                } label: {
                                    Label(sug, systemImage: "magnifyingglass")
                                        .foregroundStyle(.primary)
                                }
                            }
                        }
                    }

                    if !matchingBookmarks.isEmpty {
                        Section("Bookmarks") {
                            ForEach(matchingBookmarks) { bm in
                                Button {
                                    submit(bm.urlString)
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(bm.title).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                                        Text(bm.urlString).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                            }
                        }
                    }

                    if !matchingHistory.isEmpty {
                        Section("History") {
                            ForEach(matchingHistory) { item in
                                Button {
                                    submit(item.urlString)
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title).font(.subheadline).foregroundStyle(.primary).lineLimit(1)
                                        Text(item.urlString).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onAppear {
                queryText = appState.activeTab?.urlString ?? ""
                isFieldFocused = true
            }
            .onChange(of: queryText) { _, newValue in
                guard appState.settings.searchSuggestionsEnabled else { return }
                Task { await fetchSuggestions(for: newValue) }
            }
            .sheet(isPresented: $showQRScanner) {
                QRCodeScannerSheet { scanned in
                    showQRScanner = false
                    submit(scanned)
                }
            }
        }
    }

    private var looksLikeURL: Bool {
        let t = queryText.trimmingCharacters(in: .whitespaces)
        return t.contains(".") && !t.contains(" ")
    }

    private func submit(_ text: String) {
        guard let url = appState.resolveInputToURL(text) else { return }
        if let activeID = appState.activeTabID {
            webManager.load(url: url, in: activeID)
        } else {
            let tab = appState.createNewTab(urlString: url.absoluteString)
            webManager.load(url: url, in: tab.id)
        }
        dismiss()
    }

    private func fetchSuggestions(for input: String) async {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2, !trimmed.contains("://") else {
            suggestions = []
            return
        }
        guard let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: appState.settings.searchEngine.suggestURLPrefix + encoded) else { return }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            if let arr = try JSONSerialization.jsonObject(with: data) as? [Any],
               arr.count >= 2,
               let list = arr[1] as? [String] {
                suggestions = Array(list.prefix(6))
            }
        } catch {}
    }
}

// MARK: - QR Code Generator (#16)

struct QRCodeGeneratorSheet: View {
    let urlString: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if let qrImage = generateQR(from: urlString) {
                    Image(uiImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 240, height: 240)
                        .padding(16)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .shadow(color: .black.opacity(0.12), radius: 12, y: 6)
                }
                Text(urlString)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)

                Button {
                    if let qr = generateQR(from: urlString) {
                        UIImageWriteToSavedPhotosAlbum(qr, nil, nil, nil)
                        HapticsManager.shared.success()
                    }
                } label: {
                    Label("Save QR to Photos", systemImage: "square.and.arrow.down")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .padding(.horizontal, 24)
            }
            .navigationTitle("Page QR Code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func generateQR(from string: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

// MARK: - QR Code Scanner (#15)

struct QRCodeScannerSheet: View {
    let onScan: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            QRScannerCameraRepresentable(onScan: onScan)
                .ignoresSafeArea()
                .navigationTitle("Scan QR Code")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Cancel") { dismiss() }
                    }
                }
        }
    }
}

private struct QRScannerCameraRepresentable: UIViewControllerRepresentable {
    let onScan: (String) -> Void

    func makeUIViewController(context: Context) -> QRScannerViewController {
        let vc = QRScannerViewController()
        vc.onScan = onScan
        return vc
    }

    func updateUIViewController(_ uiViewController: QRScannerViewController, context: Context) {}
}

private final class QRScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onScan: ((String) -> Void)?
    private let session = AVCaptureSession()
    private var didFinish = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else { return }
        session.addInput(input)

        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]

        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.frame = view.layer.bounds
        preview.videoGravity = .resizeAspectFill
        view.layer.addSublayer(preview)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.session.startRunning()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if session.isRunning { session.stopRunning() }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard !didFinish,
              let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let value = obj.stringValue else { return }
        didFinish = true
        session.stopRunning()
        onScan?(value)
    }
}
