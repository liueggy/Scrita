import SwiftUI

/// Nothing × Lovable Editorial palette: warm paper light mode, matte ink dark mode, zero gradients.
enum ScritaTheme {
    static func canvasBackground(isDark: Bool) -> Color {
        isDark ? Color(hex: "#0D0D0C") : Color(hex: "#F7F4ED")
    }

    static func cardBackground(isDark: Bool) -> Color {
        isDark ? Color(hex: "#171715") : Color(hex: "#FFFFFF")
    }

    static func subtleFill(isDark: Bool) -> Color {
        isDark ? Color(hex: "#232320") : Color(hex: "#EFECE3")
    }

    static func border(isDark: Bool) -> Color {
        isDark ? Color(hex: "#2C2C28") : Color(hex: "#E4DFD2")
    }

    static func inkPrimary(isDark: Bool) -> Color {
        isDark ? Color(hex: "#F5F3EE") : Color(hex: "#181817")
    }

    static func inkOnPrimary(isDark: Bool) -> Color {
        isDark ? Color(hex: "#141413") : Color(hex: "#FFFFFF")
    }
}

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
    @Environment(\.colorScheme) private var colorScheme
    var cornerRadius: CGFloat
    var isCapsule: Bool
    var interactive: Bool

    private var isDark: Bool { colorScheme == .dark }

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
                    .background(ScritaTheme.cardBackground(isDark: isDark), in: Capsule())
                    .overlay(Capsule().strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.75))
            } else {
                content
                    .background(ScritaTheme.cardBackground(isDark: isDark), in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.75))
            }
        }
    }
}

struct ScritaCardSurfaceModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var cornerRadius: CGFloat

    private var isDark: Bool { colorScheme == .dark }

    func body(content: Content) -> some View {
        content
            .background(ScritaTheme.cardBackground(isDark: isDark), in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.75)
            )
    }
}

struct ScritaChipSurfaceModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var active: Bool
    var height: CGFloat

    private var isDark: Bool { colorScheme == .dark }

    func body(content: Content) -> some View {
        content
            .font(.caption.weight(.medium))
            .foregroundStyle(active ? ScritaTheme.inkOnPrimary(isDark: isDark) : ScritaTheme.inkPrimary(isDark: isDark))
            .padding(.horizontal, 12)
            .frame(height: height, alignment: .center)
            .background(
                active ? ScritaTheme.inkPrimary(isDark: isDark) : ScritaTheme.cardBackground(isDark: isDark),
                in: Capsule()
            )
            .overlay(
                Capsule()
                    .strokeBorder(active ? Color.clear : ScritaTheme.border(isDark: isDark), lineWidth: 0.75)
            )
    }
}

struct ScritaIconCircleModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var size: CGFloat
    var active: Bool
    var accent: Color

    private var isDark: Bool { colorScheme == .dark }

    func body(content: Content) -> some View {
        content
            .foregroundStyle(active ? accent : ScritaTheme.inkPrimary(isDark: isDark))
            .frame(width: size, height: size, alignment: .center)
            .background(active ? accent.opacity(0.14) : ScritaTheme.subtleFill(isDark: isDark), in: Circle())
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
        modifier(ScritaCardSurfaceModifier(cornerRadius: cornerRadius))
    }

    func scritaChipSurface(active: Bool, height: CGFloat = 30) -> some View {
        modifier(ScritaChipSurfaceModifier(active: active, height: height))
    }

    func scritaIconCircle(size: CGFloat = 30, active: Bool = false, accent: Color) -> some View {
        modifier(ScritaIconCircleModifier(size: size, active: active, accent: accent))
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

/// Reveal content in place. No splash overlay, delayed input or layout reflow.
private struct ScritaEntrance: ViewModifier {
    @Environment(ScritaStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    let delay: Double

    func body(content: Content) -> some View {
        let animate = store.settings.studio.animatedEntrance && !reduceMotion
        let ready = appeared || !animate
        content
            .opacity(ready ? 1 : 0)
            .offset(y: ready ? 0 : 12)
            .scaleEffect(ready ? 1 : 0.985, anchor: .top)
            .onAppear {
                guard !appeared else { return }
                withAnimation(animate ? .spring(duration: 0.44, bounce: 0.12).delay(delay) : nil) {
                    appeared = true
                }
            }
    }
}

extension View {
    func scritaEntrance(delay: Double = 0) -> some View {
        modifier(ScritaEntrance(delay: delay))
    }
}
