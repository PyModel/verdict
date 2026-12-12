import Foundation
import Testing
import VerdictDomain
@testable import VerdictApplication

@MainActor
struct ServerSupervisorTests {
    private struct Fixture {
        let supervisor: ServerSupervisor
        let configStore: InMemoryConfigStore
        let secretStore: InMemorySecretStore
        let runtime: FakeInferenceRuntime
        let storage: InMemoryModelStorage
    }

    private func makeFixture(
        config: ServerConfig? = nil,
        modelPresent: Bool = true,
        projectorPresent: Bool = true,
        physicalMemory: UInt64 = 64 * ModelRelease.gibibyte,
        healthPolicy: HealthPolicy = .fast
    ) -> Fixture {
        let initial = config ?? ServerConfig(port: .default, modelPath: "/models/model.gguf", mmprojPath: "/models/mmproj.gguf")
        let configStore = InMemoryConfigStore(initial: initial)
        let secretStore = InMemorySecretStore()
        let runtime = FakeInferenceRuntime()
        let storage = InMemoryModelStorage()
        if modelPresent {
            storage.setFile(atPath: initial.modelPath, size: 1024)
        }
        if projectorPresent, let projector = initial.mmprojPath {
            storage.setFile(atPath: projector, size: 512)
        }
        let supervisor = ServerSupervisor(
            configStore: configStore,
            secretStore: secretStore,
            runtime: runtime,
            modelStorage: storage,
            system: FakeSystemEnvironment(physicalMemoryBytes: physicalMemory),
            stopGracePeriod: .milliseconds(50),
            crashRestartDelay: .zero,
            healthPolicy: healthPolicy
        )
        return Fixture(supervisor: supervisor, configStore: configStore, secretStore: secretStore, runtime: runtime, storage: storage)
    }

    @Test func changingThePortKeepsExternalEditsToConfigStore() async throws {
        let fixture = makeFixture()
        var edited = try fixture.configStore.loadOrCreate()
        edited.contextSize = 4096
        try fixture.configStore.save(edited)

        let port = try #require(ServerPort(rawValue: 9200))
        fixture.supervisor.port = port
        await fixture.supervisor.waitForPendingRestart()

        let saved = try fixture.configStore.loadOrCreate()
        #expect(saved.port == port)
        #expect(saved.contextSize == 4096)
        #expect(fixture.supervisor.config == saved)
    }

    @Test func unreadableConfigStoreFailsWithoutOverwriting() throws {
        let fixture = makeFixture()
        fixture.configStore.setLoadError(CocoaError(.fileReadCorruptFile))

        fixture.supervisor.port = try #require(ServerPort(rawValue: 9200))

        #expect(fixture.configStore.saveCount == 0)
        #expect(fixture.supervisor.configError != nil)
    }

    @Test func aRepairedConfigIsReportedAndStillStarts() {
        let fixture = makeFixture()
        fixture.configStore.setRepairs(["config.json asks for port 80"])
        fixture.supervisor.restart()

        #expect(fixture.supervisor.configNotice == "config.json asks for port 80")
        #expect(fixture.supervisor.state == .loading)
    }

    @Test func failedConfigSaveLeavesTheRunningServerAlone() async throws {
        let fixture = makeFixture()
        fixture.runtime.healthy = true
        fixture.supervisor.start()
        #expect(await eventually { fixture.supervisor.state.isReady })
        fixture.configStore.setSaveError(CocoaError(.fileWriteNoPermission))

        fixture.supervisor.port = try #require(ServerPort(rawValue: 9300))

        #expect(fixture.supervisor.state.isReady)
        #expect(fixture.supervisor.config.port == .default)
        #expect(fixture.supervisor.configError != nil)
        #expect(fixture.runtime.launches.count == 1)
    }

    @Test func launchFailuresAreReportedAndForeignListenersBlockThePort() {
        let noBinary = makeFixture()
        noBinary.runtime.launchError = .executableMissing
        noBinary.supervisor.start()
        #expect(noBinary.supervisor.state == .failed("llama-server is missing from the app bundle"))

        let noModel = makeFixture(modelPresent: false)
        noModel.supervisor.start()
        #expect(noModel.supervisor.state == .failed("Model not found"))
        #expect(noModel.runtime.launches.isEmpty)

        let busy = makeFixture()
        busy.runtime.busyPorts = [.default]
        busy.supervisor.start()
        #expect(busy.supervisor.state == .failed("Port 8012 is in use"))
    }

    @Test func leftoverServerFromACrashedSessionIsReclaimedOffTheMainActorBeforeLaunching() async {
        let fixture = makeFixture()
        fixture.runtime.leftoverServerPorts = [.default]

        fixture.supervisor.start()
        #expect(fixture.supervisor.state == .loading)
        #expect(fixture.runtime.launches.isEmpty)

        await fixture.supervisor.waitForPendingRestart()
        #expect(fixture.runtime.launches.count == 1)
        #expect(fixture.supervisor.state == .loading)
    }

    @Test func validatePortInputChecksFormatAndActiveListeners() throws {
        let fixture = makeFixture()
        let busyPort = try #require(ServerPort(rawValue: 9000))
        let freePort = try #require(ServerPort(rawValue: 9001))
        fixture.runtime.busyPorts = [busyPort]
        #expect(fixture.supervisor.validatePortInput("8012") == .valid(.default))
        #expect(fixture.supervisor.validatePortInput("9001") == .valid(freePort))
        guard case .invalid(let message) = fixture.supervisor.validatePortInput("9000") else {
            Issue.record("expected busy port rejection")
            return
        }
        #expect(message.contains("9000"))
    }

