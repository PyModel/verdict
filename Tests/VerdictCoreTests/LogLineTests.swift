import Foundation
import Testing
@testable import VerdictCore

@Suite struct LogLineTests {
    @Test func serverLinesSplitIntoTimeLevelSourceAndMessage() {
        let lines = LogLine.parse(Data("""
        0.02.971.731 I srv  server_on_li: listening on http://127.0.0.1:8080
        0.02.622.979 W load_hparams: if you encounter problems with accuracy

        0.01.192.867 I cmn          init: llama threadpool init, n_threads = 6
        3.36.923.478 E srv    operator(): got exception
        """.utf8))
        #expect(lines.count == 4)
        #expect(lines[0] == LogLine(id: 0, time: "0.02.971.731", level: .info, source: "srv", message: "server_on_li: listening on http://127.0.0.1:8080"))
        #expect(lines[1].level == .warning)
        #expect(lines[1].source == nil)
        #expect(lines[1].message == "load_hparams: if you encounter problems with accuracy")
        #expect(lines[2].source == "cmn")
        #expect(lines[3].level == .error)
        #expect(lines[1].id == "0.02.971.731 I srv  server_on_li: listening on http://127.0.0.1:8080\n".utf8.count)
    }

    @Test func otherLinesKeepTheirTextWithoutALevel() {
        let lines = LogLine.parse(Data("ggml_metal_init: found device\n".utf8))
        #expect(lines == [LogLine(id: 0, time: nil, level: nil, source: nil, message: "ggml_metal_init: found device")])
    }
}
