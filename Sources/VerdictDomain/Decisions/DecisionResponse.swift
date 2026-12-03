import Foundation

public struct DecisionResponse: Equatable, Sendable {
    public struct Row: Equatable, Sendable, Identifiable {
        public let key: String
        public let title: String
        public let probability: Double
        public let tone: DecisionTone
        public var id: String { key }

        public init(key: String, title: String, probability: Double, tone: DecisionTone = .neutral) {
            self.key = key
            self.title = title
            self.probability = probability
            self.tone = tone
        }
    }

    public enum Outcome: Equatable, Sendable {
        case choice(selected: DecisionQuestion.Option, probability: Double, distribution: [Row])
        case noul(probability: Double, tone: DecisionTone)
        case score(value: Double, distribution: [Row])
    }

    public struct Answer: Equatable, Sendable, Identifiable {
        public let question: DecisionQuestion
        public let outcome: Outcome
        public var id: String { question.key }

        public init(question: DecisionQuestion, outcome: Outcome) {
            self.question = question
            self.outcome = outcome
        }

        public var choice: DecisionQuestion.Option? {
            if case .choice(let selected, _, _) = outcome { selected } else { nil }
        }

        public var rows: [Row] {
            switch outcome {
            case .choice(_, _, let distribution), .score(_, let distribution):
                distribution
            case .noul(let probability, let tone):
                [Row(key: question.key, title: question.title, probability: probability, tone: tone)]
            }
        }
    }

    public let answers: [Answer]
    public let model: String?
    public let inputTokens: Int?
    public let requestTime: Duration
    public let rawJSON: String

    public init(
        answers: [Answer],
        model: String?,
        inputTokens: Int?,
        requestTime: Duration,
        rawJSON: String
    ) {
        self.answers = answers
        self.model = model
        self.inputTokens = inputTokens
        self.requestTime = requestTime
        self.rawJSON = rawJSON
    }

    public func answer(_ key: String) -> Answer? {
        answers.first { $0.question.key == key }
    }

    public static let sumTolerance = 0.01

    public static func validated(_ data: Data, for questions: [DecisionQuestion], requestTime: Duration) throws -> DecisionResponse {
        let raw: Wire
        do {
            raw = try JSONDecoder().decode(Wire.self, from: data)
        } catch {
            throw DecisionsError.invalidResponse("The reply is not a Decisions API response.")
        }
        let answers = try questions.map { question in
            guard let answer = raw.answers[question.key] else {
                throw DecisionsError.invalidResponse("The reply has no answer for \(question.title.lowercased()).")
            }
            return try answer.validated(for: question)
        }
        return DecisionResponse(
            answers: answers,
            model: raw.model,
            inputTokens: raw.usage?.inputTokens,
            requestTime: requestTime,
            rawJSON: prettyPrinted(data)
        )
    }

    public static func prettyPrinted(_ data: Data) -> String {
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let pretty = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        else {
            return String(decoding: data, as: UTF8.self)
        }
        return String(decoding: pretty, as: UTF8.self)
    }

    private struct Wire: Decodable {
        let model: String?
        let answers: [String: WireAnswer]
        let usage: Usage?
    }

    private struct Usage: Decodable {
        let inputTokens: Int?

        private enum CodingKeys: String, CodingKey {
            case inputTokens = "input_tokens"
        }
    }

    private struct WireAnswer: Decodable {
        let type: String
        let choice: String?
        let probabilities: [String: Double]?
        let noul: Double?
        let score: Double?

        func validated(for question: DecisionQuestion) throws -> Answer {
            let name = question.title.lowercased()
            guard type == question.kind.rawValue else {
                throw DecisionsError.invalidResponse("The \(name) answer has type \(type), expected \(question.kind.rawValue).")
            }
            switch question.kind {
            case .noul:
                guard let noul, Self.isProbability(noul) else {
                    throw DecisionsError.invalidResponse("The \(name) probability is missing or outside 0 to 1.")
                }
                return Answer(question: question, outcome: .noul(probability: noul, tone: question.tone))
            case .choice, .score:
                let keys = Set(question.options.map(\.key))
                guard let probabilities, Set(probabilities.keys) == keys,
                      probabilities.values.allSatisfy(Self.isProbability),
                      abs(probabilities.values.reduce(0, +) - 1) <= DecisionResponse.sumTolerance
                else {
                    throw DecisionsError.invalidResponse("The \(name) probabilities are missing, out of range or do not sum to 1.")
                }
                let rows = question.options.map {
                    Row(key: $0.key, title: $0.title, probability: probabilities[$0.key] ?? 0, tone: $0.tone)
                }
                if question.kind == .score {
                    guard let score, score.isFinite, score >= 0, score <= Double(rows.count - 1) else {
                        throw DecisionsError.invalidResponse("The \(name) score is missing or outside its scale.")
                    }
                    return Answer(question: question, outcome: .score(value: score, distribution: rows))
                }
                guard let choice,
                      let option = question.options.first(where: { $0.key == choice }),
                      let selectedProbability = probabilities[option.key]
                else {
                    throw DecisionsError.invalidResponse("The \(name) choice is not one of the options asked.")
                }
                return Answer(
                    question: question,
                    outcome: .choice(selected: option, probability: selectedProbability, distribution: rows)
                )
            }
        }

        static func isProbability(_ value: Double) -> Bool {
            value.isFinite && (0...1).contains(value)
        }
    }
}
