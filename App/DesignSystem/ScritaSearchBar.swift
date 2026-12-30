import SwiftUI

/// Keep search in the content layout. A collapsing navigation search controller
/// can be left over the large title when the user taps the status bar on iOS 26.
struct ScritaSearchBar: View {
    @Binding var text: String
    let prompt: String
    let id: String
    @FocusState private var focused: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(focused ? .primary : ScritaTheme.inkSecondary(isDark: isDark))
                    .accessibilityHidden(true)
                TextField(prompt, text: $text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused($focused)
                    .onSubmit { focused = false }
                    .accessibilityIdentifier(id)
                if !text.isEmpty {
                    Button {
                        text = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("清空搜索")
                    .accessibilityIdentifier(id + ".clear")
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, text.isEmpty ? 8 : 2)
            .frame(minHeight: 44)
            .background(ScritaTheme.cardBackground(isDark: isDark), in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(
                        focused ? AnyShapeStyle(.tint) : AnyShapeStyle(ScritaTheme.border(isDark: isDark)),
                        lineWidth: focused ? 1.35 : 0.75
                    )
                    .allowsHitTesting(false)
            )
            .shadow(color: .black.opacity(isDark ? 0.2 : 0.025), radius: 5, y: 1)
            // The text baseline occupies only half the capsule. Make the icon
            // and padding focus the same field without taking over cursor taps.
            .contentShape(Capsule())
            .simultaneousGesture(TapGesture().onEnded {
                if !focused { focused = true }
            })

            // Keep an exit after Return, a drag or a visit to a detail page.
            if focused || !text.isEmpty {
                Button("取消") {
                    text = ""
                    focused = false
                }
                .font(.subheadline.weight(.medium))
                .fixedSize()
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
                .accessibilityIdentifier(id + ".cancel")
                .transition(reduceMotion ? .identity : .move(edge: .trailing).combined(with: .opacity))
            }
        }
        .font(.subheadline)
        .animation(reduceMotion ? nil : .spring(duration: 0.25, bounce: 0.1), value: focused)
    }
}
