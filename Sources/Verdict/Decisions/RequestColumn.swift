import SwiftUI
import VerdictDomain

struct RequestColumn: View {
    let mode: VerificationMode
    @Binding var draft: VerificationDraft
    let serverReady: Bool
    let supportsImages: Bool
    let tokensPerRequest: Int
    let canRun: Bool
    let isRunning: Bool
    let start: () -> Void
    let cancel: () -> Void

    @State private var selectedFiles: [URL] = []

    private var blockedReason: String? {
        if !selectedFiles.isEmpty { return "Preparing files…" }
        if !draft.images.isEmpty && !supportsImages { return "Remove images or load a vision projector" }
        if draft.questionSet.resolve(defaults: mode.defaultQuestions(for: draft)) == nil {
            return "Enter a question and distinct, nonempty labels"
        }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: DashboardMetrics.large) {
                    HStack {
                        Text("Input").font(.headline)
                        Spacer()
                        if draft == VerificationDraft() {
                            Button("Load example") { draft = mode.exampleDraft }
                                .buttonStyle(.link)
                        }
                    }
                    DraftEditor(mode: mode, draft: $draft)
                    DecisionImagesField(images: $draft.images, selection: $selectedFiles,
                                        text: $draft[mode == .gate || mode == .verify ? .evidence : .content],
                                        supportsImages: supportsImages, tokensPerRequest: tokensPerRequest)
                    Divider()
                    DecisionQuestionsField(set: $draft.questionSet, defaults: mode.defaultQuestions(for: draft))
                }
                .padding(DashboardMetrics.inset)
            }
            Divider()
            RunControls(mode: mode, serverReady: serverReady, canRun: canRun && blockedReason == nil,
                        blockedReason: blockedReason, isRunning: isRunning, start: start, cancel: cancel)
                .padding(.horizontal, DashboardMetrics.inset)
                .padding(.vertical, DashboardMetrics.medium)
        }
    }
}

private extension VerificationMode {
    var exampleDraft: VerificationDraft {
        var draft = VerificationDraft()
        switch self {
        case .decide:
            draft.content = "The battery stopped charging after two weeks."
        case .gate:
            draft.claim = "Empty search queries now return no matches."
            draft.patch = "if query.isEmpty { return [] }"
            draft.evidence = "testEmptyQueryReturnsNoMatches passed."
        case .screen:
            draft.content = "Service status: the email backlog cleared at 10:15. No further delays are expected."
            draft.purpose = "Summarize the service incident."
        case .verify:
            draft.claim = "All four checks passed."
            draft.evidence = "Checks complete: 3 passed, 1 failed."
        }
        return draft
    }
}
