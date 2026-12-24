import SwiftUI
import AVFoundation
import CoreImage.CIFilterBuiltins
import UIKit

struct AddressBarOverlayView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    @State private var queryText: String = ""
    @State private var suggestions: [String] = []
    @State private var showQRScanner: Bool = false

    private func t(_ key: String) -> String {
        L10n.t(key, lang: appState.settings.language)
    }

    private var targetTab: BrowserTab? {
        let id = appState.addressBarTargetTabID ?? appState.activeTabID
        return appState.tabs.first(where: { $0.id == id })
    }

    private var matchingBookmarks: [BookmarkItem] {
        let q = queryText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return Array(appState.bookmarks.prefix(5)) }
        return appState.bookmarks.filter {
            $0.title.lowercased().contains(q) || $0.urlString.lowercased().contains(q)
        }.prefix(5).map { $0 }
    }

    private var matchingHistory: [HistoryItem] {
        let q = queryText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return Array(appState.history.prefix(8)) }
        return appState.history.filter {
            $0.title.lowercased().contains(q) || $0.urlString.lowercased().contains(q)
        }.prefix(8).map { $0 }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Top Search Input Bar (Auto-Select-All so typing replaces old URL cleanly)
                HStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: looksLikeURL ? "globe" : "magnifyingglass")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(appState.settings.accent.color)

                        SelectAllAddressField(
                            text: $queryText,
                            placeholder: t("search_placeholder"),
                            onSubmit: { submit(queryText) }
                        )
                        .frame(height: 24)

                        if !queryText.isEmpty {
                            Button {
                                queryText = ""
                                suggestions = []
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.body)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(NVColor.pill, in: Capsule())

                    Button(t("cancel")) {
                        dismiss()
                    }
                    .font(.subheadline.weight(.medium))
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)

                // Large Easy-to-Tap Quick Actions Strip (Scan QR, Paste & Go, Copy URL, Page QR)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        actionChip(title: t("scan_qr"), icon: "qrcode.viewfinder", tint: appState.settings.accent.color) {
                            showQRScanner = true
                        }
                        if let paste = UIPasteboard.general.string, !paste.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            actionChip(title: t("paste_go"), icon: "doc.on.clipboard") {
                                submit(paste)
                            }
                        }
                        if let currentURL = targetTab?.urlString, !currentURL.isEmpty {
                            actionChip(title: t("copy_url"), icon: "link") {
                                appState.copyToClipboard(currentURL, sourceHost: targetTab?.host ?? "")
                                appState.showToast("URL copied")
                            }
                            actionChip(title: t("qr_code"), icon: "qrcode") {
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                    appState.showQRGeneratorURL = currentURL
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 10)
                    .padding(.bottom, 6)
                }

                // Search Engine Compact Bar
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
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
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .background(selected ? appState.settings.accent.color : Color.secondary.opacity(0.12), in: Capsule())
                                    .foregroundStyle(selected ? Color.white : Color.primary)
                            }
                            .buttonStyle(NVSpringButtonStyle())
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)
                }

                // Rich Results List with Real Website Favicons
                List {
                    if !suggestions.isEmpty {
                        Section(t("search_suggestions")) {
                            ForEach(suggestions, id: \.self) { sug in
                                Button { submit(sug) } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: "magnifyingglass")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        Text(sug)
                                            .font(.subheadline)
                                            .foregroundStyle(.primary)
                                        Spacer()
                                        Image(systemName: "arrow.up.left")
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                            }
                        }
                    }

                    if queryText.trimmingCharacters(in: .whitespaces).isEmpty || suggestions.isEmpty {
                        Section(t("favorites")) {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 12) {
                                    ForEach(appState.shortcuts) { sc in
                                        Button {
                                            submit(sc.urlString)
                                        } label: {
                                            VStack(spacing: 5) {
                                                WebsiteFaviconView(
                                                    urlString: sc.urlString,
                                                    fallbackSymbol: sc.systemImage,
                                                    size: 28,
                                                    tint: appState.settings.accent.color
                                                )
                                                .frame(width: 46, height: 46)
                                                .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                                Text(sc.title)
                                                    .font(.caption2.weight(.medium))
                                                    .foregroundStyle(.primary)
                                                    .lineLimit(1)
                                            }
                                            .frame(width: 58)
                                        }
                                        .buttonStyle(NVSpringButtonStyle())
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                            }
                            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        }
                    }

                    if !matchingBookmarks.isEmpty {
                        Section(t("bookmarks")) {
                            ForEach(matchingBookmarks) { bm in
                                Button { submit(bm.urlString) } label: {
                                    HStack(spacing: 10) {
                                        WebsiteFaviconView(
                                            urlString: bm.urlString,
                                            fallbackSymbol: "bookmark.fill",
                                            size: 22,
                                            tint: appState.settings.accent.color
                                        )
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(bm.title).font(.subheadline.weight(.medium)).foregroundStyle(.primary).lineLimit(1)
                                            Text(bm.urlString).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if !matchingHistory.isEmpty {
                        Section(t("recently_visited")) {
                            ForEach(matchingHistory) { item in
                                Button { submit(item.urlString) } label: {
                                    HStack(spacing: 10) {
                                        WebsiteFaviconView(
                                            urlString: item.urlString,
                                            fallbackSymbol: "clock",
                                            size: 22,
                                            tint: .secondary
                                        )
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.title).font(.subheadline).foregroundStyle(.primary).lineLimit(1)
                                            Text(item.urlString).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .onAppear {
                queryText = targetTab?.urlString ?? ""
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

    private func actionChip(title: String, icon: String, tint: Color = .primary, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
        }
        .buttonStyle(NVSpringButtonStyle())
    }

    private var looksLikeURL: Bool {
        let t = queryText.trimmingCharacters(in: .whitespaces)
        return t.contains(".") && !t.contains(" ")
    }

    private func submit(_ text: String) {
        guard let url = appState.resolveInputToURL(text) else { return }
        let destID = appState.addressBarTargetTabID ?? appState.activeTabID
        if let destID {
            webManager.load(url: url, in: destID)
        } else {
            let tab = appState.createNewTab(urlString: url.absoluteString)
            webManager.load(url: url, in: tab.id)
        }
        appState.addressBarTargetTabID = nil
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

// MARK: - Redesigned QR Code Generator Sheet (Proper Spacing, Share & Save)

struct QRCodeGeneratorSheet: View {
    let urlString: String
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var showShare: Bool = false

    private var qrImage: UIImage? { generateQR(from: urlString) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if let img = qrImage {
                        Image(uiImage: img)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 210, height: 210)
                            .padding(20)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .shadow(color: Color.black.opacity(0.10), radius: 14, y: 6)
                            .padding(.top, 18)
                    }

                    VStack(spacing: 4) {
                        Text(URL(string: urlString)?.host ?? "Link")
                            .font(.headline)
                        Text(urlString)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                            .padding(.horizontal, 24)
                    }

                    HStack(spacing: 12) {
                        Button {
                            if let img = qrImage {
                                UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil)
                                HapticsManager.shared.success()
                                appState.showToast("QR saved to Photos")
                            }
                        } label: {
                            Label("Save Photo", systemImage: "square.and.arrow.down")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.borderedProminent)

                        Button {
                            showShare = true
                        } label: {
                            Label("Share", systemImage: "square.and.arrow.up")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(L10n.t("qr_code", lang: appState.settings.language))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.t("done", lang: appState.settings.language)) { dismiss() }.fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showShare) {
                if let img = qrImage {
                    ActivityShareSheet(items: [img, urlString])
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func generateQR(from string: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

// MARK: - Redesigned QR Code Scanner (Proper Layout, Viewfinder & Torch)

struct QRCodeScannerSheet: View {
    let onScan: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var torchOn: Bool = false

    var body: some View {
        ZStack {
            QRScannerCameraRepresentable(torchOn: torchOn, onScan: onScan)
                .ignoresSafeArea()

            // Viewfinder Overlay
            VStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(width: 42, height: 42)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .buttonStyle(NVSpringButtonStyle())

                    Spacer()

                    Button {
                        torchOn.toggle()
                        HapticsManager.shared.tap()
                    } label: {
                        Image(systemName: torchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                            .font(.headline)
                            .foregroundStyle(torchOn ? Color.yellow : Color.white)
                            .frame(width: 42, height: 42)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .buttonStyle(NVSpringButtonStyle())
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)

                Spacer()

                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.85), lineWidth: 2.5)
                    .frame(width: 240, height: 240)
                    .shadow(color: .black.opacity(0.4), radius: 12)

                Text("Point camera at a QR code")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.top, 20)

                Spacer()
            }
        }
    }
}

private struct QRScannerCameraRepresentable: UIViewControllerRepresentable {
    let torchOn: Bool
    let onScan: (String) -> Void

    func makeUIViewController(context: Context) -> QRScannerViewController {
        let vc = QRScannerViewController()
        vc.onScan = onScan
        return vc
    }

    func updateUIViewController(_ uiViewController: QRScannerViewController, context: Context) {
        uiViewController.setTorch(torchOn)
    }
}

private final class QRScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onScan: ((String) -> Void)?
    private let session = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer?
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
        preview.videoGravity = .resizeAspectFill
        preview.frame = view.bounds
        view.layer.addSublayer(preview)
        self.previewLayer = preview

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.session.startRunning()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        setTorch(false)
        if session.isRunning { session.stopRunning() }
    }

    func setTorch(_ on: Bool) {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return }
        try? device.lockForConfiguration()
        device.torchMode = on ? .on : .off
        device.unlockForConfiguration()
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard !didFinish,
              let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let value = obj.stringValue else { return }
        didFinish = true
        session.stopRunning()
        HapticsManager.shared.success()
        onScan?(value)
    }
}
