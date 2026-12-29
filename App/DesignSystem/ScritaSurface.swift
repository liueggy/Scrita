import SwiftUI

/// Nothing × Lovable Editorial palette: warm archival paper light mode, matte OLED carbon dark mode, zero gradients.
enum ScritaTheme {
    static func canvasBackground(isDark: Bool) -> Color {
        isDark ? Color(hex: "#0B0B0A") : Color(hex: "#F6F3EC")
    }

    static func elevatedCanvas(isDark: Bool) -> Color {
        isDark ? Color(hex: "#131311") : Color(hex: "#ECE8DE")
    }

    static func cardBackground(isDark: Bool) -> Color {
        isDark ? Color(hex: "#171715") : Color(hex: "#FFFFFF")
    }

    static func subtleFill(isDark: Bool) -> Color {
        isDark ? Color(hex: "#232320") : Color(hex: "#EBE6DA")
    }

    static func border(isDark: Bool) -> Color {
        isDark ? Color(hex: "#2C2C27") : Color(hex: "#E1DBD0")
    }

    static func strongBorder(isDark: Bool) -> Color {
        isDark ? Color(hex: "#3C3C35") : Color(hex: "#CFC8B8")
    }

    static func inkPrimary(isDark: Bool) -> Color {
        isDark ? Color(hex: "#F5F3EE") : Color(hex: "#161615")
    }

    static func inkSecondary(isDark: Bool) -> Color {
        isDark ? Color(hex: "#A19E95") : Color(hex: "#666259")
    }

    static func inkTertiary(isDark: Bool) -> Color {
        isDark ? Color(hex: "#6D6A62") : Color(hex: "#969084")
    }

    static func inkOnPrimary(isDark: Bool) -> Color {
        isDark ? Color(hex: "#121211") : Color(hex: "#FFFFFF")
    }

    static func signalGreen(isDark: Bool) -> Color {
        isDark ? Color(hex: "#22C55E") : Color(hex: "#15803D")
    }

    static func signalAmber(isDark: Bool) -> Color {
        isDark ? Color(hex: "#F59E0B") : Color(hex: "#D97706")
    }

    static func signalRed(isDark: Bool) -> Color {
        isDark ? Color(hex: "#FF453A") : Color(hex: "#D71921")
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
    var elevated: Bool

    private var isDark: Bool { colorScheme == .dark }

    func body(content: Content) -> some View {
        content
            .background(
                ScritaTheme.cardBackground(isDark: isDark),
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.75)
            )
            .shadow(
                color: elevated ? .black.opacity(isDark ? 0.24 : 0.035) : .clear,
                radius: elevated ? 8 : 0,
                y: elevated ? 2 : 0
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
            .font(.caption.weight(active ? .semibold : .medium))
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
            .background(active ? accent.opacity(0.14) : ScritaTheme.cardBackground(isDark: isDark), in: Circle())
            .overlay(
                Circle()
                    .strokeBorder(active ? accent.opacity(0.32) : ScritaTheme.border(isDark: isDark), lineWidth: 0.75)
            )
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

    func scritaCardSurface(cornerRadius: CGFloat = 16, elevated: Bool = true) -> some View {
        modifier(ScritaCardSurfaceModifier(cornerRadius: cornerRadius, elevated: elevated))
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

    static func medium(enabled: Bool) {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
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
            .offset(y: ready ? 0 : 10)
            .scaleEffect(ready ? 1 : 0.988, anchor: .top)
            .onAppear {
                guard !appeared else { return }
                withAnimation(animate ? .spring(duration: 0.42, bounce: 0.10).delay(delay) : nil) {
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
