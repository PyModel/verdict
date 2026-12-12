import Foundation

public struct BatchPrediction: Equatable, Sendable {
    public let label: String
    public let confidence: Double

    public init(_ answer: DecisionResponse.Answer) throws {
        switch answer.outcome {
        case .noul(let probability, _):
            label = probability >= 0.5 ? "true" : "false"
            confidence = max(probability, 1 - probability)
        case .choice(let selected, let probability, _):
            label = selected.key
            confidence = probability
        case .score(_, let distribution):
            guard let top = distribution.max(by: { $0.probability < $1.probability }) else {
                throw BatchError("The server returned an empty distribution.")
            }
            label = top.key
            confidence = top.probability
        }
        guard (0...1).contains(confidence) else { throw BatchError("Invalid answer confidence.") }
    }
}

public struct BatchEvaluation: Sendable {
    private struct Bin: Sendable {
        var correct = 0
        var confidence = 0.0
    }

    private var bins = Array(repeating: Bin(), count: 10)
    public private(set) var labeled = 0
    public private(set) var correct = 0

    public var accuracy: Double? {
        labeled == 0 ? nil : Double(correct) / Double(labeled)
    }

    public var calibrationError: Double? {
        guard labeled > 0 else { return nil }
        return bins.reduce(0.0) { $0 + abs(Double($1.correct) - $1.confidence) } / Double(labeled)
    }

    public mutating func record(_ prediction: BatchPrediction, expected: String) {
        let index = min(9, Int(prediction.confidence * 10))
        labeled += 1
        bins[index].confidence += prediction.confidence
        if prediction.label == expected {
            correct += 1
            bins[index].correct += 1
        }
    }
}

public struct BatchSummary: Sendable {
    public private(set) var completed = 0
    public private(set) var failed = 0
    public private(set) var unknownLabels = 0
    public private(set) var evaluation = BatchEvaluation()
    public private(set) var paired = BatchEvaluation()
    public private(set) var baseline = BatchEvaluation()
    public private(set) var compared = 0
    public private(set) var changed = 0
    public private(set) var regressionRows: [Int] = []
    public private(set) var improvements = 0

    public init() {}

    public mutating func record(prediction: BatchPrediction?, reference: BatchPrediction?,
                                label: String?, question: DecisionQuestion) {
        completed += 1
        guard let prediction else {
            failed += 1
            return
        }
        if let reference {
            compared += 1
            if prediction.label != reference.label { changed += 1 }
        }
        guard let label = label?.trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty else { return }
        let expected: String?
        if question.kind == .noul {
            let normalized = label.lowercased()
            expected = ["true", "false"].contains(normalized) ? normalized : nil
        } else {
            expected = question.options.first { $0.key == label }?.key ?? question.options.first { $0.title == label }?.key
        }
        guard let expected else {
            unknownLabels += 1
            return
        }
        evaluation.record(prediction, expected: expected)
        guard let reference else { return }
        baseline.record(reference, expected: expected)
        paired.record(prediction, expected: expected)
        if prediction.label == expected, reference.label != expected { improvements += 1 }
        if prediction.label != expected, reference.label == expected { regressionRows.append(completed) }
    }
}
