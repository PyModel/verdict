import Foundation
import VerdictDomain

public enum LlamaServerArguments {
    public static func build(for config: ServerConfig, secretFile: URL?) -> [String] {
        var arguments = [
            "--model", config.modelPath,
            "--host", config.shareOnNetwork ? ServerConfig.allInterfacesHost : ServerConfig.loopbackHost,
            "--port", String(config.port),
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
        if config.requiresNetworkSecret, let secretFile {
            arguments += ["--api-key-file", secretFile.path(percentEncoded: false)]
        }
        return arguments
    }
}
