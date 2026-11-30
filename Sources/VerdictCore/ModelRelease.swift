import Foundation

/// A model file pinned by size and SHA-256, so a download can be checked before it is used.
public struct ModelFile: Hashable, Sendable {
    public let name: String
    public let size: Int64
    public let sha256: String
}

/// The model Verdict downloads and serves: a set of GGUF files at one pinned Hugging Face commit.
public struct ModelRelease: Hashable, Sendable {
    public let name: String
    public let repo: String
    public let revision: String
    public let model: ModelFile
    public let projector: ModelFile
    /// The name the server reports in the `model` field of each response.
    public let alias: String

    /// Decider Flash v1.3, Q8_0, with its vision projector. The GGUF conversion is the community one that carries
    /// the protocol v4 metadata the bundled server needs.
    public static let deciderFlash = ModelRelease(
        name: "Decider Flash v1.3",
        repo: "vblanco/pplx-decider-flash-v1.3-GGUF",
        revision: "27e8d8ea49ae1fe8400b379ee3c5e6552a53e954",
        model: ModelFile(
            name: "pplx-decider-flash-v1.3-Q8_0.gguf",
            size: 5_157_833_856,
            sha256: "a0c9fcc1b65fdc0fb3c8c24a674b4d53f817554862673c640c7c56e2369d3293"
        ),
        projector: ModelFile(
            name: "mmproj-pplx-decider-flash-v1.3-BF16.gguf",
            size: 675_569_280,
            sha256: "7d08d2bf2d4f177e13c642db060af0aede90d0d94939aab150b6b617d41c54f6"
        ),
        alias: "pplx-decider-flash-v1.3"
    )

    /// Where downloaded models are kept, one folder per repository.
    public static let modelsRoot = URL.homeDirectory.appending(path: "models/gguf")

    public var files: [ModelFile] { [model, projector] }

    public var downloadSize: Int64 { model.size + projector.size }

    public func folder(in root: URL) -> URL {
        root.appending(path: repo.split(separator: "/").last.map(String.init) ?? repo)
    }

    public func location(of file: ModelFile, in root: URL) -> URL {
        folder(in: root).appending(path: file.name)
    }

    public func downloadURL(for file: ModelFile) -> URL {
        guard let url = URL(string: "https://huggingface.co/\(repo)/resolve/\(revision)/\(file.name)") else {
            preconditionFailure("Invalid model file name \(file.name)")
        }
        return url
    }

    /// True when every file is present at its expected size. The SHA-256 is checked once, when a file is downloaded.
    public func isDownloaded(in root: URL) -> Bool {
        files.allSatisfy { Self.hasExpectedSize(location(of: $0, in: root), $0) }
    }

    /// Points the config at this release's files; every other setting is kept.
    public func apply(to config: inout ServerConfig, root: URL) {
        config.modelPath = location(of: model, in: root).path(percentEncoded: false)
        config.mmprojPath = location(of: projector, in: root).path(percentEncoded: false)
        config.modelAlias = alias
    }

    static func hasExpectedSize(_ url: URL, _ file: ModelFile) -> Bool {
        // A symlinked model counts by the size of the file it points to.
        let path = url.resolvingSymlinksInPath().path(percentEncoded: false)
        let attributes = try? FileManager.default.attributesOfItem(atPath: path)
        return (attributes?[.size] as? NSNumber)?.int64Value == file.size
    }
}
