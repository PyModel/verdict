import Foundation
import Testing
import VerdictDomain
@testable import VerdictApplication

@MainActor
struct ModelOnboardingModelTests {
    private func makeFixture(savedToken: HuggingFaceToken? = nil, configure: (inout ServerConfig) -> Void = { _ in }) -> (ModelOnboardingModel, ServerSupervisor, ModelDownloader, InMemoryTokenStore, InMemoryModelStorage, FakeArtifactTransfer, FakeInferenceRuntime) {
        let storage = InMemoryModelStorage()
        var config = ServerConfig.defaultConfig(modelsRoot: storage.root, physicalMemory: 64 * ModelRelease.gibibyte)
        configure(&config)
        let configStore = InMemoryConfigStore(initial: config)
        let secretStore = InMemorySecretStore()
        let runtime = FakeInferenceRuntime()
        let system = FakeSystemEnvironment(physicalMemoryBytes: 64 * ModelRelease.gibibyte)
        let supervisor = ServerSupervisor(
            configStore: configStore,
            secretStore: secretStore,
            runtime: runtime,
            modelStorage: storage,
            system: system,
            stopGracePeriod: .milliseconds(10),
            crashRestartDelay: .milliseconds(10),
            healthPolicy: .fast
        )
        let transfer = FakeArtifactTransfer()
        let downloader = ModelDownloader(storage: storage, transfer: transfer)
        let tokenStore = InMemoryTokenStore(initial: savedToken)
        let model = ModelOnboardingModel(supervisor: supervisor, downloader: downloader, tokenStore: tokenStore, system: system)
        return (model, supervisor, downloader, tokenStore, storage, transfer, runtime)
    }

    @Test(arguments: [ModelRelease.clef2Q4, .clef2Q8])
    func localClefStartsWithoutUsingTheHiddenDownloadToken(_ release: ModelRelease) async throws {
        let (model, supervisor, downloader, store, storage, transfer, runtime) = makeFixture()
        runtime.healthy = true
        model.tokenField = "unfinished"
        model.startSelected()
        #expect(model.tokenError != nil)
        model.select(release)
        #expect(model.tokenError == nil)
        #expect(model.canStartSelected == (release == .clef2Q4))
        storage.markPresent(release)
        model.prepare(selecting: release)
        #expect(model.canStartSelected)
        #expect(!model.selectedNeedsDownload)
        model.startSelected()
        await downloader.waitForCurrentDownload()
        await supervisor.waitForPendingRestart()

        #expect(model.tokenError == nil)
        #expect(try !store.exists())
        #expect(transfer.requests.isEmpty)
        #expect(downloader.phase == .finished(releaseID: release.id))
        #expect(Set(storage.verifiedFiles) == Set(release.files.map(\.name)))
        #expect(supervisor.config.modelAlias == "clef-2")
        #expect(supervisor.config.modelPath.hasSuffix("/clef-2-GGUF/\(release.model.name)"))
        #expect(supervisor.config.mmprojPath?.hasSuffix("/clef-2-GGUF/mmproj-clef-2-BF16.gguf") == true)
        let size = release == .clef2Q4 ? 32_768 : 16_384
        #expect(supervisor.config.runtimeSizes == RuntimeSizes(contextSize: size, parallelSlots: 1, batchSize: size))
        #expect(supervisor.config.kvCacheType == .f16)
    }

    @Test func clefDownloadReusesTheProjectorAndWaitsForAnExplicitStart() async throws {
        let (model, supervisor, downloader, _, storage, transfer, _) = makeFixture()
        let release = ModelRelease.clef2Q4
        storage.setFile(atPath: release.location(of: release.projector, in: storage.root).path, size: release.projector.size)
        model.prepare(selecting: release)
        #expect(model.selectedNeedsDownload)
        #expect(transfer.requests.isEmpty)
        model.startSelected()
        await downloader.waitForCurrentDownload()
        await supervisor.waitForPendingRestart()

        let source = try #require(release.distribution.hostedSource)
        #expect(try transfer.requests.map(\.url) == [source.downloadURL(for: release.model)])
        #expect(transfer.requests.first?.token == nil)
        #expect(storage.installedFiles == [release.model.name])
        #expect(storage.verifiedFiles == [release.projector.name])
        #expect(supervisor.config.modelAlias == release.alias)
    }

