#if DEBUG && targetEnvironment(simulator)
import Combine
import SwiftUI
import ScritaCore

/// XCUITest supplies strings only. No provider credentials, HTTP or microphone
/// are required. Do not persist these messages to the project repository.
struct ChatSimulatorFixture: ViewModifier {
    let vm: StudioViewModel
    let voice: VoiceComposer
    @State private var sawKeyboard = false
    private let arguments = ProcessInfo.processInfo.arguments
    private let environment = ProcessInfo.processInfo.environment

    func body(content: Content) -> some View {
        content
            .onChange(of: vm.project?.id, initial: true) { _, id in
                guard id != nil else { return }
                if let source = environment["SCRITA_UI_MARKDOWN"] {
                    let reasoning = environment["SCRITA_UI_REASONING"]
                    let parsed = AssistantReply(source)
                    var reply = ChatMessage(role: .assistant, text: parsed.displayText(applied: false),
                                            reasoningText: reasoning, reasoningDurationSeconds: 2)
                    reply.card = parsed.card
                    let prompt = ChatMessage(role: .user, text: "**锁屏组件**怎么排版？")
                    vm.isStageCollapsed = true
                    vm.project?.messages = [prompt, reply]
                    if arguments.contains("-testChatStream") {
                        vm.isGenerating = true
                        vm.activePlaceholderId = reply.id
                        vm.liveStreamSnapshot = .init(reasoningText: reasoning ?? "", contentText: source, reasoningSeconds: 2)
                        vm.isLiveReasoningExpanded = true
                    } else {
                        vm.expandedReasoningIds.insert(reply.id)
                    }
                }
                if arguments.contains("-testVoiceGesture"), arguments.contains("-testVoicePanel") {
                    voice.begin(for: vm, language: "zh-Hans", haptics: false)
                    if arguments.contains("-testCancelZone") { voice.move(-84) }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                if arguments.contains("-watchComposerKeyboard") { sawKeyboard = true }
            }
            .overlay(alignment: .topTrailing) {
                if sawKeyboard {
                    Text("键盘已打开")
                        .font(.caption)
                        .accessibilityIdentifier("test.keyboardShown")
                        .allowsHitTesting(false)
                }
            }
    }
}
#endif
