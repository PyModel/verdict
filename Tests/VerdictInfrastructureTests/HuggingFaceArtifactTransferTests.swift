import Foundation
import Testing
import VerdictDomain
@testable import VerdictInfrastructure

struct HuggingFaceArtifactTransferTests {
    @Test func theTokenIsSentOnlyWhenPresent() throws {
        let url = URL(string: "https://huggingface.co/a/b")!
        let token = try #require(HuggingFaceToken("hf_abcdefgh"))
        #expect(HuggingFaceArtifactTransfer.request(for: url, token: token).value(forHTTPHeaderField: "Authorization") == "Bearer hf_abcdefgh")
        #expect(HuggingFaceArtifactTransfer.request(for: url, token: nil).value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test func redirectsToOtherHostsDropTheToken() {
        var toCDN = URLRequest(url: URL(string: "https://cas-bridge.xethub.hf.co/file?sig=1")!)
        toCDN.setValue("Bearer hf_abcdefgh", forHTTPHeaderField: "Authorization")
        #expect(HuggingFaceDownloadDelegate.keepingTokenOnlyOnHuggingFace(toCDN).value(forHTTPHeaderField: "Authorization") == nil)

        var sameHost = URLRequest(url: URL(string: "https://huggingface.co/other")!)
        sameHost.setValue("Bearer hf_abcdefgh", forHTTPHeaderField: "Authorization")
        #expect(HuggingFaceDownloadDelegate.keepingTokenOnlyOnHuggingFace(sameHost).value(forHTTPHeaderField: "Authorization") == "Bearer hf_abcdefgh")

        var plainText = URLRequest(url: URL(string: "http://huggingface.co/other")!)
        plainText.setValue("Bearer hf_abcdefgh", forHTTPHeaderField: "Authorization")
        #expect(HuggingFaceDownloadDelegate.keepingTokenOnlyOnHuggingFace(plainText).value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test(arguments: [(401, "token"), (403, "token"), (404, "not found"), (429, "rate limit"), (500, "HTTP 500")])
    func failuresNameTheCause(status: Int, phrase: String) {
        #expect(HuggingFaceArtifactTransfer.failureMessage(status: status).contains(phrase))
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["VERDICT_NETWORK_TESTS"] != nil), .timeLimit(.minutes(1)))
    func aRealDownloadIsVerifiedAndPutInPlace() async throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let flash = ModelRelease.deciderFlash
        let source = try #require(flash.distribution.hostedSource)
        let release = ModelRelease(
            name: "small files",
            distribution: .huggingFace(source),
            model: ModelFile(name: "NOTICE", size: 132, sha256: "7cb7e9b7b26e8dc334c64c5926de55e16c28ea181d4d10f02d58e9a6632bd3ed"),
            projector: ModelFile(name: "LICENSE", size: 11_544, sha256: "bbedc3fda3305820b977265f01b8619d87570a6739de3a5582c3464840f1e57a"),
            alias: "test"
        )
        let storage = FileModelStorage(root: root, verificationDirectory: root.appending(path: ".verified"))
        let transfer = HuggingFaceArtifactTransfer()
        _ = try storage.prepareFolder(for: release)
        for file in release.files {
            let temp = try await transfer.download(from: try source.downloadURL(for: file), token: nil) { _ in }
            try await storage.installVerifiedFile(from: temp, file: file, of: release)
        }
        #expect(storage.hasExpectedSizes(for: release))
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: release.folder(in: root).path(percentEncoded: false))
        #expect(leftovers.sorted() == ["LICENSE", "NOTICE"])
    }
}
