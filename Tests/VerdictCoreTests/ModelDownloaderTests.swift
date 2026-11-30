import Foundation
import Testing
@testable import VerdictCore

@MainActor
struct ModelDownloaderTests {
    @Test func checksumIsTheSHA256OfTheWholeFile() async throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appending(path: "abc.txt")
        try Data("abc".utf8).write(to: file)

        #expect(try await ModelDownloader.sha256(of: file) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    @Test func theTokenIsSentOnlyWhenPresent() {
        let url = URL(string: "https://huggingface.co/a/b")!
        #expect(ModelDownloader.request(for: url, token: "hf_abcdefgh").value(forHTTPHeaderField: "Authorization") == "Bearer hf_abcdefgh")
        #expect(ModelDownloader.request(for: url, token: nil).value(forHTTPHeaderField: "Authorization") == nil)
        #expect(ModelDownloader.request(for: url, token: "").value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test func redirectsToOtherHostsDropTheToken() {
        var toCDN = URLRequest(url: URL(string: "https://cas-bridge.xethub.hf.co/file?sig=1")!)
        toCDN.setValue("Bearer hf_abcdefgh", forHTTPHeaderField: "Authorization")
        #expect(DownloadDelegate.redirect(toCDN).value(forHTTPHeaderField: "Authorization") == nil)

        var sameHost = URLRequest(url: URL(string: "https://huggingface.co/other")!)
        sameHost.setValue("Bearer hf_abcdefgh", forHTTPHeaderField: "Authorization")
        #expect(DownloadDelegate.redirect(sameHost).value(forHTTPHeaderField: "Authorization") == "Bearer hf_abcdefgh")

        var plainText = URLRequest(url: URL(string: "http://huggingface.co/other")!)
        plainText.setValue("Bearer hf_abcdefgh", forHTTPHeaderField: "Authorization")
        #expect(DownloadDelegate.redirect(plainText).value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test(arguments: [(401, "token"), (403, "token"), (404, "not found"), (429, "rate limit"), (500, "HTTP 500")])
    func failuresNameTheCause(status: Int, phrase: String) {
        #expect(ModelDownloader.failureMessage(status: status).contains(phrase))
    }

    @Test func aDownloadLargerThanTheFreeSpaceIsRefused() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(throws: DownloadError.self) { try ModelDownloader.requireFreeSpace(Int64.max / 2, at: root) }
        try ModelDownloader.requireFreeSpace(0, at: root)
        try ModelDownloader.requireFreeSpace(1_000, at: root)
    }

    /// Downloads two small files of the pinned repository through the real Hugging Face endpoint.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["VERDICT_NETWORK_TESTS"] != nil), .timeLimit(.minutes(1)))
    func aRealDownloadIsVerifiedAndPutInPlace() async throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let flash = ModelRelease.deciderFlash
        let release = ModelRelease(
            name: "small files",
            repo: flash.repo,
            revision: flash.revision,
            model: ModelFile(name: "NOTICE", size: 132, sha256: "7cb7e9b7b26e8dc334c64c5926de55e16c28ea181d4d10f02d58e9a6632bd3ed"),
            projector: ModelFile(name: "LICENSE", size: 11_544, sha256: "bbedc3fda3305820b977265f01b8619d87570a6739de3a5582c3464840f1e57a"),
            alias: "test"
        )
        let downloader = ModelDownloader(root: root)

        await withCheckedContinuation { finished in
            downloader.download(release, token: nil) { finished.resume() }
            Task {
                while downloader.isBusy { try? await Task.sleep(for: .milliseconds(50)) }
                if case .failed(let message) = downloader.phase {
                    Issue.record("download failed: \(message)")
                    finished.resume()
                }
            }
        }

        #expect(downloader.phase == .finished)
        #expect(release.isDownloaded(in: root))
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: release.folder(in: root).path(percentEncoded: false))
        #expect(leftovers.sorted() == ["LICENSE", "NOTICE"])
    }

    /// Downloads the 675 MB vision projector, which Hugging Face serves through a redirect to its CDN.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["VERDICT_NETWORK_TESTS"] == "large"), .timeLimit(.minutes(20)))
    func aLargeRedirectedDownloadReportsProgress() async throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let flash = ModelRelease.deciderFlash
        let release = ModelRelease(
            name: "projector only",
            repo: flash.repo,
            revision: flash.revision,
            model: ModelFile(name: "NOTICE", size: 132, sha256: "7cb7e9b7b26e8dc334c64c5926de55e16c28ea181d4d10f02d58e9a6632bd3ed"),
            projector: flash.projector,
            alias: "test"
        )
        let downloader = ModelDownloader(root: root)
        var progressSeen: Int64 = 0
        var verifyingSeen = false

        await withCheckedContinuation { finished in
            downloader.download(release, token: nil) { finished.resume() }
            Task {
                while downloader.isBusy {
                    switch downloader.phase {
                    case .downloading(let received, _): progressSeen = max(progressSeen, received)
                    case .verifying: verifyingSeen = true
                    default: break
                    }
                    try? await Task.sleep(for: .milliseconds(100))
                }
                if case .failed(let message) = downloader.phase {
                    Issue.record("download failed: \(message)")
                    finished.resume()
                }
            }
        }

        #expect(downloader.phase == .finished)
        // Progress beyond the small file proves the task delegate saw the projector's transfer.
        #expect(progressSeen > 1_000_000)
        #expect(verifyingSeen)
        #expect(release.isDownloaded(in: root))
    }

    @Test func refreshReportsWhatIsOnDisk() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let release = ModelRelease.deciderFlash
        let downloader = ModelDownloader(root: root)

        downloader.refresh(release)
        #expect(!downloader.isDownloaded)

        for file in release.files {
            try makeFile(release.location(of: file, in: root), size: file.size)
        }
        downloader.refresh(release)
        #expect(downloader.isDownloaded)
    }

    @Test(.timeLimit(.minutes(1)))
    func filesAlreadyInPlaceFinishWithoutDownloading() async throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let release = ModelRelease.deciderFlash
        for file in release.files {
            try makeFile(release.location(of: file, in: root), size: file.size)
        }
        let downloader = ModelDownloader(root: root)

        await withCheckedContinuation { finished in
            downloader.download(release, token: nil) { finished.resume() }
        }

        #expect(downloader.phase == .finished)
        #expect(downloader.isDownloaded)
    }
}
