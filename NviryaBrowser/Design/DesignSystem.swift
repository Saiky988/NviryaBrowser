import SwiftUI
import UIKit

// MARK: - Design Tokens (Quiet, Editorial, Zero AI Slop)

enum NVSpace {
    static let xs: CGFloat = 6
    static let sm: CGFloat = 10
    static let md: CGFloat = 16
    static let lg: CGFloat = 20
    static let xl: CGFloat = 28
}

enum NVRadius {
    static let sm: CGFloat = 10
    static let md: CGFloat = 14
    static let lg: CGFloat = 18
}

// MARK: - Spring Motion System

enum NVSpring {
    static let snappy = Animation.spring(response: 0.26, dampingFraction: 0.80, blendDuration: 0.08)
    static let bouncy = Animation.spring(response: 0.36, dampingFraction: 0.72, blendDuration: 0.12)
    static let smooth = Animation.spring(response: 0.40, dampingFraction: 0.88, blendDuration: 0.14)
    static let interactive = Animation.interactiveSpring(response: 0.24, dampingFraction: 0.82, blendDuration: 0.06)
}

// MARK: - Haptics

@MainActor
final class HapticsManager {
    static let shared = HapticsManager()
    var isEnabled: Bool = true

    private let lightGen = UIImpactFeedbackGenerator(style: .light)
    private let mediumGen = UIImpactFeedbackGenerator(style: .medium)
    private let softGen = UIImpactFeedbackGenerator(style: .soft)
    private let selectionGen = UISelectionFeedbackGenerator()
    private let notifyGen = UINotificationFeedbackGenerator()

    func tap() { guard isEnabled else { return }; lightGen.impactOccurred() }
    func pop() { guard isEnabled else { return }; softGen.impactOccurred(intensity: 0.8) }
    func medium() { guard isEnabled else { return }; mediumGen.impactOccurred() }
    func select() { guard isEnabled else { return }; selectionGen.selectionChanged() }
    func success() { guard isEnabled else { return }; notifyGen.notificationOccurred(.success) }
    func warning() { guard isEnabled else { return }; notifyGen.notificationOccurred(.warning) }
}

// MARK: - Adaptive Glass Surfaces (iOS 18 Material / iOS 26 Liquid Glass)

struct NVGlassSurfaceModifier: ViewModifier {
    var cornerRadius: CGFloat
    var isInteractive: Bool = false

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content
                .glassEffect(isInteractive ? .regular.interactive() : .regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            ios18Glass(content)
        }
        #else
        ios18Glass(content)
        #endif
    }

    @ViewBuilder
    private func ios18Glass(_ content: Content) -> some View {
        content
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
            )
            .shadow(color: Color.black.opacity(0.07), radius: 10, x: 0, y: 3)
    }
}

struct NVGlassCapsuleModifier: ViewModifier {
    var isInteractive: Bool = true

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content
                .glassEffect(isInteractive ? .regular.interactive() : .regular, in: .capsule)
        } else {
            ios18Capsule(content)
        }
        #else
        ios18Capsule(content)
        #endif
    }

    @ViewBuilder
    private func ios18Capsule(_ content: Content) -> some View {
        content
            .background(.regularMaterial, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.5)
            )
            .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 3)
    }
}

extension View {
    func nvGlassCard(cornerRadius: CGFloat = NVRadius.lg, interactive: Bool = false) -> some View {
        modifier(NVGlassSurfaceModifier(cornerRadius: cornerRadius, isInteractive: interactive))
    }

    func nvGlassCapsule(interactive: Bool = true) -> some View {
        modifier(NVGlassCapsuleModifier(isInteractive: interactive))
    }
}

// MARK: - Subtle Tactile Button Style

struct NVSpringButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.94
    var haptic: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1.0)
            .opacity(configuration.isPressed ? 0.78 : 1.0)
            .animation(NVSpring.snappy, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed && haptic {
                    HapticsManager.shared.tap()
                }
            }
    }
}

// MARK: - Monochrome Row Icon (Replaces rainbow squircle icon walls)

struct NVRowIcon: View {
    let symbol: String
    var tint: Color = .secondary
    var size: CGFloat = 17
    var boxWidth: CGFloat = 24

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size, weight: .regular))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(tint)
            .frame(width: boxWidth, alignment: .center)
    }
}

// MARK: - Minimal Adaptive Launch Overlay

