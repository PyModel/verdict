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
        #expect(downloader.phase == .finished(releaseID: ModelRelease.deciderFlash.id))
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
        #expect(downloader.phase == .finished(releaseID: ModelRelease.deciderFlash.id))
        #expect(downloader.activeReleaseID == nil)
        #expect(downloader.isDownloaded(.deciderFlash))
    }

    @Test func progressArrivingAfterTheDownloadEndedCannotMakeItBusyAgain() async {
        let storage = InMemoryModelStorage()
        let transfer = FakeArtifactTransfer()
        let downloader = ModelDownloader(storage: storage, transfer: transfer)
        downloader.download(.deciderFlash, token: nil) {}
        await downloader.waitForCurrentDownload()

        transfer.deliverLateProgress()
        for _ in 0..<50 { await Task.yield() }

        #expect(downloader.phase == .finished(releaseID: ModelRelease.deciderFlash.id))
        #expect(!downloader.isBusy)

        transfer.setError(ModelDownloadError(message: "HTTP 500"))
        let other = InMemoryModelStorage()
        let failing = ModelDownloader(storage: other, transfer: transfer)
        failing.download(.deciderFlash, token: nil) {}
        await failing.waitForCurrentDownload()
        transfer.deliverLateProgress()
        for _ in 0..<50 { await Task.yield() }
        #expect(failing.phase == .failed(releaseID: ModelRelease.deciderFlash.id, message: "HTTP 500"))
        #expect(!failing.isBusy)
    }

    @Test func aFailureBelongsToItsReleaseOnly() async {
        let downloader = ModelDownloader(storage: InMemoryModelStorage(), transfer: FakeArtifactTransfer())

        downloader.download(.decider27BQ4, token: nil) {}
        await downloader.waitForCurrentDownload()

        let message = downloader.phase.failure(for: ModelRelease.decider27BQ4.id)
        #expect(message?.contains("not hosted") == true)
        #expect(downloader.phase.failure(for: ModelRelease.deciderFlash.id) == nil)
    }

    @Test func localOnlyFilesAreCheckedAgainstTheirDigestOnceBeforeUse() async {
        let storage = InMemoryModelStorage()
        storage.markPresent(.decider27BQ4)
        let transfer = FakeArtifactTransfer()
        let downloader = ModelDownloader(storage: storage, transfer: transfer)

        var uses = 0
        downloader.download(.decider27BQ4, token: nil) { uses += 1 }
        await downloader.waitForCurrentDownload()
        downloader.download(.decider27BQ4, token: nil) { uses += 1 }
        await downloader.waitForCurrentDownload()

        #expect(uses == 2)
        #expect(transfer.requests.isEmpty)
        #expect(storage.verifiedFiles == [ModelRelease.decider27BQ4.model.name, ModelRelease.decider27BQ4.projector.name])
    }

    @Test func aLocalFileWithTheWrongDigestIsNotUsed() async {
        let storage = InMemoryModelStorage()
        storage.markPresent(.decider27BQ8)
        storage.setVerifyError(ModelDownloadError(message: "pplx-decider-v1.3-Q8_0.gguf failed its checksum. Replace it with the published file."))
        let downloader = ModelDownloader(storage: storage, transfer: FakeArtifactTransfer())

        var used = false
        downloader.download(.decider27BQ8, token: nil) { used = true }
        await downloader.waitForCurrentDownload()

        #expect(!used)
        #expect(downloader.phase.failure(for: ModelRelease.decider27BQ8.id)?.contains("checksum") == true)
    }

    @Test func lowDiskSpaceStopsBeforeAnyDownload() async {
        let storage = InMemoryModelStorage()
        storage.setFreeSpaceError(ModelDownloadError(message: "Not enough disk space"))
        let transfer = FakeArtifactTransfer()
        let downloader = ModelDownloader(storage: storage, transfer: transfer)

        downloader.download(.deciderFlash, token: nil) {}
        await downloader.waitForCurrentDownload()

        #expect(transfer.requests.isEmpty)
        #expect(downloader.phase == .failed(releaseID: ModelRelease.deciderFlash.id, message: "Not enough disk space"))
    }

    @Test func cancellingResetsPhaseToIdle() async {
        let transfer = FakeArtifactTransfer()
        let gate = AsyncGate()
        transfer.setGate(gate)
        let downloader = ModelDownloader(storage: InMemoryModelStorage(), transfer: transfer)

        downloader.download(.deciderFlash, token: nil) {}
        #expect(await eventually { !transfer.requests.isEmpty })
        downloader.cancel()
        await gate.open()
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

    @Test func aCancelThatLandsDuringTheLastFileStillStopsTheSwitch() async {
        let storage = InMemoryModelStorage()
        let release = ModelRelease.deciderFlash
        storage.setFile(atPath: release.location(of: release.model, in: storage.root).path(percentEncoded: false), size: release.model.size)
        let transfer = FakeArtifactTransfer()
        let gate = AsyncGate()
        storage.setInstallGate(gate)
        let downloader = ModelDownloader(storage: storage, transfer: transfer)
        var switched = false

        downloader.download(release, token: nil) { switched = true }
        #expect(await eventually { downloader.phase == .verifying(releaseID: release.id, file: release.projector.name) })
        downloader.cancel()
        await gate.open()
        await downloader.waitForCurrentDownload()

        #expect(!switched)
        #expect(downloader.phase == .idle)
    }

    @Test func freshlyDownloadedFilesAreNotHashedASecondTime() async {
        let storage = InMemoryModelStorage()
        let downloader = ModelDownloader(storage: storage, transfer: FakeArtifactTransfer())

        downloader.download(.deciderFlash, token: nil) {}
        await downloader.waitForCurrentDownload()

        #expect(downloader.phase == .finished(releaseID: ModelRelease.deciderFlash.id))
        #expect(storage.verifiedFiles.isEmpty)
    }
}
