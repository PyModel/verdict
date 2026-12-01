import Foundation
import VerdictDomain

public struct MacSystemInfo: SystemEnvironment {
    public init() {}

    public var physicalMemoryBytes: UInt64 {
        ProcessInfo.processInfo.physicalMemory
    }

    public var hostName: String {
        ProcessInfo.processInfo.hostName
    }

    public var operatingSystemVersionString: String {
        ProcessInfo.processInfo.operatingSystemVersionString
    }
}
