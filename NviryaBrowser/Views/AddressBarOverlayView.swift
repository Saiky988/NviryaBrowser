import SwiftUI
import AVFoundation
import CoreImage.CIFilterBuiltins
import UIKit

struct AddressBarOverlayView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var webManager: WebViewManager
    @Environment(\.dismiss) private var dismiss

    @State private var queryText = ""
    @State private var suggestions: [String] = []
    @State private var showQRScanner = false

    private func tr(_ key: String) -> String {
        L10n.t(key, lang: appState.settings.language)
    }

    private var accent: Color { appState.settings.accent.color }

    private var targetTab: BrowserTab? {
        let id = appState.addressBarTargetTabID ?? appState.activeTabID
        return appState.tabs.first(where: { $0.id == id })
    }

    private var trimmedQuery: String {
        queryText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var matchingHistory: [HistoryItem] {
        let q = trimmedQuery.lowercased()
        if q.isEmpty { return Array(appState.history.prefix(8)) }
        return appState.history.filter {
            $0.title.lowercased().contains(q) || $0.urlString.lowercased().contains(q)
        }.prefix(6).map { $0 }
    }

    private var matchingBookmarks: [BookmarkItem] {
        let q = trimmedQuery.lowercased()
        guard !q.isEmpty else { return [] }
        return appState.bookmarks.filter {
            $0.title.lowercased().contains(q) || $0.urlString.lowercased().contains(q)
        }.prefix(4).map { $0 }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Chrome Omnibox Top Input Row
                HStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: looksLikeURL ? "globe" : "magnifyingglass")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.secondary)

                        SelectAllAddressField(
                            text: $queryText,
                            placeholder: tr("search_or_url"),
                            onSubmit: { submit(queryText) }
                        )
                        .frame(height: 24)

                        if !queryText.isEmpty {
                            Button {
                                queryText = ""
                                suggestions = []
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 17))
                                    .foregroundStyle(.secondary.opacity(0.75))
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button { showQRScanner = true } label: {
                                Image(systemName: "qrcode.viewfinder")
                                    .font(.system(size: 16))
                                    .foregroundStyle(.primary.opacity(0.75))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(NVColor.pill, in: Capsule())

                    Button(tr("cancel")) {
                        dismiss()
                    }
                    .font(.system(size: 15))
                    .foregroundStyle(.primary)
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 8)

                // Clean Chrome Omnibox Results List
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        if trimmedQuery.isEmpty {
                            HStack(spacing: 8) {
                                if let paste = UIPasteboard.general.string,
                                   !paste.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    quickPill(title: tr("paste_go"), icon: "doc.on.clipboard") {
                                        submit(paste)
                                    }
                                }
                                if let currentURL = targetTab?.urlString, !currentURL.isEmpty {
                                    quickPill(title: tr("copy_url"), icon: "link") {
                                        appState.copyToClipboard(currentURL, sourceHost: targetTab?.host ?? "")
                                        appState.showToast(tr("copied_clean_url"))
                                    }
                                    quickPill(title: tr("qr_code"), icon: "qrcode") {
                                        dismiss()
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                            appState.showQRGeneratorURL = currentURL
                                        }
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 16)
                        }

                        if !suggestions.isEmpty {
                            VStack(spacing: 0) {
                                ForEach(Array(suggestions.enumerated()), id: \.offset) { idx, sug in
                                    HStack(spacing: 14) {
                                        Button { submit(sug) } label: {
                                            HStack(spacing: 14) {
                                                Image(systemName: "magnifyingglass")
                                                    .font(.system(size: 15))
                                                    .foregroundStyle(.secondary)
                                                    .frame(width: 22)
                                                Text(sug)
                                                    .font(.system(size: 16))
                                                    .foregroundStyle(.primary)
                                                    .lineLimit(1)
                                                Spacer(minLength: 4)
                                            }
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)

                                        Button { queryText = sug } label: {
                                            Image(systemName: "arrow.up.left")
                                                .font(.system(size: 14, weight: .medium))
                                                .foregroundStyle(accent)
                                                .frame(width: 30, height: 30)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.horizontal, 16)
                                    .frame(minHeight: 48)

                                    if idx < suggestions.count - 1 {
                                        NVDivider().padding(.leading, 52)
                                    }
                                }
                            }
                            .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.md, style: .continuous))
                            .padding(.horizontal, 16)
                        }

                        if trimmedQuery.isEmpty && !appState.shortcuts.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 14) {
                                    ForEach(appState.shortcuts) { sc in
                                        Button { submit(sc.urlString) } label: {
                                            VStack(spacing: 6) {
                                                WebsiteFaviconView(urlString: sc.urlString, fallbackSymbol: sc.systemImage, size: 24, tint: accent)
                                                    .frame(width: 46, height: 46)
                                                    .background(NVColor.canvas, in: Circle())
                                                Text(sc.title)
                                                    .font(.caption2)
                                                    .foregroundStyle(.primary)
                                                    .lineLimit(1)
                                                    .frame(width: 58)
                                            }
                                        }
                                        .buttonStyle(NVSpringButtonStyle())
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                            }
                            .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.card, style: .continuous))
                            .padding(.horizontal, 16)
                        }

                        if !matchingBookmarks.isEmpty {
                            VStack(spacing: 0) {
                                ForEach(Array(matchingBookmarks.enumerated()), id: \.element.id) { idx, bm in
                                    historyRow(title: bm.title, urlString: bm.urlString, fallbackIcon: "star")
                                    if idx < matchingBookmarks.count - 1 {
                                        NVDivider().padding(.leading, 52)
                                    }
                                }
                            }
                            .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.md, style: .continuous))
                            .padding(.horizontal, 16)
                        }

                        if !matchingHistory.isEmpty {
                            VStack(spacing: 0) {
                                ForEach(Array(matchingHistory.enumerated()), id: \.element.id) { idx, item in
                                    historyRow(title: item.title, urlString: item.urlString, fallbackIcon: "clock.arrow.circlepath")
                                    if idx < matchingHistory.count - 1 {
                                        NVDivider().padding(.leading, 52)
                                    }
                                }
                            }
                            .background(NVColor.card, in: RoundedRectangle(cornerRadius: NVRadius.md, style: .continuous))
                            .padding(.horizontal, 16)
                        }
                    }
                    .padding(.top, 4)
                    .padding(.bottom, 24)
                }
            }
            .background(NVColor.canvas.ignoresSafeArea())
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

    private func historyRow(title: String, urlString: String, fallbackIcon: String) -> some View {
        HStack(spacing: 12) {
            Button { submit(urlString) } label: {
                HStack(spacing: 12) {
                    Image(systemName: fallbackIcon)
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                        .frame(width: 22)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(size: 15))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(URL(string: urlString)?.host ?? urlString)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button { queryText = urlString } label: {
                Image(systemName: "arrow.up.left")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(accent)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
    }

    private func quickPill(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption)
                Text(title)
                    .font(.caption.weight(.medium))
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(NVColor.card, in: Capsule())
        }
        .buttonStyle(NVSpringButtonStyle())
    }

    private var looksLikeURL: Bool {
        trimmedQuery.contains(".") && !trimmedQuery.contains(" ")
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
                suggestions = Array(list.prefix(7))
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
