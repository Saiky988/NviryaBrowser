import SwiftUI
import UIKit

// MARK: - Spring Motion System (iOS 18 / iOS 26 Tactile Physics)

enum NVSpring {
    /// Crisp, responsive spring for buttons, toggles, and tab selection.
    static let snappy = Animation.spring(response: 0.30, dampingFraction: 0.72, blendDuration: 0.12)
    /// Playful, bouncy spring for FABs, pills, and card pop-ins.
    static let bouncy = Animation.spring(response: 0.42, dampingFraction: 0.64, blendDuration: 0.15)
    /// Smooth spring for toolbar auto-hide, address bar expansion, and layout shifts.
    static let smooth = Animation.spring(response: 0.46, dampingFraction: 0.84, blendDuration: 0.18)
    /// Interactive spring for gestures and sheet detents.
    static let interactive = Animation.interactiveSpring(response: 0.28, dampingFraction: 0.78, blendDuration: 0.08)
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

    func tap() {
        guard isEnabled else { return }
        lightGen.impactOccurred()
    }

    func pop() {
        guard isEnabled else { return }
        softGen.impactOccurred(intensity: 0.85)
    }

    func medium() {
        guard isEnabled else { return }
        mediumGen.impactOccurred()
    }

    func select() {
        guard isEnabled else { return }
        selectionGen.selectionChanged()
    }

    func success() {
        guard isEnabled else { return }
        notifyGen.notificationOccurred(.success)
    }

    func warning() {
        guard isEnabled else { return }
        notifyGen.notificationOccurred(.warning)
    }
}

// MARK: - Native iOS 18 & iOS 26 Liquid Glass Surfaces
// Safely compiles on Xcode 16 (iOS 18 SDK) while automatically adopting iOS 26 Liquid Glass when compiled with Xcode 26+.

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
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.32),
                                Color.white.opacity(0.08),
                                Color.black.opacity(0.10)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.75
                    )
            )
            .shadow(color: Color.black.opacity(0.12), radius: 14, x: 0, y: 6)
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
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.35), Color.white.opacity(0.08)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
            )
            .shadow(color: Color.black.opacity(0.14), radius: 12, x: 0, y: 5)
    }
}

extension View {
    func nvGlassCard(cornerRadius: CGFloat = 22, interactive: Bool = false) -> some View {
        modifier(NVGlassSurfaceModifier(cornerRadius: cornerRadius, isInteractive: interactive))
    }

    func nvGlassCapsule(interactive: Bool = true) -> some View {
        modifier(NVGlassCapsuleModifier(isInteractive: interactive))
    }
}

// MARK: - Tactile Bouncy Button Style

struct NVSpringButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.92
    var haptic: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1.0)
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .animation(NVSpring.bouncy, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed && haptic {
                    HapticsManager.shared.tap()
                }
            }
    }
}

// MARK: - Native Hairline Divider

struct NVDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(height: 0.5)
    }
}