struct NVSplashOverlayView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var logoScale: CGFloat = 0.96
    @State private var wordmarkOpacity: Double = 0.0

    var body: some View {
        ZStack {
            Color("LaunchBackground")
                .ignoresSafeArea()

            Image("LaunchLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 84, height: 84)
                .scaleEffect(logoScale)

            VStack {
                Spacer()
                Text("Nvirya")
                    .font(.system(size: 19, weight: .medium, design: .default))
                    .tracking(0.3)
                    .foregroundStyle(colorScheme == .dark ? Color.white.opacity(0.45) : Color.black.opacity(0.32))
                    .opacity(wordmarkOpacity)
                    .padding(.bottom, 34)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.28)) {
                logoScale = 1.0
                wordmarkOpacity = 1.0
            }
        }
    }
}

// MARK: - Auto-Select-All UITextField for Address Bar

struct SelectAllAddressField: UIViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var onSubmit: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UITextField {
        let tf = UITextField()
        tf.delegate = context.coordinator
        tf.placeholder = placeholder
        tf.font = .systemFont(ofSize: 16, weight: .regular)
        tf.autocapitalizationType = .none
        tf.autocorrectionType = .no
        tf.keyboardType = .webSearch
        tf.returnKeyType = .go
        tf.clearButtonMode = .never
        tf.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        tf.addTarget(context.coordinator, action: #selector(Coordinator.textChanged(_:)), for: .editingChanged)
        DispatchQueue.main.async {
            tf.becomeFirstResponder()
            if !(tf.text ?? "").isEmpty {
                tf.selectAll(nil)
            }
        }
        return tf
    }

    func updateUIView(_ uiView: UITextField, context: Context) {
        if uiView.text != text {
            uiView.text = text
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: SelectAllAddressField
        init(_ parent: SelectAllAddressField) { self.parent = parent }

        @objc func textChanged(_ sender: UITextField) {
            parent.text = sender.text ?? ""
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            parent.onSubmit()
            return true
        }
    }
}

// MARK: - Orientation Manager

enum OrientationManager {
    static var currentMask: UIInterfaceOrientationMask {
        .allButUpsideDown
    }

    @MainActor
    static func applyDesktopMode(_ enabled: Bool) {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first else { return }
        for window in scene.windows {
            window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        }
    }
}

// MARK: - Hairline Divider

struct NVDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(height: 0.5)
    }
}

// MARK: - In-Memory Favicon Cache

@MainActor
final class FaviconImageCache {
    static let shared = FaviconImageCache()
    private let cache = NSCache<NSString, UIImage>()
    private var inFlight: [String: Task<UIImage?, Never>] = [:]

    private init() {
        cache.countLimit = 180
        cache.totalCostLimit = 16 * 1024 * 1024
    }

    func cachedImage(forHost host: String) -> UIImage? {
        cache.object(forKey: host as NSString)
    }

    func loadImage(forHost host: String) async -> UIImage? {
        if let existing = cache.object(forKey: host as NSString) {
            return existing
        }
        if let task = inFlight[host] {
            return await task.value
        }
        let task = Task<UIImage?, Never> {
            guard let url = URL(string: "https://www.google.com/s2/favicons?sz=128&domain=\(host)") else {
                return nil
            }
            var req = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 6)
            req.httpShouldHandleCookies = false
            guard let (data, resp) = try? await URLSession.shared.data(for: req),
                  let http = resp as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  let img = UIImage(data: data) else {
                return nil
            }
            return img
        }
        inFlight[host] = task
        let result = await task.value
        inFlight.removeValue(forKey: host)
        if let result {
            cache.setObject(result, forKey: host as NSString)
        }
        return result
    }
}

// MARK: - Website Favicon View

struct WebsiteFaviconView: View {
    let urlString: String
    var fallbackSymbol: String = "globe"
    var size: CGFloat = 28
    var tint: Color = .secondary

    @State private var loadedImage: UIImage?

    private var host: String {
        URL(string: urlString)?.host?.lowercased() ?? ""
    }

    var body: some View {
        Group {
            if let img = loadedImage ?? (host.isEmpty ? nil : FaviconImageCache.shared.cachedImage(forHost: host)) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            } else {
                Image(systemName: fallbackSymbol)
                    .font(.system(size: size * 0.62, weight: .regular))
                    .foregroundStyle(tint)
                    .frame(width: size, height: size)
            }
        }
        .task(id: host) {
            guard !host.isEmpty else {
                loadedImage = nil
                return
            }
            if let cached = FaviconImageCache.shared.cachedImage(forHost: host) {
                loadedImage = cached
                return
            }
            loadedImage = await FaviconImageCache.shared.loadImage(forHost: host)
        }
    }
}
