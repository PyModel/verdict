import Foundation

public protocol ModelCatalog: Sendable {
    var releases: [ModelRelease] { get }
}

public struct StaticModelCatalog: ModelCatalog {
    public let releases: [ModelRelease]

    public init(releases: [ModelRelease] = ModelRelease.catalog) {
        self.releases = releases
    }
}

public protocol ModelStorage: Sendable {
    var root: URL { get }
    func fileExists(atPath path: String) -> Bool
    func fileSize(atPath path: String) -> Int64?
    func hasExpectedSize(for file: ModelFile, of release: ModelRelease) -> Bool
    func hasExpectedSizes(for release: ModelRelease) -> Bool
    func matches(_ release: ModelRelease, config: ServerConfig) -> Bool
    func siblingProjector(nextTo modelURL: URL) throws -> URL?
    func prepareFolder(for release: ModelRelease) throws -> URL
    func requireFreeSpace(_ bytes: Int64, for release: ModelRelease) throws
    func installVerifiedFile(from temporaryURL: URL, file: ModelFile, of release: ModelRelease) async throws
}

public protocol ArtifactTransfer: Sendable {
    func download(
        from url: URL,
        token: HuggingFaceToken?,
        onProgress: @escaping @Sendable (Int64) -> Void
    ) async throws -> URL
}

public protocol TokenStore: Sendable {
    func exists() throws -> Bool
    func load() throws -> HuggingFaceToken?
    func save(_ token: HuggingFaceToken) throws
    func delete() throws
}
