import Darwin
import Testing
@testable import VerdictCore

struct PortProbeTests {
    @Test func seesAListenerAndNotAClosedPort() throws {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        try #require(fd >= 0)

        let anyFreePort: in_port_t = 0
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = anyFreePort
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)

        let bound = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { pointer in
                bind(fd, pointer, length) == 0 && listen(fd, 1) == 0 && getsockname(fd, pointer, &length) == 0
            }
        }
        try #require(bound)
        let port = Int(UInt16(bigEndian: address.sin_port))

        #expect(PortProbe.hasListener(onLoopbackPort: port))
        close(fd)
        #expect(!PortProbe.hasListener(onLoopbackPort: port))
    }
}
