import SwiftUI

/// Adaptive surface helpers strictly driven by OS version (`#available(iOS 26.0, *)`).
/// Uses Apple's official Liquid Glass APIs on iOS 26+ and clean solid cards on iOS 17–18.
struct ScritaGlassContainer<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: Content

    init(spacing: CGFloat = 8, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content
            }
        } else {
            content
        }
    }
}

struct ScritaControlSurfaceModifier: ViewModifier {
    var cornerRadius: CGFloat
    var isCapsule: Bool
    var interactive: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            if isCapsule {
                content.glassEffect(interactive ? .regular.interactive() : .regular, in: .capsule)
            } else {
                content.glassEffect(interactive ? .regular.interactive() : .regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            }
        } else {
            if isCapsule {
                content
                    .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color(.separator), lineWidth: 0.5))
            } else {
                content
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(Color(.separator), lineWidth: 0.5))
            }
        }
    }
}

struct ScritaPrimaryButtonStyleModifier: ViewModifier {
    var tint: Color

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .buttonStyle(.glassProminent)
                .tint(tint)
        } else {
            content
                .buttonStyle(.borderedProminent)
                .tint(tint)
        }
    }
}

struct ScritaSecondaryButtonStyleModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.buttonStyle(.glass)
        } else {
            content.buttonStyle(.bordered)
        }
    }
}

extension View {
    func scritaControlCapsule(interactive: Bool = true) -> some View {
        modifier(ScritaControlSurfaceModifier(cornerRadius: 0, isCapsule: true, interactive: interactive))
    }

    func scritaControlSurface(cornerRadius: CGFloat = 16, interactive: Bool = false) -> some View {
        modifier(ScritaControlSurfaceModifier(cornerRadius: cornerRadius, isCapsule: false, interactive: interactive))
    }

    func scritaPrimaryButton(tint: Color) -> some View {
        modifier(ScritaPrimaryButtonStyleModifier(tint: tint))
    }

    func scritaSecondaryButton() -> some View {
        modifier(ScritaSecondaryButtonStyleModifier())
    }

    func scritaCardSurface(cornerRadius: CGFloat = 16) -> some View {
        self
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color(.separator).opacity(0.65), lineWidth: 0.5)
            )
    }
}

@MainActor
enum ScritaHaptics {
    static func selection(enabled: Bool) {
        guard enabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func light(enabled: Bool) {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func success(enabled: Bool) {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning(enabled: Bool) {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}
