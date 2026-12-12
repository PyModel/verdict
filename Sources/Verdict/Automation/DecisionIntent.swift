import AppIntents
import Foundation
import VerdictDomain

struct DecisionIntent: AppIntent {
    static let title: LocalizedStringResource = "Ask Verdict"
    static let description = IntentDescription(
        "Ask a yes or no question about text. Returns JSON with the probability of yes in answers.q1.noul."
    )

    @Parameter(title: "Text", inputConnectionBehavior: .connectToPreviousIntentResult) var text: String
    @Parameter(title: "Question") var question: String

    static var parameterSummary: some ParameterSummary {
        Summary("Ask \(\.$question) about \(\.$text)")
    }

    @MainActor private static var activeGateway: (() -> (any DecisionsGateway)?)?

    @MainActor
    static func configure(gateway: any DecisionsGateway, isReady: @escaping @MainActor () -> Bool) {
        activeGateway = { isReady() ? gateway : nil }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard let gateway = Self.activeGateway?() else { throw Failure.notReady }
        return .result(value: try await Self.ask(text: text, question: question, using: gateway))
    }

    static func ask(text: String, question: String, using gateway: any DecisionsGateway) async throws -> String {
        try Task.checkCancellation()
        var draft = VerificationDraft()
        draft.content = text
        draft.questionSet.select(.single)
        draft.questionSet.questions[0].kind = .noul
        draft.questionSet.questions[0].prompt = question
        guard let request = VerificationMode.decide.request(from: draft) else { throw Failure.emptyInput }
        let response: DecisionResponse
        do {
            response = try await gateway.send(request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            throw Failure.request(error as? DecisionsError)
        }
        try Task.checkCancellation()
        guard case .noul(let probability, _) = response.answer("q1")?.outcome,
              (0...1).contains(probability) else { throw Failure.request(nil) }
        return response.rawJSON
    }

    enum Failure: LocalizedError {
        case notReady
        case emptyInput
        case request(DecisionsError?)

        var errorDescription: String? {
            switch self {
            case .notReady, .request(.unreachable):
                "Start Verdict and wait for a model to be ready."
            case .emptyInput:
                "Provide text and a yes or no question."
            case .request(.missingSecret), .request(.unauthorized):
                "Check the key or password in Verdict connection settings."
            case .request(.timedOut):
                "Verdict timed out. Check the model status and try again."
            case .request(.inputTooLong):
                "Shorten the text or the question and try again."
            case .request(.server(let status, _)):
                "Verdict returned HTTP \(status). Check the server log."
            case .request:
                "Verdict could not return a valid answer. Check the model and try again."
            }
        }
    }
}