    @Test(arguments: [ModelRelease.deciderFlash, .clef2Q4])
    func localStartNeverDownloadsAFileThatChangedAfterSelection(_ release: ModelRelease) async {
        let (model, supervisor, downloader, _, storage, transfer, runtime) = makeFixture()
        storage.markPresent(release)
        model.prepare(selecting: release)
        #expect(model.selectedIsDownloaded)
        let before = supervisor.config
        storage.setFile(atPath: release.location(of: release.model, in: storage.root).path, size: 1)
        model.startSelected()
        await downloader.waitForCurrentDownload()
        #expect(transfer.requests.isEmpty)
        #expect(runtime.launches.isEmpty)
        #expect(supervisor.config == before)
        #expect(model.selectedNeedsDownload)
        #expect(model.selectedPhase.failure(for: release.id) != nil)

        storage.markPresent(release)
        #expect(model.checkForFiles().isEmpty)
        #expect(model.selectedPhase == .idle)
        #expect(!model.hasSwitchedToSelection)
        #expect(transfer.requests.isEmpty)
    }

    @Test func cancellingVerificationDoesNotCompleteTheSwitch() async throws {
        let (model, _, downloader, _, storage, _, _) = makeFixture()
        let release = ModelRelease.deciderFlash
        storage.markPresent(release)
        let gate = AsyncGate()
        storage.setVerifyGate(gate)
        model.prepare(selecting: release)
        model.startSelected()
        #expect(await eventually { downloader.phase == .verifying(releaseID: release.id, file: release.model.name) })
        model.cancelDownload()
        await gate.open()
        await downloader.waitForCurrentDownload()
        #expect(!model.hasSwitchedToSelection)
        #expect(!model.shouldAdvance)
        #expect(downloader.phase == .idle)
    }

    @Test(arguments: [ModelRelease.clef2Q4, .clef2Q8, .decider27BQ4])
    func checkingForFilesReportsOnlyIncompleteFilesWithoutStarting(_ release: ModelRelease) throws {
        let (model, supervisor, downloader, store, storage, transfer, runtime) = makeFixture()
        let before = supervisor.config
        model.tokenField = "unfinished"
        model.prepare(selecting: release)
        #expect(model.checkForFiles() == [release.model, release.projector])
        storage.setFile(atPath: release.location(of: release.model, in: storage.root).path, size: release.model.size)
        storage.setFile(atPath: release.location(of: release.projector, in: storage.root).path, size: 1)
        #expect(model.checkForFiles() == [release.projector])
        storage.markPresent(release)
        #expect(model.checkForFiles().isEmpty)
        #expect(model.rowStatus(for: release) == .onDisk)
        #expect(model.selectedRelease == release)
        #expect(!model.selectedNeedsDownload)
        #expect(model.tokenError == nil)
        #expect(try !store.exists())
        #expect(transfer.requests.isEmpty)
        #expect(runtime.launches.isEmpty)
        #expect(downloader.phase == .idle)
        #expect(supervisor.config == before)
    }

    @Test func rediscoveredFlashStartsWithoutProcessingTheHiddenToken() async throws {
        let (model, supervisor, downloader, store, storage, transfer, runtime) = makeFixture()
        runtime.healthy = true
        model.tokenField = "unfinished"
        model.startSelected()
        #expect(model.tokenError != nil)
        model.select(.clef2Q4)
        storage.markPresent(.deciderFlash)
        model.prepare(selecting: .clef2Q4)
        model.select(.deciderFlash)
        #expect(!model.selectedNeedsDownload)
        model.startSelected()
        await downloader.waitForCurrentDownload()
        await supervisor.waitForPendingRestart()
        #expect(model.tokenError == nil)
        #expect(try !store.exists())
        #expect(transfer.requests.isEmpty)
        #expect(downloader.phase == .finished(releaseID: ModelRelease.deciderFlash.id))
        #expect(await eventually { model.shouldAdvance })
    }

    @Test func firstRunFetchesMissingFlashFilesAndWaitsForHealthBeforeConnecting() async {
        let (model, supervisor, downloader, _, _, transfer, runtime) = makeFixture()
        runtime.healthy = false
        model.select(.decider27BQ4)
        model.startFirstRun()
        await downloader.waitForCurrentDownload()
        await supervisor.waitForPendingRestart()
        #expect(model.selectedRelease == .deciderFlash)
        #expect(transfer.requests.count == ModelRelease.deciderFlash.files.count)
        #expect(supervisor.state == .loading)
        #expect(!model.canContinue)
        #expect(!model.shouldAdvance)
        runtime.healthy = true
        #expect(await eventually { model.canContinue && model.shouldAdvance })
    }

