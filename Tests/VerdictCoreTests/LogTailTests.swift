import Foundation
import Testing
@testable import VerdictCore

struct LogTailTests {
    static func temporaryLog(_ text: String) throws -> URL {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).log")
        try Data(text.utf8).write(to: file)
        return file
    }

    @Test func aLongLogKeepsOnlyWholeLinesFromItsEnd() throws {
        let file = try Self.temporaryLog((1...100).map { "line \($0)" }.joined(separator: "\n"))
        defer { try? FileManager.default.removeItem(at: file) }

        let lines = try LogTail.lines(of: file, limit: 40)

        #expect(lines.last?.message == "line 100")
        #expect(lines.allSatisfy { $0.message.hasPrefix("line ") })
        #expect(lines.map(\.message.utf8.count).reduce(0, +) + lines.count - 1 <= 40)
    }

    @Test func aShortLogIsReadWhole() throws {
        let file = try Self.temporaryLog("first\nsecond")
        defer { try? FileManager.default.removeItem(at: file) }

        #expect(try LogTail.lines(of: file).map(\.message) == ["first", "second"])
    }

    @Test func aLineKeepsItsIdWhenTheWindowSlides() throws {
        let file = try Self.temporaryLog((1...20).map { "line \($0)" }.joined(separator: "\n") + "\n")
        defer { try? FileManager.default.removeItem(at: file) }
        let before = try LogTail.lines(of: file, limit: 60)

        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("line 21\nline 22\n".utf8))
        try handle.close()
        let after = try LogTail.lines(of: file, limit: 60)

        let shared = Set(before.map(\.message)).intersection(after.map(\.message))
        #expect(!shared.isEmpty)
        for message in shared {
            #expect(before.first { $0.message == message }?.id == after.first { $0.message == message }?.id)
        }
        #expect(Set(after.map(\.id)).count == after.count)
    }

    @Test func anUnchangedLogIsNotReadAgain() throws {
        let file = try Self.temporaryLog("first\n")
        defer { try? FileManager.default.removeItem(at: file) }

        let first = try #require(try LogTail.linesIfChanged(file, since: nil))
        #expect(first.lines.map(\.message) == ["first"])
        #expect(try LogTail.linesIfChanged(file, since: first.stamp) == nil)

        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("second\n".utf8))
        try handle.close()
        #expect(try LogTail.linesIfChanged(file, since: first.stamp)?.lines.map(\.message) == ["first", "second"])
    }
}
