import Foundation

public struct GGUFFileName: Equatable, Hashable, Sendable {
    public let fileName: String
    public let quantization: String?
    public let modelName: String
    public let isProjector: Bool
    public let firstShardFileName: String?

    public init?(path: String) {
        guard let fileName = path.split(separator: "/").last.map(String.init),
              fileName.lowercased().hasSuffix(".gguf"),
              fileName.count > ".gguf".count
        else { return nil }
        var stem = String(fileName.dropLast(".gguf".count))
        var firstShardFileName: String?
        if let shard = stem.firstMatch(of: /-(\d{5})-of-(\d{5})$/) {
            stem = String(stem[..<shard.range.lowerBound])
            if shard.1 != "00001" {
                firstShardFileName = "\(stem)-00001-of-\(shard.2)\(fileName.suffix(".gguf".count))"
            }
        }
        let projectorPrefix = "mmproj"
        let isProjector = stem.lowercased().hasPrefix(projectorPrefix)

        var name = isProjector ? String(stem.dropFirst(projectorPrefix.count)) : stem
        name = String(name.drop { $0 == "-" || $0 == "." || $0 == "_" })
        var quantization: String?
        if let separator = name.lastIndex(where: { $0 == "-" || $0 == "." }) {
            let suffix = String(name[name.index(after: separator)...])
            if Self.isQuantization(suffix) {
                quantization = suffix
                name = String(name[..<separator])
            }
        } else if Self.isQuantization(name) {
            quantization = name
            name = ""
        }

        self.fileName = fileName
        self.quantization = quantization
        self.modelName = name
        self.isProjector = isProjector
        self.firstShardFileName = firstShardFileName
    }

    var isGeneric: Bool {
        modelName.isEmpty || modelName.caseInsensitiveCompare("model") == .orderedSame
    }

    public var alias: String {
        modelName.isEmpty ? String(fileName.dropLast(".gguf".count)) : modelName
    }

    public static func isQuantization(_ text: String) -> Bool {
        let upper = text.uppercased()
        if ["BF16", "F16", "F32", "FP16", "FP32", "MXFP4"].contains(upper) { return true }
        let body = upper.hasPrefix("IQ") || upper.hasPrefix("TQ") ? upper.dropFirst(2) : upper.hasPrefix("Q") ? upper.dropFirst() : ""
        guard let first = body.first, first.isASCII, first.isNumber else { return false }
        return body.allSatisfy { ($0.isASCII && ($0.isNumber || $0.isUppercase)) || $0 == "_" }
    }

    public func projector(among candidates: [GGUFFileName]) -> GGUFFileName? {
        let projectors = candidates.filter(\.isProjector)
        let named = projectors.filter { !$0.isGeneric && $0.modelName.caseInsensitiveCompare(modelName) == .orderedSame }
        let pool = named.isEmpty && projectors.count == 1 && projectors[0].isGeneric ? projectors : named
        return pool.sorted { Self.projectorRank($0) < Self.projectorRank($1) }.first
    }

    private static func projectorRank(_ projector: GGUFFileName) -> (Int, String) {
        let rank = switch projector.quantization?.uppercased() {
        case "BF16": 0
        case "F16", "FP16": 1
        case "F32", "FP32": 2
        default: 3
        }
        return (rank, projector.fileName)
    }
}

public enum LocalModelError: Error, LocalizedError, Equatable, Sendable {
    case notGGUF(String)
    case isProjector(String)
    case notFirstShard(String)

    public var errorDescription: String? {
        switch self {
        case .notFirstShard(let first): "This file is one part of a split model. Choose its first part, \(first)."
        case .notGGUF(let name): "\(name) is not a GGUF model file."
        case .isProjector(let name): "\(name) is a vision projector. Choose the model file next to it."
        }
    }
}
