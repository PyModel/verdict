import Foundation
import Testing
import VerdictDomain
@testable import VerdictApplication

@MainActor
struct ModelDownloaderTests {
    @Test func filesAlreadyInPlaceFinishWithoutTransfer() async {
        let storage = InMemoryModelStorage()
        storage.markPresent(.deciderFlash)
        let transfer = FakeArtifactTransfer()
        let downloader = ModelDownloader(storage: storage, transfer: transfer)

        var succeeded = false
        downloader.download(.deciderFlash, token: nil) { succeeded = true }
        await downloader.waitForCurrentDownload()

        #expect(succeeded)
        #expect(transfer.requests.isEmpty)
        #expect(downloader.phase == .finished)
        #expect(downloader.isDownloaded(.deciderFlash))
    }

    @Test func missingFilesDownloadWithTokenAndInstallBothArtifacts() async throws {
        let storage = InMemoryModelStorage()
        let transfer = FakeArtifactTransfer()
        let downloader = ModelDownloader(storage: storage, transfer: transfer)
        let token = try #require(HuggingFaceToken("hf_secret123456"))

        var succeeded = false
        downloader.download(.deciderFlash, token: token) { succeeded = true }
        await downloader.waitForCurrentDownload()

        #expect(succeeded)
        #expect(transfer.requests.count == 2)
        #expect(transfer.requests.allSatisfy { $0.token == token })
        #expect(storage.installedFiles == [ModelRelease.deciderFlash.model.name, ModelRelease.deciderFlash.projector.name])
        #expect(downloader.phase == .finished)
        #expect(downloader.activeReleaseID == nil)
        #expect(downloader.isDownloaded(.deciderFlash))
    }

    @Test func downloadingAnUnpublishedMissingReleaseFailsCleanly() async {
        let storage = InMemoryModelStorage()
        let transfer = FakeArtifactTransfer()
        let downloader = ModelDownloader(storage: storage, transfer: transfer)

        downloader.download(.decider27BQ4, token: nil) {}
        await downloader.waitForCurrentDownload()

        #expect(transfer.requests.isEmpty)
        guard case .failed(let message) = downloader.phase else {
            Issue.record("expected failed phase, got \(downloader.phase)")
            return
        }
        #expect(message.contains("not hosted"))
    }

    @Test func lowDiskSpaceStopsBeforeAnyDownload() async {
        let storage = InMemoryModelStorage()
        storage.setFreeSpaceError(ModelDownloadError(message: "Not enough disk space"))
        let transfer = FakeArtifactTransfer()
        let downloader = ModelDownloader(storage: storage, transfer: transfer)

        downloader.download(.deciderFlash, token: nil) {}
        await downloader.waitForCurrentDownload()

        #expect(transfer.requests.isEmpty)
        #expect(downloader.phase == .failed("Not enough disk space"))
    }

    @Test func cancellingResetsPhaseToIdle() async throws {
        let storage = InMemoryModelStorage()
        let transfer = FakeArtifactTransfer()
        transfer.setDelay(.seconds(5))
        let downloader = ModelDownloader(storage: storage, transfer: transfer)

        downloader.download(.deciderFlash, token: nil) {}
        try await Task.sleep(for: .milliseconds(20))
        downloader.cancel()
        await downloader.waitForCurrentDownload()

        #expect(downloader.phase == .idle)
        #expect(!downloader.isBusy)
    }

    @Test func refreshAllTracksMultipleReleasesOnDisk() {
        let storage = InMemoryModelStorage()
        storage.markPresent(.decider27BQ4)
        let downloader = ModelDownloader(storage: storage, transfer: FakeArtifactTransfer())

        downloader.refreshAll()

        #expect(!downloader.isDownloaded(.deciderFlash))
        #expect(downloader.isDownloaded(.decider27BQ4))
        #expect(!downloader.isDownloaded(.decider27BQ8))
    }
}
