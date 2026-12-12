import Foundation

public struct QuestionTemplate: Codable, Identifiable, Equatable, Sendable {
    private struct Question: Codable, Equatable, Sendable {
        let prompt: String
        let kind: DecisionQuestion.Kind
        let labels: [String]

        var draft: DraftQuestion {
            var result = DraftQuestion()
            result.prompt = prompt
            result.kind = kind
            switch kind {
            case .choice: result.choices = labels.map(DraftQuestion.Label.init)
            case .score: result.levels = labels.map(DraftQuestion.Label.init)
            case .noul: break
            }
            return result
        }
    }

    public var id: String { name.lowercased() }
    public let name: String
    private let questions: [Question]

    public init?(name: String, set: DraftQuestionSet) {
        let name = name.trimmed
        guard !name.isEmpty, name.count <= 80, set.selection != .preset,
              let active = set.resolve(defaults: []), !active.isEmpty else { return nil }
        self.name = name
        questions = active.map { Question(prompt: $0.title, kind: $0.kind, labels: $0.options.map(\.title)) }
    }

    public var questionSet: DraftQuestionSet {
        var set = DraftQuestionSet()
        set.questions = questions.map(\.draft)
        set.select(questions.count == 1 ? .single : .multiple)
        return set
    }

    public static func decodeLibrary(_ data: Data) throws -> [Self] {
        if data.isEmpty { return [] }
        let result = try JSONDecoder().decode([Self].self, from: data)
        guard Set(result.map(\.id)).count == result.count,
              result.allSatisfy({ Self(name: $0.name, set: $0.questionSet) == $0 }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return result
    }
}
