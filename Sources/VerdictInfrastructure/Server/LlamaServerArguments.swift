import Foundation
import VerdictDomain

enum LlamaServerArguments {
    public static func build(for config: ServerConfig, secretFile: URL?) throws -> [String] {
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
        if config.kvCacheType != .f16 {
            arguments += [
                "--flash-attn", "on",
                "--cache-type-k", config.kvCacheType.rawValue,
                "--cache-type-v", config.kvCacheType.rawValue,
            ]
        }
        if let seconds = config.idleSleepSeconds {
            arguments += ["--sleep-idle-seconds", String(seconds)]
        }
        if let mmprojPath = config.mmprojPath {
            arguments += ["--mmproj", mmprojPath]
        }
        if config.networkBinding.secretKind != nil {
            guard let secretFile else { throw InferenceLaunchError.missingNetworkSecret }
            arguments += ["--api-key-file", secretFile.path(percentEncoded: false)]
        }
        return arguments
    }
}
