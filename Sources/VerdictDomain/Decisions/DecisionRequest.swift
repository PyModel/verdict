public struct DecisionRequest: Equatable, Sendable {
    public enum StateValue: Equatable, Sendable {
        case text(String)
        case items([[String: String]])
        case null
    }

    public let state: [String: StateValue]
    public let questions: [DecisionQuestion]

    public init(state: [String: StateValue], questions: [DecisionQuestion]) {
        self.state = state
        self.questions = questions
    }
}

extension DecisionRequest: Encodable {
    private enum CodingKeys: String, CodingKey {
        case state, questions
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        var stateContainer = container.nestedContainer(keyedBy: DynamicKey.self, forKey: .state)
        for (key, value) in state.sorted(by: { $0.key < $1.key }) {
            switch value {
            case .text(let text): try stateContainer.encode(text, forKey: DynamicKey(key))
            case .items(let items): try stateContainer.encode(items, forKey: DynamicKey(key))
            case .null: try stateContainer.encodeNil(forKey: DynamicKey(key))
            }
        }
        var questionContainer = container.nestedContainer(keyedBy: DynamicKey.self, forKey: .questions)
        for question in questions {
            try questionContainer.encode(question, forKey: DynamicKey(question.key))
        }
    }
}
