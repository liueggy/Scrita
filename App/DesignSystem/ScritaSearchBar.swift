import SwiftUI

/// Keep search in the content layout. A collapsing navigation search controller
/// can be left over the large title when the user taps the status bar on iOS 26.
struct ScritaSearchBar: View {
    @Binding var text: String
    let prompt: String
    let id: String
    @FocusState private var focused: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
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
                            .frame(width: 32, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("清空搜索")
                    .accessibilityIdentifier(id + ".clear")
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 8)
            .frame(minHeight: 44)
            .background(ScritaTheme.subtleFill(isDark: colorScheme == .dark), in: Capsule())
            .overlay(Capsule().strokeBorder(.tint.opacity(focused ? 0.72 : 0), lineWidth: 1.25))
            if focused {
                Button("取消") {
                    text = ""
                    focused = false
                }
                .fixedSize()
                .frame(minHeight: 44)
                .accessibilityIdentifier(id + ".cancel")
            }
        }
        .font(.subheadline)
    }
}