    @Test func firstRunReusesInstalledFlashWithoutDownloadingAgain() async {
        let (model, _, downloader, _, storage, transfer, runtime) = makeFixture()
        storage.markPresent(.deciderFlash)
        runtime.healthy = true
        model.prepare(selecting: nil)
        model.startFirstRun()
        await downloader.waitForCurrentDownload()
        #expect(transfer.requests.isEmpty)
        #expect(await eventually { model.shouldAdvance })
    }

    @Test func rejectsInvalidTokenWithoutSavingOrDownloading() throws {
        let (model, _, _, tokenStore, _, transfer, _) = makeFixture()
        model.tokenField = "not-a-valid-token"

        model.startSelected()

        #expect(model.tokenError != nil)
        #expect(model.showsToken)
        #expect(try !tokenStore.exists())
        #expect(transfer.requests.isEmpty)
    }

    @Test func savesValidTokenDownloadsSelectedAndSwitchesModelWithDefaults() async throws {
        let (model, supervisor, downloader, tokenStore, storage, transfer, _) = makeFixture()
        model.loadState()
        #expect(!model.hasSavedToken)

        model.tokenField = "hf_validtoken1234"
        model.startSelected()
        await downloader.waitForCurrentDownload()
        await supervisor.waitForPendingRestart()

        #expect(try tokenStore.load()?.rawValue == "hf_validtoken1234")
        #expect(model.hasSavedToken)
        #expect(model.tokenField.isEmpty)
        #expect(transfer.requests.count == 2)
        #expect(storage.hasExpectedSizes(for: .deciderFlash))
        #expect(supervisor.config.modelAlias == ModelRelease.deciderFlash.alias)
    }

    @Test func savingATokenWithoutStartingAModelLeavesDownloadsAndRuntimeAlone() throws {
        let (model, supervisor, downloader, store, _, transfer, _) = makeFixture()
        try model.saveToken("hf_fixture_value")
        #expect(model.hasSavedToken)
        #expect(try store.exists())
        #expect(throws: HuggingFaceTokenError.self) { try model.saveToken("not a token") }
        #expect(try store.load() == HuggingFaceToken("hf_fixture_value"))
        #expect(model.tokenField.isEmpty)
        #expect(transfer.requests.isEmpty)
        #expect(downloader.phase == .idle)
        #expect(supervisor.state == .stopped)
    }

    @Test func removesSavedTokenCleanly() throws {
        let saved = try #require(HuggingFaceToken("hf_existing123456"))
        let (model, _, _, tokenStore, _, _, _) = makeFixture(savedToken: saved)
        model.loadState()
        #expect(model.hasSavedToken)

        model.removeToken()

        #expect(!model.hasSavedToken)
        #expect(try !tokenStore.exists())
    }

    @Test func openingOnboardingWithAReadyModelDoesNotSkipAheadUntilTheUserStarts() async {
        let (model, supervisor, _, _, storage, _, runtime) = makeFixture()
        model.tokenField = "nope"
        model.startSelected()
        #expect(model.tokenError != nil)
        #expect(!model.shouldAdvance)

        model.tokenField = ""
        storage.markPresent(.deciderFlash)
        runtime.healthy = true
        supervisor.start()
        #expect(await eventually { supervisor.state.isReady })
        model.loadState()

        #expect(model.isSelectedReady)
        #expect(!model.shouldAdvance)
        model.startSelected()
        #expect(await eventually { model.shouldAdvance })
    }

    @Test func switchingModelsAdvancesOnlyAfterTheNewServerIsReady() async {
        let (model, supervisor, downloader, _, storage, _, runtime) = makeFixture()
        storage.markPresent(.deciderFlash)
        storage.markPresent(.decider27BQ4)
        runtime.healthy = true
        supervisor.start()
        #expect(await eventually { supervisor.state.isReady })

        let stopGate = AsyncGate()
        runtime.stopGate = stopGate
        model.loadState()
        model.select(.decider27BQ4)
        model.startSelected()
        await downloader.waitForCurrentDownload()

        #expect(model.selectedIsActive)
        #expect(!model.shouldAdvance)
        await stopGate.open()
        await supervisor.waitForPendingRestart()
        #expect(await eventually { model.shouldAdvance })
    }

    @Test func reopeningDuringADownloadSelectsTheDownloadingRelease() async {
        let (model, _, downloader, _, _, transfer, _) = makeFixture()
        model.select(.decider27BQ4)
        let gate = AsyncGate()
        transfer.setGate(gate)
        downloader.download(.deciderFlash, token: nil) {}

        model.prepare(selecting: .decider27BQ8)

        #expect(model.selectedRelease == .deciderFlash)
        #expect(model.isBusy)
        downloader.cancel()
        await gate.open()
        await downloader.waitForCurrentDownload()

        model.prepare(selecting: .decider27BQ8)
        #expect(model.selectedRelease == .decider27BQ8)
    }

