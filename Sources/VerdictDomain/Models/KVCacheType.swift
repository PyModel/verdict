import Foundation

public enum KVCacheType: String, CaseIterable, Codable, Equatable, Hashable, Sendable {
    case f16
    case q8_0
    case q4_0

    public var title: String {
        switch self {
        case .f16: "FP16"
        case .q8_0: "Q8_0"
        case .q4_0: "Q4_0"
        }
    }
}