    @Test func networkAPIKeyIsCreatedBeforeLaunchAndPasswordIsRequired() throws {
        var config = ServerConfig(port: .default, modelPath: "/models/model.gguf", mmprojPath: nil, shareOnNetwork: true, networkAuth: .apiKey)
        let apiKey = makeFixture(config: config)
        apiKey.supervisor.start()
        #expect(try apiKey.supervisor.readAPIKey().rawValue.hasPrefix("vk_"))
        #expect(apiKey.runtime.launches.first?.secretFile == apiKey.secretStore.apiKeyURL)

        config.networkAuth = .password
        let password = makeFixture(config: config)
        password.supervisor.start()
        #expect(password.supervisor.state == .failed(NetworkSecretError.passwordNotSet.localizedDescription))
        #expect(password.runtime.launches.isEmpty)

        config.shareOnNetwork = false
        let loopback = makeFixture(config: config)
        loopback.supervisor.start()
        #expect(loopback.runtime.launches.first?.secretFile == nil)
    }

    @Test func savingANetworkPasswordRestartsOnlyAPasswordProtectedServer() async throws {
        let config = ServerConfig(port: .default, modelPath: "/models/model.gguf", mmprojPath: nil, shareOnNetwork: true, networkAuth: .password)
        let fixture = makeFixture(config: config)
        fixture.supervisor.start()
        #expect(fixture.runtime.launches.isEmpty)

        try fixture.supervisor.setNetworkPassword(NetworkPassword("correct-horse"))
        await fixture.supervisor.waitForPendingRestart()

        #expect(fixture.runtime.launches.first?.secretFile == fixture.secretStore.passwordURL)
    }

    @Test func switchingTo27BWithRuntimeDefaultsTunesContextAndKVCache() async throws {
        let fixture = makeFixture(physicalMemory: 32 * ModelRelease.gibibyte)
        fixture.supervisor.useModel(.decider27BQ4)
        await fixture.supervisor.waitForPendingRestart()

        let saved = try fixture.configStore.loadOrCreate()
        #expect(saved.modelAlias == "pplx-decider-v1.3")
        #expect(saved.contextSize == 16_384)
        #expect(saved.parallelSlots == 1)
        #expect(saved.batchSize == 16_384)
        #expect(saved.kvCacheType == .q8_0)

        fixture.supervisor.kvCacheType = .f16
        await fixture.supervisor.waitForPendingRestart()
        #expect(try fixture.configStore.loadOrCreate().kvCacheType == .f16)
    }

    private static func catalogConfig(_ release: ModelRelease, sizes: RuntimeSizes) -> ServerConfig {
        var config = ServerConfig(modelPath: "", mmprojPath: nil)
        release.apply(to: &config, root: URL(filePath: "/models"))
        config.runtimeSizes = sizes
        return config
    }

    @Test func loadingAConfigWithSizesVerdictChoseMovesThemToThisModelAndMac() async throws {
        let legacy = Self.catalogConfig(.decider27BQ4, sizes: RuntimeSizes(contextSize: 65_536, parallelSlots: 2, batchSize: 32_768))
        let fixture = makeFixture(config: legacy, physicalMemory: 128 * ModelRelease.gibibyte)
        let wide = RuntimeSizes(contextSize: 131_072, parallelSlots: 2, batchSize: 65_536)

        #expect(fixture.supervisor.config.runtimeSizes == wide)
        #expect(try fixture.configStore.loadOrCreate().runtimeSizes == wide)
        #expect(fixture.supervisor.recommendedRuntime == nil)

        fixture.supervisor.start()
        #expect(fixture.runtime.launches.last?.config.runtimeSizes == wide)
        fixture.supervisor.stop()
    }

    @Test func handSetSizesAreKeptAndUseRecommendedReplacesThem() async throws {
        let custom = RuntimeSizes(contextSize: 50_000, parallelSlots: 2, batchSize: 25_000)
        var pinned = Self.catalogConfig(.decider27BQ4, sizes: custom)
        pinned.runtimeTuning = .manual
        let fixture = makeFixture(config: pinned, physicalMemory: 128 * ModelRelease.gibibyte)
        let wide = RuntimeSizes(contextSize: 131_072, parallelSlots: 2, batchSize: 65_536)

        #expect(fixture.supervisor.config.runtimeSizes == custom)
        #expect(fixture.configStore.saveCount == 0)
        #expect(fixture.supervisor.recommendedRuntime == wide)

        fixture.supervisor.useRecommendedRuntime()
        await fixture.supervisor.waitForPendingRestart()
        let saved = try fixture.configStore.loadOrCreate()
        #expect(saved.runtimeSizes == wide)
        #expect(saved.runtimeTuning == .automatic)
        #expect(fixture.supervisor.recommendedRuntime == nil)
    }

    @Test func anEditWhileSavingRecommendedSizesIsUsedForTheLaunch() async {
        let fixture = makeFixture(config: Self.catalogConfig(.deciderFlash, sizes: Self.flashWide))
        fixture.configStore.savedConfig = Self.catalogConfig(.deciderFlash, sizes: Self.flashSmall)
        var edited = Self.catalogConfig(.deciderFlash, sizes: Self.flashMiddle)
        edited.runtimeTuning = .manual
        fixture.configStore.editAfterNextLoad(edited)
        fixture.supervisor.restart()
        await fixture.supervisor.waitForPendingRestart()
        #expect(fixture.runtime.launches.last?.config == edited)
        #expect(fixture.configStore.saveCount == 0)
        fixture.supervisor.stop()
    }

    @Test func aFailedSaveOfTheFollowedSizesStillLaunchesWithThem() throws {
        let legacy = Self.catalogConfig(.decider27BQ4, sizes: RuntimeSizes(contextSize: 65_536, parallelSlots: 2, batchSize: 32_768))
        let configStore = InMemoryConfigStore(initial: legacy)
        configStore.setSaveError(CocoaError(.fileWriteNoPermission))
        let storage = InMemoryModelStorage()
        storage.setFile(atPath: legacy.modelPath, size: 1024)
        let supervisor = ServerSupervisor(
            configStore: configStore,
            secretStore: InMemorySecretStore(),
            runtime: FakeInferenceRuntime(),
            modelStorage: storage,
            system: FakeSystemEnvironment(physicalMemoryBytes: 128 * ModelRelease.gibibyte),
            stopGracePeriod: .milliseconds(50),
            crashRestartDelay: .zero,
            healthPolicy: .fast
        )
        #expect(supervisor.config.runtimeSizes == RuntimeSizes(contextSize: 131_072, parallelSlots: 2, batchSize: 65_536))
        #expect(supervisor.configError?.hasPrefix("Could not save the recommended context") == true)
    }