    @Test func aConfiguredModelCanStartAfterARescan() async {
        let (model, _, downloader, _, storage, transfer, runtime) = makeFixture()
        model.prepare(selecting: .deciderFlash)
        storage.markPresent(.deciderFlash)
        #expect(model.checkForFiles().isEmpty)
        #expect(!model.isServerRunning)
        #expect(model.primaryActionTitle == "Start Verdict")
        runtime.healthy = true
        model.startSelected()
        await downloader.waitForCurrentDownload()
        #expect(await eventually { model.selectedServerState.isReady })
        #expect(model.isServerRunning)
        #expect(transfer.requests.isEmpty)
    }

    @Test func rowStatusDistinguishesInUseOnDiskAndLocalOnly() {
        let (model, _, _, _, storage, _, _) = makeFixture()
        storage.markPresent(.deciderFlash)
        model.loadState()

        #expect(model.rowStatus(for: .deciderFlash) == .inUse)
        #expect(model.rowStatus(for: .decider27BQ4) == .localOnly)
        storage.markPresent(.decider27BQ4)
        model.loadState()
        #expect(model.rowStatus(for: .decider27BQ4) == .onDisk)
    }

    @Test(arguments: [nil, "/custom/projector.gguf"] as [String?])
    func activatingCurrentModelFillsOnlyAMissingProjector(_ existingProjector: String?) async throws {
        let release = ModelRelease.deciderFlash
        let (model, supervisor, downloader, _, storage, _, runtime) = makeFixture {
            $0.mmprojPath = existingProjector
            $0.modelAlias = "my-model"
        }
        storage.markPresent(release)
        model.startSelected()
        await downloader.waitForCurrentDownload()
        await supervisor.waitForPendingRestart()

        let launched = try #require(runtime.launches.last?.config)
        #expect(launched.mmprojPath == (existingProjector ?? release.location(of: release.projector, in: storage.root).path))
        #expect(launched.modelAlias == "my-model")
    }

    @Test func selectingAnotherCopyStartsTheVerifiedCopy() async throws {
        let release = ModelRelease.deciderFlash
        let original = URL(filePath: "/previous-installation")
        let (model, supervisor, downloader, _, storage, _, runtime) = makeFixture {
            release.apply(to: &$0, folder: original)
        }
        for file in release.files {
            storage.setFile(atPath: original.appending(path: file.name).path, size: file.size)
        }
        storage.markPresent(release)
        let selected = release.location(of: release.model, in: storage.root)
        #expect(storage.matches(release, config: supervisor.config))
        #expect(try !model.useLocalFile(at: selected))
        await downloader.waitForCurrentDownload()
        await supervisor.waitForPendingRestart()

        #expect(Set(storage.verifiedFiles) == Set(release.files.map(\.name)))
        let launched = try #require(runtime.launches.last?.config)
        #expect(launched.modelPath == selected.path)
        #expect(launched.mmprojPath == release.location(of: release.projector, in: storage.root).path)
    }

    @Test func choosingAHandPlacedCatalogFileVerifiesItBeforeSwitching() async throws {
        let (model, supervisor, downloader, _, storage, transfer, _) = makeFixture()
        let release = ModelRelease.decider27BQ4
        storage.markPresent(release)
        model.loadState()

        let finished = try model.useLocalFile(at: release.location(of: release.model, in: storage.root))
        #expect(!finished)
        await downloader.waitForCurrentDownload()
        await supervisor.waitForPendingRestart()

        #expect(Set(storage.verifiedFiles) == Set(release.files.map(\.name)))
        #expect(transfer.requests.isEmpty)
        #expect(supervisor.config.modelAlias == release.alias)
        #expect(model.hasSwitchedToSelection)
    }

    @Test func aCorruptHandPlacedCatalogFileIsNotUsed() async throws {
        let (model, supervisor, downloader, _, storage, _, _) = makeFixture()
        let release = ModelRelease.decider27BQ4
        storage.markPresent(release)
        storage.setVerifyError(ModelDownloadError(message: "checksum mismatch"))
        model.loadState()
        let before = supervisor.config

        _ = try model.useLocalFile(at: release.location(of: release.model, in: storage.root))
        await downloader.waitForCurrentDownload()

        #expect(supervisor.config == before)
        #expect(!model.hasSwitchedToSelection)
        #expect(model.phase.failure(for: release.id) != nil)
    }

