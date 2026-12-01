import Foundation
import Testing
import VerdictDomain
@testable import VerdictApplication

@MainActor
struct ModelOnboardingModelTests {
    private func makeFixture(savedToken: HuggingFaceToken? = nil) -> (ModelOnboardingModel, ServerSupervisor, ModelDownloader, InMemoryTokenStore, InMemoryModelStorage, FakeArtifactTransfer, FakeInferenceRuntime) {
        let storage = InMemoryModelStorage()
        let configStore = InMemoryConfigStore(initial: ServerConfig.defaultConfig(modelsRoot: storage.root, physicalMemory: 64 * ModelRelease.gibibyte))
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
            healthPollInterval: .milliseconds(1)
        )
        let transfer = FakeArtifactTransfer()
        let downloader = ModelDownloader(storage: storage, transfer: transfer)
        let tokenStore = InMemoryTokenStore(initial: savedToken)
        let model = ModelOnboardingModel(supervisor: supervisor, downloader: downloader, tokenStore: tokenStore, system: system)
        return (model, supervisor, downloader, tokenStore, storage, transfer, runtime)
    }

    @Test func rejectsInvalidTokenWithoutSavingOrDownloading() throws {
        let (model, _, _, tokenStore, _, transfer, _) = makeFixture()
        model.tokenField = "not-a-valid-token"

        model.startSelected()

        #expect(model.tokenError != nil)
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
        storage.markPresent(.deciderFlash)
        runtime.healthy = true
        supervisor.start()
        #expect(await eventually { supervisor.state.isReady })
        model.loadState()

        #expect(model.isSelectedReady)
        #expect(!model.shouldAdvance)
        model.tokenField = "nope"
        model.startSelected()
        #expect(model.tokenError != nil)
        #expect(!model.shouldAdvance)

        model.tokenField = ""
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
}
