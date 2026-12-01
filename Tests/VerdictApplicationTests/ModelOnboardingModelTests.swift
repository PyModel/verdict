import Foundation
import Testing
import VerdictDomain
@testable import VerdictApplication

@MainActor
struct ModelOnboardingModelTests {
    private func makeFixture(savedToken: HuggingFaceToken? = nil) -> (ModelOnboardingModel, ServerSupervisor, ModelDownloader, InMemoryTokenStore, InMemoryModelStorage, FakeArtifactTransfer) {
        let storage = InMemoryModelStorage()
        let configStore = InMemoryConfigStore(initial: ServerConfig.defaultConfig(modelsRoot: storage.root))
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
            healthPollInterval: .milliseconds(5),
            healthPollAttempts: 5
        )
        let transfer = FakeArtifactTransfer()
        let downloader = ModelDownloader(storage: storage, transfer: transfer)
        let tokenStore = InMemoryTokenStore(initial: savedToken)
        let model = ModelOnboardingModel(supervisor: supervisor, downloader: downloader, tokenStore: tokenStore, system: system)
        return (model, supervisor, downloader, tokenStore, storage, transfer)
    }

    @Test func rejectsInvalidTokenWithoutSavingOrDownloading() throws {
        let (model, _, _, tokenStore, _, transfer) = makeFixture()
        model.tokenField = "not-a-valid-token"

        model.startSelected()

        #expect(model.tokenError != nil)
        #expect(try !tokenStore.exists())
        #expect(transfer.requests.isEmpty)
    }

    @Test func savesValidTokenDownloadsSelectedAndSwitchesModelWithDefaults() async throws {
        let (model, supervisor, downloader, tokenStore, storage, transfer) = makeFixture()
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
        let (model, _, _, tokenStore, _, _) = makeFixture(savedToken: saved)
        model.loadState()
        #expect(model.hasSavedToken)

        model.removeToken()

        #expect(!model.hasSavedToken)
        #expect(try !tokenStore.exists())
    }
}