    @Test func choosingAnUnlistedFileSwitchesAtOnceAndShowsAsCustom() async throws {
        let (model, supervisor, _, _, _, _, _) = makeFixture()

        let finished = try model.useLocalFile(at: URL(filePath: "/custom/Qwen3-VL-8B-Q4_K_M.gguf"))
        #expect(finished)
        await supervisor.waitForPendingRestart()

        #expect(model.customModelName == "Qwen3-VL-8B")
        #expect(model.releases(in: [.inUse]).isEmpty)
    }

    @Test func pickerSectionsSplitReleasesByWhereTheyAre() {
        let (model, _, _, _, storage, _, _) = makeFixture()
        storage.markPresent(.deciderFlash)
        model.loadState()

        #expect(model.releases(in: [.inUse, .onDisk]) == [.deciderFlash])
        #expect(model.releases(in: [.notDownloaded]).allSatisfy { $0.isDownloadable })
        #expect(model.releases(in: [.localOnly]).allSatisfy { !$0.isDownloadable })
        #expect(model.customModelName == nil)
    }

    @Test func choosingAFileOfAHostedModelWithPartsMissingSelectsItWithoutDownloading() throws {
        let (model, _, downloader, _, storage, transfer, _) = makeFixture()
        let release = ModelRelease.deciderFlash
        storage.setFile(atPath: release.location(of: release.model, in: storage.root).path(percentEncoded: false), size: release.model.size)

        #expect(try !model.useLocalFile(at: release.location(of: release.model, in: storage.root)))

        #expect(model.selectedRelease == release)
        #expect(model.selectedNeedsDownload)
        #expect(!downloader.isBusy)
        #expect(transfer.requests.isEmpty)
    }

    @Test func anotherModelsFailureIsNotShownForTheSelection() async throws {
        let (model, _, downloader, _, _, transfer, _) = makeFixture()
        transfer.setError(ModelDownloadError(message: "offline"))
        model.startSelected()
        await downloader.waitForCurrentDownload()
        #expect(model.selectedPhase.failure(for: model.selectedRelease.id) != nil)

        transfer.setError(nil)
        model.select(.decider27BQ4)
        #expect(model.selectedPhase == .idle)
    }

    @Test func reopeningAfterAStartDoesNotAdvanceOnTheNextReadyServer() async {
        let (model, supervisor, downloader, _, storage, _, runtime) = makeFixture()
        storage.markPresent(.deciderFlash)
        runtime.healthy = true
        model.prepare(selecting: nil)
        model.startSelected()
        await downloader.waitForCurrentDownload()
        #expect(await eventually { model.shouldAdvance })

        model.prepare(selecting: nil)
        supervisor.restart()
        await supervisor.waitForPendingRestart()
        #expect(await eventually { supervisor.state.isReady })
        #expect(!model.shouldAdvance)
    }

    @Test func theConfiguredModelIsNotInUseUntilItsFilesAreOnDisk() {
        let (model, _, _, _, storage, _, _) = makeFixture()
        model.loadState()
        #expect(model.rowStatus(for: .deciderFlash) == .notDownloaded)
        #expect(model.releases(in: [.inUse, .onDisk]).isEmpty)

        storage.markPresent(.deciderFlash)
        model.loadState()
        #expect(model.rowStatus(for: .deciderFlash) == .inUse)
    }

    @Test func aHandPlacedFileOfAHostedModelIsVerifiedOnceBeforeUse() async throws {
        let (model, _, downloader, _, storage, transfer, _) = makeFixture()
        let release = ModelRelease.deciderFlash
        storage.markPresent(release)

        _ = try model.useLocalFile(at: release.location(of: release.model, in: storage.root))
        await downloader.waitForCurrentDownload()

        #expect(Set(storage.verifiedFiles) == Set(release.files.map(\.name)))
        #expect(transfer.requests.isEmpty)
    }

    @Test func pickingTheInUseModelsFileKeepsTheSheetOpenUntilItsCheckEndsAndShowsAFailure() async throws {
        let (model, _, downloader, _, storage, _, _) = makeFixture()
        let release = ModelRelease.deciderFlash
        storage.markPresent(release)
        storage.setVerifyError(ModelDownloadError(message: "checksum mismatch"))
        let checking = AsyncGate()
        storage.setVerifyGate(checking)

        _ = try model.useLocalFile(at: release.location(of: release.model, in: storage.root))
        #expect(await eventually { downloader.isBusy })
        #expect(!model.hasSwitchedToSelection)

        await checking.open()
        await downloader.waitForCurrentDownload()
        #expect(!model.hasSwitchedToSelection)
        #expect(model.selectedPhase.failure(for: release.id) != nil)
    }
}