    @Test func useLocalModelAttachesSiblingProjectorAndInfersAlias() async throws {
        let fixture = makeFixture()
        let modelURL = URL(filePath: "/custom/pplx-decider-v1.3-Q4_K_M.gguf")
        let projectorURL = URL(filePath: "/custom/mmproj-pplx-decider-v1.3-BF16.gguf")
        fixture.storage.setSiblingProjector(projectorURL, for: modelURL)

        #expect(try fixture.supervisor.useLocalModel(at: modelURL) == nil)
        await fixture.supervisor.waitForPendingRestart()

        let saved = try fixture.configStore.loadOrCreate()
        #expect(saved.modelPath == modelURL.path(percentEncoded: false))
        #expect(saved.mmprojPath == projectorURL.path(percentEncoded: false))
        #expect(saved.modelAlias == "pplx-decider-v1.3")
    }

    @Test func choosingAProjectorOrANonGGUFFileIsRejected() throws {
        let fixture = makeFixture()
        #expect(throws: LocalModelError.isProjector("mmproj-pplx-decider-v1.3-BF16.gguf")) {
            try fixture.supervisor.useLocalModel(at: URL(filePath: "/custom/mmproj-pplx-decider-v1.3-BF16.gguf"))
        }
        #expect(throws: LocalModelError.notGGUF("notes.txt")) {
            try fixture.supervisor.useLocalModel(at: URL(filePath: "/custom/notes.txt"))
        }
        #expect(throws: LocalModelError.notFirstShard("Qwen3-235B-Q4_K_M-00001-of-00003.gguf")) {
            try fixture.supervisor.useLocalModel(at: URL(filePath: "/custom/Qwen3-235B-Q4_K_M-00002-of-00003.gguf"))
        }
        #expect(fixture.configStore.saveCount == 0)
    }

    @Test func choosingACatalogFileLocallyHandsBackThatReleaseWithoutApplyingIt() throws {
        let fixture = makeFixture(physicalMemory: 32 * ModelRelease.gibibyte)
        let release = ModelRelease.decider27BQ4
        let modelURL = release.location(of: release.model, in: fixture.storage.root)
        let before = try fixture.configStore.loadOrCreate()

        #expect(try fixture.supervisor.useLocalModel(at: modelURL) == release)

        #expect(try fixture.configStore.loadOrCreate() == before)
        #expect(fixture.configStore.saveCount == 0)
    }

    @Test func applyingACatalogReleaseSetsItsProjectorAndRuntimeDefaults() async throws {
        let fixture = makeFixture(physicalMemory: 32 * ModelRelease.gibibyte)
        let release = ModelRelease.decider27BQ4

        fixture.supervisor.useModel(release)
        await fixture.supervisor.waitForPendingRestart()

        let saved = try fixture.configStore.loadOrCreate()
        #expect(saved.mmprojPath == release.location(of: release.projector, in: fixture.storage.root).path(percentEncoded: false))
        #expect(saved.contextSize == 16_384)
        #expect(saved.kvCacheType == .q8_0)
    }

    @Test func restartReturnsWhileTheOldServerStopsAndStopCancelsIt() async throws {
        let fixture = makeFixture()
        let firstStop = AsyncGate()
        fixture.runtime.stopGate = firstStop
        fixture.supervisor.start()

        fixture.supervisor.restart()
        #expect(fixture.runtime.launches.count == 1)
        #expect(fixture.supervisor.state == .loading)
        await firstStop.open()
        await fixture.supervisor.waitForPendingRestart()
        #expect(fixture.runtime.launches.count == 2)
        #expect(fixture.runtime.launches[0].process.asyncStopCount == 1)

        fixture.runtime.stopGate = AsyncGate()
        let blocked = fixture.runtime.launches.count
        fixture.supervisor.restart()
        fixture.supervisor.stop()
        await fixture.supervisor.waitForPendingRestart()

        #expect(fixture.runtime.launches.count == blocked)
        #expect(fixture.runtime.launches[1].process.syncStopCount == 1)
        #expect(fixture.supervisor.state == .stopped)
    }

    @Test func overlappingRestartsLaunchExactlyOneNewServer() async {
        let fixture = makeFixture()
        fixture.supervisor.start()

        fixture.supervisor.restart()
        fixture.supervisor.restart()
        fixture.supervisor.restart()
        await fixture.supervisor.waitForPendingRestart()

        #expect(fixture.runtime.launches.count == 2)
        #expect(fixture.runtime.launches[0].process.hasExited)
        #expect(!fixture.runtime.launches[1].process.hasExited)
    }

    @Test func aConfigChangeShowsLoadingUntilTheNewServerIsHealthy() async throws {
        let fixture = makeFixture()
        fixture.runtime.healthy = true
        fixture.supervisor.start()
        #expect(await eventually { fixture.supervisor.state.isReady })

        let stopGate = AsyncGate()
        fixture.runtime.stopGate = stopGate
        fixture.supervisor.port = try #require(ServerPort(rawValue: 9400))

        #expect(fixture.supervisor.state == .loading)
        await stopGate.open()
        await fixture.supervisor.waitForPendingRestart()
        #expect(await eventually { fixture.supervisor.state.isReady })
        #expect(fixture.runtime.launches.last?.config.port.rawValue == 9400)
        #expect(fixture.runtime.launches.count == 2)
    }

    @Test func aHealthCheckStillInFlightCannotMarkAStoppedServerReady() async {
        let fixture = makeFixture()
        let gate = AsyncGate()
        fixture.runtime.healthCheckGate = gate
        fixture.supervisor.start()
        await Task.yield()

        fixture.supervisor.stop()
        fixture.runtime.healthy = true
        await gate.open()
        for _ in 0..<100 { await Task.yield() }

        #expect(fixture.supervisor.state == .stopped)
    }

    @Test func aHealthCheckFromTheOldServerCannotMarkTheRestartedServerReady() async {
        let fixture = makeFixture()
        let oldCheck = AsyncGate()
        fixture.runtime.healthCheckGate = oldCheck
        fixture.supervisor.start()
        await Task.yield()

        fixture.runtime.healthCheckGate = AsyncGate()
        fixture.supervisor.restart()
        await fixture.supervisor.waitForPendingRestart()
        fixture.runtime.healthy = true
        await oldCheck.open()
        for _ in 0..<100 { await Task.yield() }

        #expect(fixture.runtime.launches.count == 2)
        #expect(fixture.supervisor.state == .loading)
    }

    @Test func aSlowLoadingServerKeepsLoadingAndStartDoesNotLaunchASecondOne() async {
        let fixture = makeFixture()
        fixture.supervisor.start()
        for _ in 0..<500 { await Task.yield() }

        #expect(fixture.supervisor.state == .loading)
        fixture.supervisor.start()
        #expect(fixture.runtime.launches.count == 1)

        fixture.runtime.healthy = true
        #expect(await eventually { fixture.supervisor.state == .ready(images: true) })
    }

    @Test func crashingServerStopsAfterThreeRestartsAndAManualStartGetsFreshRetries() async {
        let fixture = makeFixture()
        fixture.runtime.crashOnLaunch = 3
        fixture.supervisor.start()
        let exhausted = ServerState.failed("Server stopped (exit 3) after 3 restarts, see log")
        #expect(await eventually { fixture.supervisor.state == exhausted })
        #expect(fixture.runtime.launches.count == 1 + ServerSupervisor.maxCrashRestarts)

        fixture.supervisor.start()
        #expect(await eventually { fixture.supervisor.state == exhausted && fixture.runtime.launches.count == 2 * (1 + ServerSupervisor.maxCrashRestarts) })
    }

    private static let flashWide = RuntimeSizes(contextSize: 65_536, parallelSlots: 2, batchSize: 32_768)
    private static let flashMiddle = RuntimeSizes(contextSize: 32_768, parallelSlots: 2, batchSize: 16_384)
    private static let flashSmall = RuntimeSizes(contextSize: 16_384, parallelSlots: 1, batchSize: 16_384)

    @Test func aSixteenGigabyteMacMovesOffTheBatchThatRanOutOfMemoryThere() throws {
        let fixture = makeFixture(config: Self.catalogConfig(.deciderFlash, sizes: Self.flashWide), physicalMemory: 16 * ModelRelease.gibibyte)
        #expect(fixture.supervisor.config.runtimeSizes == Self.flashMiddle)
        #expect(try fixture.configStore.loadOrCreate().runtimeSizes == Self.flashMiddle)
    }

    @Test func aServerThatRunsOutOfGPUMemoryWhileLoadingRestartsWithTheNextSmallerSizes() async throws {
        let fixture = makeFixture(config: Self.catalogConfig(.deciderFlash, sizes: Self.flashWide), physicalMemory: 32 * ModelRelease.gibibyte)
        fixture.runtime.exitOnLaunch = { $0.batchSize > 16_384 ? InferenceExitStatus.startupOutOfMemory : nil }
        fixture.supervisor.start()

        #expect(await eventually { fixture.runtime.launches.count == 2 })
        fixture.runtime.healthy = true
        #expect(await eventually { fixture.supervisor.state.isReady })
        #expect(fixture.runtime.launches.map(\.config.runtimeSizes) == [Self.flashWide, Self.flashMiddle])
        let saved = try fixture.configStore.loadOrCreate()
        #expect(saved.runtimeSizes == Self.flashMiddle)
        #expect(saved.failedRuntimeSizes == Self.flashWide)
        #expect(saved.runtimeTuning == .automatic)
        #expect(fixture.supervisor.configNotice == "The GPU ran out of memory with a batch of \(32_768.formatted()) tokens, "
            + "so Verdict now uses a batch of \(16_384.formatted()) and a context of \(32_768.formatted()).")
        #expect(fixture.supervisor.recommendedRuntime == nil)

        fixture.supervisor.restart()
        await fixture.supervisor.waitForPendingRestart()
        #expect(fixture.runtime.launches.last?.config.runtimeSizes == Self.flashMiddle)
        fixture.supervisor.stop()
    }

    @Test func aServerThatRunsOutOfGPUMemoryAtEverySizeFailsWithTheReason() async {
        let fixture = makeFixture(config: Self.catalogConfig(.deciderFlash, sizes: Self.flashWide), physicalMemory: 32 * ModelRelease.gibibyte)
        fixture.runtime.exitOnLaunch = { _ in InferenceExitStatus.startupOutOfMemory }
        fixture.supervisor.start()

        let reason = ServerState.failed("The GPU ran out of memory loading the model with a context of \(16_384.formatted()) tokens and a batch of \(16_384.formatted()). "
            + "Lower contextSize and batchSize in config.json, or choose a smaller model. See the server log.")
        #expect(await eventually { fixture.supervisor.state == reason })
        #expect(fixture.runtime.launches.map(\.config.runtimeSizes) == [Self.flashWide, Self.flashMiddle, Self.flashSmall])
    }

    @Test(arguments: [RuntimeTuning.manual, .automatic])
    func sizesSomeoneSetAreNotLoweredWhenTheGPURunsOutOfMemory(tuning: RuntimeTuning) async throws {
        var config = Self.catalogConfig(.deciderFlash, sizes: tuning == .manual ? Self.flashWide : RuntimeSizes(contextSize: 50_000, parallelSlots: 2, batchSize: 25_000))
        config.runtimeTuning = tuning
        let fixture = makeFixture(config: config, physicalMemory: 32 * ModelRelease.gibibyte)
        fixture.runtime.exitOnLaunch = { _ in InferenceExitStatus.startupOutOfMemory }
        fixture.supervisor.start()

        #expect(await eventually { if case .failed = fixture.supervisor.state { true } else { false } })
        #expect(fixture.runtime.launches.count == 1)
        #expect(try fixture.configStore.loadOrCreate() == config)
    }

    @Test func aPinnedSizeThatRunsOutOfMemoryPointsToTheSmallerRecommendation() async throws {
        var config = Self.catalogConfig(.deciderFlash, sizes: Self.flashWide)
        config.runtimeTuning = .manual
        let fixture = makeFixture(config: config, physicalMemory: 16 * ModelRelease.gibibyte)
        fixture.runtime.exitOnLaunch = { _ in InferenceExitStatus.startupOutOfMemory }
        fixture.supervisor.start()

        let reason = ServerState.failed("The GPU ran out of memory loading the model with a context of \(65_536.formatted()) tokens and a batch of \(32_768.formatted()). "
            + "Choose Use Recommended on the Model page to use a context of \(32_768.formatted()) and a batch of \(16_384.formatted()), "
            + "or lower contextSize and batchSize in config.json. See the server log.")
        #expect(await eventually { fixture.supervisor.state == reason })
        #expect(fixture.supervisor.recommendedRuntime == Self.flashMiddle)
        #expect(try fixture.configStore.loadOrCreate() == config)
    }

    @Test func aPinnedSizeBelowTheRecommendationKeepsTheConfigAdvice() async {
        var config = Self.catalogConfig(.deciderFlash, sizes: Self.flashMiddle)
        config.runtimeTuning = .manual
        let fixture = makeFixture(config: config, physicalMemory: 32 * ModelRelease.gibibyte)
        fixture.runtime.exitOnLaunch = { _ in InferenceExitStatus.startupOutOfMemory }
        fixture.supervisor.start()

        let reason = ServerState.failed("The GPU ran out of memory loading the model with a context of \(32_768.formatted()) tokens and a batch of \(16_384.formatted()). "
            + "Lower contextSize and batchSize in config.json, or choose a smaller model. See the server log.")
        #expect(await eventually { fixture.supervisor.state == reason })
        #expect(fixture.supervisor.recommendedRuntime == Self.flashWide)
    }

    @Test func sizesEditedWhileTheServerLoadedAreLaunchedInsteadOfLowered() async throws {
        let fixture = makeFixture(config: Self.catalogConfig(.deciderFlash, sizes: Self.flashWide), physicalMemory: 32 * ModelRelease.gibibyte)
        fixture.supervisor.start()
        #expect(await eventually { fixture.runtime.launches.count == 1 })

        var edited = Self.catalogConfig(.deciderFlash, sizes: RuntimeSizes(contextSize: 20_000, parallelSlots: 1, batchSize: 20_000))
        edited.runtimeTuning = .manual
        try fixture.configStore.save(edited)
        fixture.runtime.launches[0].process.simulateCrash(status: 75)

        #expect(await eventually { fixture.runtime.launches.count == 2 })
        #expect(fixture.runtime.launches[1].config.runtimeSizes == edited.runtimeSizes)
        #expect(try fixture.configStore.loadOrCreate() == edited)
        #expect(fixture.supervisor.configNotice == nil)
        fixture.supervisor.stop()
    }

    @Test(arguments: [RuntimeTuning.manual, .automatic])
    func anEditIsLaunchedEvenIfTheFailedSizesWerePinnedOrAtTheFloor(tuning: RuntimeTuning) async throws {
        var initial = Self.catalogConfig(.deciderFlash, sizes: tuning == .manual ? Self.flashWide : Self.flashSmall)
        initial.runtimeTuning = tuning
        let fixture = makeFixture(config: initial, physicalMemory: 8 * ModelRelease.gibibyte)
        fixture.supervisor.start()
        var edited = initial
        edited.runtimeTuning = .manual
        edited.runtimeSizes = RuntimeSizes(contextSize: 8192, parallelSlots: 1, batchSize: 8192)
        try fixture.configStore.save(edited)
        fixture.runtime.launches[0].process.simulateCrash(status: InferenceExitStatus.startupOutOfMemory)
        #expect(await eventually { fixture.runtime.launches.count == 2 })
        #expect(fixture.runtime.launches.last?.config == edited)
        #expect(fixture.configStore.saveCount == 1)
        fixture.supervisor.stop()
    }

    @Test func anAutomaticSizeEditIsReevaluatedBeforeApplyingAnyFallback() async throws {
        let initial = Self.catalogConfig(.deciderFlash, sizes: Self.flashWide)
        let fixture = makeFixture(config: initial)
        fixture.supervisor.start()
        fixture.configStore.savedConfig = Self.catalogConfig(.deciderFlash, sizes: Self.flashMiddle)
        fixture.runtime.launches[0].process.simulateCrash(status: InferenceExitStatus.startupOutOfMemory)
        try #require(await eventually { fixture.runtime.launches.count == 2 })
        #expect(fixture.runtime.launches.last?.config == initial)
        #expect(try fixture.configStore.loadOrCreate() == initial)
        #expect(fixture.supervisor.configNotice == nil)
        fixture.supervisor.stop()
    }

    @Test func anUnwritableFallbackLeavesTheConfigIntactAndStops() async throws {
        let initial = Self.catalogConfig(.deciderFlash, sizes: Self.flashWide)
        let fixture = makeFixture(config: initial)
        fixture.configStore.setSaveError(CocoaError(.fileWriteNoPermission))
        fixture.supervisor.start()
        fixture.runtime.launches[0].process.simulateCrash(status: InferenceExitStatus.startupOutOfMemory)
        #expect(await eventually { if case .failed = fixture.supervisor.state { true } else { false } })
        #expect(fixture.supervisor.configError?.hasPrefix("Could not update config") == true)
        #expect(fixture.supervisor.configNotice == nil)
        #expect(fixture.runtime.launches.count == 1)
        #expect(try fixture.configStore.loadOrCreate() == initial)
    }

    @Test func aConfigEditBetweenTheOutOfMemoryCheckAndSaveWins() async throws {
        let initial = Self.catalogConfig(.deciderFlash, sizes: Self.flashWide)
        let fixture = makeFixture(config: initial)
        fixture.supervisor.start()
        var edited = initial
        edited.runtimeTuning = .manual
        edited.runtimeSizes = Self.flashSmall
        fixture.configStore.editAfterNextLoad(edited)
        fixture.runtime.launches[0].process.simulateCrash(status: InferenceExitStatus.startupOutOfMemory)
        #expect(await eventually { fixture.runtime.launches.count == 2 })
        #expect(fixture.runtime.launches.last?.config == edited)
        #expect(try fixture.configStore.loadOrCreate() == edited)
        #expect(fixture.configStore.saveCount == 0)
        #expect(fixture.supervisor.configNotice == nil)
        fixture.supervisor.stop()
    }

    @Test(arguments: [true, false])
    func changingTheProjectorOrCacheInvalidatesTheFailedLaunch(changeProjector: Bool) async throws {
        let initial = Self.catalogConfig(.deciderFlash, sizes: Self.flashWide)
        let fixture = makeFixture(config: initial)
        fixture.supervisor.start()
        var edited = initial
        if changeProjector {
            edited.mmprojPath = nil
        } else {
            edited.kvCacheType = .q8_0
        }
        try fixture.configStore.save(edited)
        fixture.runtime.launches[0].process.simulateCrash(status: InferenceExitStatus.startupOutOfMemory)
        #expect(await eventually { fixture.runtime.launches.count == 2 })
        #expect(fixture.runtime.launches.last?.config == edited)
        #expect(try fixture.configStore.loadOrCreate() == edited)
        #expect(fixture.supervisor.configNotice == nil)
        fixture.supervisor.stop()
    }

    @Test func aComputeFailureBeforeTheFirstHealthResponsePreservesSizes() async throws {
        let initial = Self.catalogConfig(.deciderFlash, sizes: Self.flashWide)
        let fixture = makeFixture(config: initial)
        fixture.supervisor.start()
        fixture.runtime.launches[0].process.simulateCrash(status: InferenceExitStatus.computeFailed)
        #expect(await eventually { fixture.runtime.launches.count == 2 })
        #expect(fixture.runtime.launches.last?.config == initial)
        #expect(try fixture.configStore.loadOrCreate() == initial)
        #expect(fixture.configStore.saveCount == 0)
        fixture.supervisor.stop()
    }

    @Test func anImmediateComputeCrashAfterEachReadyResponseExhaustsTheRestartBudget() async throws {
        let fixture = makeFixture(config: Self.catalogConfig(.deciderFlash, sizes: Self.flashWide))
        fixture.runtime.healthy = true
        fixture.supervisor.start()
        for launch in 1...(1 + ServerSupervisor.maxCrashRestarts) {
            try #require(await eventually { fixture.runtime.launches.count == launch && fixture.supervisor.state.isReady })
            fixture.runtime.launches[launch - 1].process.simulateCrash(status: 76)
        }
        #expect(await eventually { fixture.supervisor.state == .failed("Server stopped (exit 76) after 3 restarts, see log") })
        #expect(fixture.runtime.launches.count == 4)
        #expect(fixture.configStore.saveCount == 0)
        fixture.supervisor.stop()
    }

    @Test(arguments: [InferenceExitStatus.computeFailed, Int32(3)])
    func aStableComputeRunOrANormalReadyExitResetsTheRestartBudget(status: Int32) async throws {
        var policy = HealthPolicy.fast
        if status == InferenceExitStatus.computeFailed { policy.stableRuntimeInterval = .zero }
        let fixture = makeFixture(healthPolicy: policy)
        fixture.runtime.healthy = true
        fixture.supervisor.start()
        for launch in 1...(1 + ServerSupervisor.maxCrashRestarts) {
            try #require(await eventually { fixture.runtime.launches.count == launch && fixture.supervisor.state.isReady })
            fixture.runtime.launches[launch - 1].process.simulateCrash(status: status)
        }
        #expect(await eventually { fixture.runtime.launches.count == 5 && fixture.supervisor.state.isReady })
        fixture.supervisor.stop()
    }

    @Test func aDifferentModelInConfigJSONDoesNotInheritThePreviousMemoryLimit() async throws {
        var flash = Self.catalogConfig(.deciderFlash, sizes: Self.flashWide)
        flash.recordOutOfMemory()
        flash.runtimeSizes = Self.flashMiddle
        let model = Self.catalogConfig(.decider27BQ4, sizes: Self.flashMiddle)
        let encoded = try JSONEncoder().encode(flash)
        var edited = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        edited["modelPath"] = model.modelPath
        edited["mmprojPath"] = model.mmprojPath
        edited["modelAlias"] = model.modelAlias
        var decoded = try ServerConfig.decodeStored(from: JSONSerialization.data(withJSONObject: edited)).config
        #expect(decoded.failedRuntimeSizes == nil)
        let wide = RuntimeSizes(contextSize: 131_072, parallelSlots: 2, batchSize: 65_536)
        let memory = 128 * ModelRelease.gibibyte
        let automatic = makeFixture(config: decoded, physicalMemory: memory)
        #expect(automatic.supervisor.config.runtimeSizes == wide)
        decoded.runtimeTuning = .manual
        let manual = makeFixture(config: decoded, physicalMemory: memory)
        #expect(manual.supervisor.recommendedRuntime == wide)
        manual.supervisor.useRecommendedRuntime()
        await manual.supervisor.waitForPendingRestart()
        #expect(try manual.configStore.loadOrCreate().runtimeSizes == wide)
        manual.supervisor.stop()
    }

    @Test func aComputeFailureAfterTheServerWasReadyRestartsItWithTheSameSizes() async throws {
        let fixture = makeFixture(config: Self.catalogConfig(.deciderFlash, sizes: Self.flashWide), physicalMemory: 32 * ModelRelease.gibibyte)
        fixture.runtime.healthy = true
        fixture.supervisor.start()
        #expect(await eventually { fixture.supervisor.state.isReady })

        fixture.runtime.launches[0].process.simulateCrash(status: InferenceExitStatus.computeFailed)
        #expect(await eventually { fixture.runtime.launches.count == 2 && fixture.supervisor.state.isReady })
        #expect(fixture.runtime.launches[1].config.runtimeSizes == Self.flashWide)
        #expect(try fixture.configStore.loadOrCreate().failedRuntimeSizes == nil)
        fixture.supervisor.stop()
    }

    @Test func choosingAnotherModelForgetsTheSizesThatRanOutOfMemory() async throws {
        var config = Self.catalogConfig(.deciderFlash, sizes: Self.flashWide)
        config.recordOutOfMemory()
        config.runtimeSizes = Self.flashMiddle
        let fixture = makeFixture(config: config, physicalMemory: 128 * ModelRelease.gibibyte)
        fixture.supervisor.useModel(.decider27BQ4)
        await fixture.supervisor.waitForPendingRestart()
        #expect(try fixture.configStore.loadOrCreate().failedRuntimeSizes == nil)
        fixture.supervisor.stop()
    }

    @Test func theOldServerExitingAfterARestartDoesNotCountAsACrash() async {
        let fixture = makeFixture()
        fixture.runtime.healthy = true
        fixture.supervisor.start()
        #expect(await eventually { fixture.supervisor.state.isReady })

        fixture.supervisor.restart()
        await fixture.supervisor.waitForPendingRestart()

        #expect(await eventually { fixture.supervisor.state.isReady })
        #expect(fixture.runtime.launches.count == 2)
    }

    @Test func imageSupportComesFromTheRunningServerOrTheProjectorOnDisk() async {
        let ready = makeFixture()
        ready.runtime.healthy = true
        ready.supervisor.start()
        #expect(await eventually { ready.supervisor.state == .ready(images: true) })
        #expect(ready.supervisor.supportsImages)
        ready.supervisor.stop()
        #expect(ready.supervisor.supportsImages)

        let missingProjector = makeFixture(projectorPresent: false)
        #expect(!missingProjector.supervisor.supportsImages)

        let textOnly = makeFixture(config: ServerConfig(port: .default, modelPath: "/models/model.gguf", mmprojPath: nil))
        #expect(!textOnly.supervisor.supportsImages)
    }

    private static let impatient = HealthPolicy(
        firstInterval: .milliseconds(1),
        maxInterval: .milliseconds(4),
        slowLoadNotice: .milliseconds(30),
        noAnswerLimit: .milliseconds(30)
    )

    private static let sleepWatch = HealthPolicy(
        firstInterval: .milliseconds(1),
        maxInterval: .milliseconds(4),
        slowLoadNotice: .seconds(30),
        noAnswerLimit: .seconds(30),
        sleepCheckInterval: .milliseconds(5)
    )

    @Test func aReadyServerReportsWhenItSleepsAndWakes() async {
        let fixture = makeFixture(healthPolicy: Self.sleepWatch)
        fixture.runtime.health = .ready
        fixture.supervisor.start()
        #expect(await within { fixture.supervisor.state == .ready(images: true) })
        #expect(!fixture.supervisor.isAsleep)

        fixture.runtime.health = .asleep
        #expect(await within { fixture.supervisor.isAsleep })
        #expect(fixture.supervisor.state == .ready(images: true))

        fixture.runtime.health = .ready
        #expect(await within { !fixture.supervisor.isAsleep })

        fixture.runtime.health = .asleep
        #expect(await within { fixture.supervisor.isAsleep })
        fixture.supervisor.stop()
        #expect(!fixture.supervisor.isAsleep)
    }

    @Test func aServerThatStopsAnsweringAfterItWasReadyIsStoppedAndReported() async {
        let policy = HealthPolicy(
            firstInterval: .milliseconds(1),
            maxInterval: .milliseconds(4),
            slowLoadNotice: .seconds(30),
            noAnswerLimit: .milliseconds(40),
            sleepCheckInterval: .milliseconds(5)
        )
        let fixture = makeFixture(healthPolicy: policy)
        fixture.runtime.health = .ready
        fixture.supervisor.start()
        #expect(await within { fixture.supervisor.state == .ready(images: true) })

        fixture.runtime.health = .unreachable
        #expect(await within { if case .failed = fixture.supervisor.state { true } else { false } })
        guard case .failed(let reason) = fixture.supervisor.state else { return }
        #expect(reason.contains("did not answer on port \(ServerPort.default)"))
        #expect(await within { fixture.runtime.launches.first?.process.asyncStopCount == 1 })
    }

    @Test func aBriefMissWhileReadyIsNotTreatedAsAHang() async throws {
        let fixture = makeFixture(healthPolicy: Self.sleepWatch)
        fixture.runtime.health = .ready
        fixture.supervisor.start()
        #expect(await within { fixture.supervisor.state == .ready(images: true) })
        fixture.runtime.health = .unreachable
        try await Task.sleep(for: .milliseconds(30))
        fixture.runtime.health = .asleep
        #expect(await within { fixture.supervisor.isAsleep })
        #expect(fixture.supervisor.state == .ready(images: true))
    }

    @Test func withIdleSleepOffTheSupervisorStopsCheckingOnceReady() async throws {
        let config = ServerConfig(port: .default, modelPath: "/models/model.gguf", mmprojPath: "/models/mmproj.gguf", idleSleepMinutes: 0)
        let fixture = makeFixture(config: config, healthPolicy: Self.sleepWatch)
        fixture.runtime.health = .ready
        fixture.supervisor.start()
        #expect(await within { fixture.supervisor.state == .ready(images: true) })
        fixture.runtime.health = .asleep
        try await Task.sleep(for: .milliseconds(60))
        #expect(!fixture.supervisor.isAsleep)
    }

    @Test func changingIdleSleepSavesItAndRestarts() async {
        let fixture = makeFixture()
        fixture.runtime.health = .ready
        fixture.supervisor.start()
        #expect(await within { fixture.supervisor.state == .ready(images: true) })
        fixture.supervisor.idleSleepMinutes = 30
        #expect(fixture.supervisor.config.idleSleepMinutes == 30)
        #expect(await within { fixture.runtime.launches.count == 2 })
    }

    @Test func aServerThatNeverAnswersIsStoppedAndReported() async throws {
        let fixture = makeFixture(healthPolicy: Self.impatient)
        fixture.runtime.health = .unreachable
        fixture.supervisor.start()

        #expect(await within { if case .failed = fixture.supervisor.state { true } else { false } })
        guard case .failed(let reason) = fixture.supervisor.state else { return }
        #expect(reason.contains("did not answer on port \(ServerPort.default)"))
        let process = try #require(fixture.runtime.launches.first?.process)
        #expect(await within { process.asyncStopCount == 1 })

        fixture.runtime.health = .ready
        fixture.supervisor.start()
        #expect(await within { fixture.supervisor.state == .ready(images: true) })
        #expect(fixture.runtime.launches.count == 2)
    }

    @Test func aServerAnsweringWithAnErrorIsStoppedWithThatReply() async {
        let fixture = makeFixture(healthPolicy: Self.impatient)
        fixture.runtime.health = .unexpected("HTTP 500")
        fixture.supervisor.start()

        #expect(await within { if case .failed = fixture.supervisor.state { true } else { false } })
        guard case .failed(let reason) = fixture.supervisor.state else { return }
        #expect(reason.contains("HTTP 500"))
    }

    @Test func aSlowLoadKeepsWaitingAndSaysSo() async throws {
        let fixture = makeFixture(healthPolicy: Self.impatient)
        fixture.runtime.health = .loading
        fixture.supervisor.start()

        #expect(await within { fixture.supervisor.loadingNotice != nil })
        try await Task.sleep(for: .milliseconds(100))
        #expect(fixture.supervisor.state == .loading)
        #expect(fixture.runtime.launches.first?.process.asyncStopCount == 0)

        fixture.runtime.health = .ready
        #expect(await within { fixture.supervisor.state == .ready(images: true) })
        #expect(fixture.supervisor.loadingNotice == nil)
    }

    @Test func pollingBacksOffToTheCap() {
        let policy = HealthPolicy.standard
        var interval = policy.firstInterval
        var seen: [Duration] = []
        for _ in 0..<6 {
            seen.append(interval)
            interval = policy.interval(after: interval)
        }
        #expect(seen == [.milliseconds(250), .milliseconds(500), .seconds(1), .seconds(2), .seconds(2), .seconds(2)])
    }

    @Test func restartingWhileAnAbandonedServerStopsRelaunchesOnceItHasStopped() async throws {
        let fixture = makeFixture(healthPolicy: Self.impatient)
        let slowStop = AsyncGate()
        fixture.runtime.stopGate = slowStop
        fixture.runtime.health = .unreachable
        fixture.supervisor.start()
        #expect(await within { if case .failed = fixture.supervisor.state { true } else { false } })

        fixture.runtime.health = .ready
        fixture.supervisor.restart()
        fixture.supervisor.restart()
        #expect(fixture.supervisor.state == .loading)
        #expect(fixture.runtime.launches.count == 1)

        await slowStop.open()
        await fixture.supervisor.waitForPendingRestart()
        #expect(fixture.runtime.launches.count == 2)
        #expect(await within { fixture.supervisor.state == .ready(images: true) })
    }

    @Test func startWhileAnAbandonedServerStopsWaitsForItToStop() async throws {
        let fixture = makeFixture(healthPolicy: Self.impatient)
        let slowStop = AsyncGate()
        fixture.runtime.stopGate = slowStop
        fixture.runtime.health = .unreachable
        fixture.supervisor.start()
        #expect(await within { if case .failed = fixture.supervisor.state { true } else { false } })

        fixture.runtime.health = .ready
        fixture.supervisor.start()
        fixture.supervisor.start()
        #expect(fixture.supervisor.state == .loading)
        #expect(fixture.runtime.launches.count == 1)

        await slowStop.open()
        await fixture.supervisor.waitForPendingRestart()
        #expect(fixture.runtime.launches.count == 2)
        #expect(await within { fixture.supervisor.state == .ready(images: true) })
    }

    @Test func stopWhileAnAbandonedServerStopsDoesNotRelaunch() async throws {
        let fixture = makeFixture(healthPolicy: Self.impatient)
        let slowStop = AsyncGate()
        fixture.runtime.stopGate = slowStop
        fixture.runtime.health = .unreachable
        fixture.supervisor.start()
        #expect(await within { if case .failed = fixture.supervisor.state { true } else { false } })

        fixture.supervisor.start()
        fixture.supervisor.stop()
        await slowStop.open()
        await fixture.supervisor.waitForPendingRestart()

        #expect(fixture.supervisor.state == .stopped)
        #expect(fixture.runtime.launches.count == 1)
    }

    @Test func startWhileAStopQueueIsStillReclaimingWaitsForItInsteadOfLaunching() async throws {
        let fixture = makeFixture(healthPolicy: Self.impatient)
        fixture.runtime.health = .unreachable
        fixture.supervisor.start()
        let otherPort = try #require(ServerPort(rawValue: 9100))
        fixture.runtime.leftoverServerPorts = [otherPort]
        let reclaiming = AsyncGate()
        fixture.runtime.reclaimGate = reclaiming
        #expect(await within { if case .failed = fixture.supervisor.state { true } else { false } })
        #expect(await within { !fixture.runtime.hasLeftoverServer() })

        fixture.runtime.health = .ready
        fixture.supervisor.start()
        #expect(fixture.runtime.launches.count == 1)
        #expect(fixture.supervisor.state == .loading)

        await reclaiming.open()
        await fixture.supervisor.waitForPendingRestart()
        #expect(fixture.runtime.launches.count == 2)
        #expect(await within { fixture.supervisor.state == .ready(images: true) })
    }
}

@MainActor
func within(_ limit: Duration = .seconds(60), _ condition: () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + limit
    while !condition(), ContinuousClock.now < deadline {
        try? await Task.sleep(for: .milliseconds(2))
    }
    return condition()
}
