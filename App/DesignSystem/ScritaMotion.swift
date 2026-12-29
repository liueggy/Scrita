import SwiftUI

/// Tactile micro-interactions, sliding segmented controls, status pulses, and instrument primitives.
/// All motion primitives automatically respect `accessibilityReduceMotion` and user studio preferences.
struct ScritaPressableButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var scale: CGFloat = 0.965
    var pressedOpacity: Double = 0.86

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1.0)
            .opacity(configuration.isPressed ? pressedOpacity : 1.0)
            .animation(
                reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.72),
                value: configuration.isPressed
            )
    }
}

extension ButtonStyle where Self == ScritaPressableButtonStyle {
    static var scritaPressable: ScritaPressableButtonStyle {
        ScritaPressableButtonStyle()
    }

    static func scritaPressable(scale: CGFloat = 0.965, opacity: Double = 0.86) -> ScritaPressableButtonStyle {
        ScritaPressableButtonStyle(scale: scale, pressedOpacity: opacity)
    }
}

/// Commercial-grade animated segmented switcher with `matchedGeometryEffect`, optional SF Symbol, and live badge.
struct ScritaSegmentItem<ID: Hashable>: Identifiable {
    let id: ID
    let title: String
    var symbol: String? = nil
    var badge: String? = nil
    var badgeTint: Color? = nil
    var accessibilityID: String? = nil
}

struct ScritaSegmentedBar<ID: Hashable>: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var namespace

    let items: [ScritaSegmentItem<ID>]
    @Binding var selection: ID
    var accent: Color
    var height: CGFloat = 36

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                let active = selection == item.id
                Button {
                    guard selection != item.id else { return }
                    ScritaHaptics.selection(enabled: store.settings.enableHaptics)
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.14)) {
                        selection = item.id
                    }
                } label: {
                    HStack(spacing: 5) {
                        if let symbol = item.symbol {
                            Image(systemName: symbol)
                                .font(.system(size: 11, weight: active ? .semibold : .medium))
                                .foregroundStyle(active ? accent : ScritaTheme.inkSecondary(isDark: isDark))
                        }
                        Text(item.title)
                            .font(.caption.weight(active ? .semibold : .medium))
                            .foregroundStyle(active ? ScritaTheme.inkPrimary(isDark: isDark) : ScritaTheme.inkSecondary(isDark: isDark))
                            .lineLimit(1)
                        if let badge = item.badge, !badge.isEmpty {
                            let tint = item.badgeTint ?? (active ? accent : ScritaTheme.inkSecondary(isDark: isDark))
                            Text(badge)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(tint)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(
                                    tint.opacity(active ? 0.15 : 0.11),
                                    in: Capsule()
                                )
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: height - 6)
                    .background {
                        if active {
                            Capsule()
                                .fill(ScritaTheme.cardBackground(isDark: isDark))
                                .overlay(
                                    Capsule()
                                        .strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.75)
                                )
                                .shadow(color: .black.opacity(isDark ? 0.28 : 0.05), radius: 4, y: 1)
                                .matchedGeometryEffect(id: "segment.active", in: namespace)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(active ? .isSelected : [])
                .modifier(OptionalAccessibilityID(id: item.accessibilityID))
            }
        }
        .padding(3)
        .background(ScritaTheme.elevatedCanvas(isDark: isDark), in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(ScritaTheme.border(isDark: isDark), lineWidth: 0.75)
        )
    }
}

struct OptionalAccessibilityID: ViewModifier {
    let id: String?

    func body(content: Content) -> some View {
        if let id, !id.isEmpty {
            content.accessibilityIdentifier(id)
        } else {
            content
        }
    }
}

/// Subtle breathing status dot for live sessions, active network, or streaming indicators.
struct ScritaStatusPulseDot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let color: Color
    var pulsing: Bool = false
    var size: CGFloat = 7

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !pulsing || reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let pulse = (pulsing && !reduceMotion) ? (0.5 + 0.5 * sin(t * 3.6)) : 0.0
            ZStack {
                if pulsing && !reduceMotion {
                    Circle()
                        .fill(color.opacity(0.28 * (1.0 - pulse * 0.5)))
                        .frame(width: size + 6 * pulse, height: size + 6 * pulse)
                }
                Circle()
                    .fill(color)
                    .frame(width: size, height: size)
            }
            .frame(width: size + 6, height: size + 6)
        }
        .accessibilityHidden(true)
    }
}

/// Rounded-square icon container used across Settings, Blueprint cards, and Studio headers.
struct ScritaIconBadge: View {
    @Environment(\.colorScheme) private var colorScheme
    let symbol: String
    let tint: Color
    var size: CGFloat = 28
    var filled: Bool = false

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(filled ? .white : tint)
            .frame(width: size, height: size)
            .background(
                filled ? tint : tint.opacity(isDark ? 0.18 : 0.11),
                in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .strokeBorder(filled ? Color.clear : tint.opacity(isDark ? 0.24 : 0.16), lineWidth: 0.6)
            )
    }
}

/// Nothing-inspired monospaced telemetry instrument tile.
struct ScritaMetricTile: View {
    @Environment(\.colorScheme) private var colorScheme
    let label: String
    let value: String
    var statusColor: Color? = nil

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                if let statusColor {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 5, height: 5)
                }
                Text(label)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(ScritaTheme.inkTertiary(isDark: isDark))
                    .lineLimit(1)
            }
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(ScritaTheme.inkPrimary(isDark: isDark))
                .lineLimit(1)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .scritaCardSurface(cornerRadius: 12, elevated: false)
    }
}
