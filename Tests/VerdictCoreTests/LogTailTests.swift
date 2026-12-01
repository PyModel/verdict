import Foundation
import Testing
@testable import VerdictCore

struct LogTailTests {
    @Test func aLongLogKeepsOnlyWholeLinesFromItsEnd() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).log")
        defer { try? FileManager.default.removeItem(at: file) }
        let lines = (1...100).map { "line \($0)" }
        try Data(lines.joined(separator: "\n").utf8).write(to: file)

        let tail = try await LogTail.read(file, limit: 40)

        #expect(tail.hasSuffix("line 100"))
        #expect(tail.split(separator: "\n").allSatisfy { $0.hasPrefix("line ") })
        #expect(tail.utf8.count <= 40)
    }

    @Test func aShortLogIsReadWhole() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).log")
        defer { try? FileManager.default.removeItem(at: file) }
        try Data("first\nsecond".utf8).write(to: file)

        #expect(try await LogTail.read(file) == "first\nsecond")
    }
}
