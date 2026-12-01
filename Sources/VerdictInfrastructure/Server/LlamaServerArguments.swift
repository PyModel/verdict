import Foundation
import VerdictDomain

public enum LlamaServerArguments {
    public static func build(for config: ServerConfig, secretFile: URL?) -> [String] {
        var arguments = [
            "--model", config.modelPath,
            "--host", config.networkBinding.host,
            "--port", String(config.port.rawValue),
            "--alias", config.modelAlias,
            "--n-gpu-layers", "99",
            "--parallel", String(config.parallelSlots),
            "--ctx-size", String(config.contextSize),
            "--batch-size", String(config.batchSize),
            "--ubatch-size", String(config.batchSize),
        ]
        if let kvCacheType = config.kvCacheType, kvCacheType != .f16 {
            arguments += [
                "--flash-attn", "on",
                "--cache-type-k", kvCacheType.rawValue,
                "--cache-type-v", kvCacheType.rawValue,
            ]
        }
        if let mmprojPath = config.mmprojPath {
            arguments += ["--mmproj", mmprojPath]
        }
        switch config.networkBinding {
        case .loopbackOnly, .shared(.none):
            break
        case .shared(.apiKey), .shared(.password):
            if let secretFile {
                arguments += ["--api-key-file", secretFile.path(percentEncoded: false)]
            }
        }
        return arguments
    }
}
