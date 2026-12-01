import Foundation
import Testing
import VerdictDomain
@testable import VerdictApplication

@MainActor
struct ServerLogModelTests {
    @Test func filtersByLevelAndSearchAndSkipsUnchangedReads() async {
        let reader = FakeLogReader()
        reader.set(lines: [
            LogLine(id: 0, time: "0.01", level: .info, source: "srv", message: "listening on 8012"),
            LogLine(id: 1, time: "0.02", level: .warning, source: nil, message: "low memory warning"),
            LogLine(id: 2, time: "0.03", level: .error, source: "srv", message: "failed to open model"),
        ], size: 100)

        let model = ServerLogModel(reader: reader, pollInterval: .milliseconds(5))
        await model.reload(repeating: false)

        #expect(model.lines.count == 3)
        #expect(model.warningCount == 1)
        #expect(model.errorCount == 1)

        model.level = .warnings
        #expect(model.shownLines.count == 2)
        model.search = "memory"
        #expect(model.shownLines.map(\.id) == [1])
        #expect(model.visibleLogText() == "low memory warning")

        reader.setLinesKeepingStamp([])
        await model.reload(repeating: false)
        #expect(reader.readCount == 2)
        #expect(model.lines.count == 3)
    }

    @Test func reportsMissingLogWithReaderDisplayPath() async {
        let reader = FakeLogReader()
        reader.setError(LogReadError.notWrittenYet)
        let model = ServerLogModel(reader: reader)

        await model.reload(repeating: false)

        #expect(model.error == "Verdict has not written /fake/server.log yet.")
    }

    @Test func anUnreadableLogSaysWhyAndRecovers() async {
        let reader = FakeLogReader()
        reader.setError(CocoaError(.fileReadNoPermission))
        let model = ServerLogModel(reader: reader)

        await model.reload(repeating: false)
        #expect(model.error?.hasPrefix("Could not read /fake/server.log") == true)

        reader.set(lines: [LogLine(id: 0, time: "0.01", level: .info, source: nil, message: "back")], size: 5)
        await model.reload(repeating: false)
        #expect(model.error == nil)
        #expect(model.lines.map(\.message) == ["back"])
    }
}
