import Foundation
import VerdictDomain
import VerdictInfrastructure

struct DecisionBatchRun: Sendable {
    struct Progress: Sendable {
        let summary: BatchSummary
        let total: Int
        let baselineModel: String?
    }

    let input: URL
    let output: URL
    let resume: URL?
    let baseline: URL?
    let config: ServerConfig
    let gateway: any DecisionsGateway
    let questions: [DecisionQuestion]

    @concurrent
    func run(
        isCurrent: @MainActor @Sendable () -> Bool,
        progress: @MainActor @Sendable (Progress) -> Void
    ) async throws {
        guard let question = questions.first else { throw BatchError("Complete at least one question.") }
        let files = try BatchFiles(input: input, questions: questions, config: config)
        let prior = try resume.map { try files.previous($0, resuming: true) }
        let reference = try baseline.map { try files.previous($0, resuming: false) }
        let rows = files.dataset.rows
        var summary = BatchSummary()
        for (index, prediction) in (prior?.predictions ?? []).enumerated() {
            summary.record(prediction: prediction, reference: reference?.predictions[index],
                           label: rows[index]?.label, question: question)
        }
        try Task.checkCancellation()
        guard await isCurrent() else { throw Self.modelChanged }
        let file = try files.createOutput(at: output, resuming: prior)
        do {
            await progress(Progress(summary: summary, total: rows.count, baselineModel: reference?.model))
            for index in summary.completed..<rows.count {
                try Task.checkCancellation()
                guard await isCurrent() else { throw Self.modelChanged }
                let result = try await decide(rows[index])
                try Task.checkCancellation()
                guard await isCurrent() else { throw Self.modelChanged }
                var prediction: BatchPrediction?
                if case .success(let response) = result {
                    guard response.model == config.modelAlias else { throw Self.modelChanged }
                    guard let first = response.answer(question.key) else { throw BatchError("Missing first answer.") }
                    prediction = try BatchPrediction(first)
                }
                try BatchFiles.append(row: index + 1, result: result, to: file)
                summary.record(prediction: prediction, reference: reference?.predictions[index],
                               label: rows[index]?.label, question: question)
                await progress(Progress(summary: summary, total: rows.count, baselineModel: reference?.model))
            }
        } catch {
            try? file.close()
            throw error
        }
        try file.close()
    }

    private static let modelChanged = BatchError("The server stopped or changed. Restore the original model to resume.")

    private func decide(_ row: BatchDataset.Row?) async throws -> Result<DecisionResponse, BatchError> {
        guard let row, !row.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .failure(BatchError("Invalid record or missing text."))
        }
        do {
            let request = DecisionRequest(state: ["content": .text(row.text)], questions: questions)
            return .success(try await gateway.send(request))
        } catch DecisionsError.inputTooLong(let count, let limit) {
            return .failure(BatchError("Input has \(count) tokens. Maximum is \(limit)."))
        } catch DecisionsError.server(let status, _) where [400, 413, 422].contains(status) {
            return .failure(BatchError("Server rejected this record (HTTP \(status))."))
        } catch DecisionsError.invalidResponse {
            return .failure(BatchError("Invalid answer."))
        } catch DecisionsError.tooLarge {
            return .failure(BatchError("Answer too large."))
        }
    }
}
