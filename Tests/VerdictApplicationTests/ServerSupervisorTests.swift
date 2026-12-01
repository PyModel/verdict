import Foundation
import Testing
import VerdictDomain
@testable import VerdictApplication

@MainActor
struct ServerSupervisorTests {
    private func makeFixture(
        config: ServerConfig? = nil,
        executableAvailable: Bool = true,
        modelPresent: Bool = true,
        physicalMemory: UInt64 = 64 * ModelRelease.gibibyte
    ) -> (ServerSupervisor, InMemoryConfigStore, InMemorySecretStore, FakeInferenceRuntime, InMemoryModelStorage) {
        let initial = config ?? ServerConfig(port: .default, modelPath: "/models/model.gguf", mmprojPath: "/models/mmproj.gguf")
        let configStore = InMemoryConfigStore(initial: initial)
        let secretStore = InMemorySecretStore()
        let runtime = FakeInferenceRuntime()
        runtime.isExecutableAvailable = executableAvailable
        let storage = InMemoryModelStorage()
        if modelPresent {
            storage.setFile(atPath: initial.modelPath, size: 1024)
        }
        let system = FakeSystemEnvironment(physicalMemoryBytes: physicalMemory)
        let supervisor = ServerSupervisor(
            configStore: configStore,
            secretStore: secretStore,
            runtime: runtime,
            modelStorage: storage,
            system: system,
            stopGracePeriod: .milliseconds(50),
            crashRestartDelay: .milliseconds(5),
            healthPollInterval: .milliseconds(5),
            healthPollAttempts: 20
        )
        return (supervisor, configStore, secretStore, runtime, storage)
    }

    @Test func changingThePortKeepsExternalEditsToConfigStore() async throws {
        let (supervisor, configStore, _, _, _) = makeFixture()
        var edited = try configStore.loadOrCreate()
        edited.contextSize = 4096
        try configStore.save(edited)

        let port = try #require(ServerPort(rawValue: 9200))
        supervisor.port = port
        await supervisor.waitForPendingRestart()

        let saved = try configStore.loadOrCreate()
        #expect(saved.port == port)
        #expect(saved.contextSize == 4096)
        #expect(supervisor.config == saved)
    }

    @Test func unreadableConfigStoreFailsWithoutOverwriting() throws {
        let (supervisor, configStore, _, _, _) = makeFixture()
        configStore.setLoadError(CocoaError(.fileReadCorruptFile))

        supervisor.port = try #require(ServerPort(rawValue: 9200))

        #expect(configStore.saveCount == 0)
        guard case .failed = supervisor.state else {
            Issue.record("expected failed state, got \(supervisor.state)")
            return
        }
    }

    @Test func missingExecutableAndMissingModelAndBusyPortAreRejected() {
        let (noBin, _, _, _, _) = makeFixture(executableAvailable: false)
        noBin.start()
        #expect(noBin.state == .failed("llama-server is missing from the app bundle"))

        let (noModel, _, _, _, _) = makeFixture(modelPresent: false)
        noModel.start()
        #expect(noModel.state == .failed("Model not found"))

        let (busy, _, _, runtime, _) = makeFixture()
        runtime.busyPorts = [.default]
        busy.start()
        #expect(busy.state == .failed("Port 8012 is in use"))
    }

    @Test func validatePortInputChecksFormatAndActiveListeners() throws {
        let (supervisor, _, _, runtime, _) = makeFixture()
        let busyPort = try #require(ServerPort(rawValue: 9000))
        let freePort = try #require(ServerPort(rawValue: 9001))
        runtime.busyPorts = [busyPort]
        #expect(supervisor.validatePortInput("8012") == .valid(.default))
        #expect(supervisor.validatePortInput("9001") == .valid(freePort))
        guard case .invalid(let message) = supervisor.validatePortInput("9000") else {
            Issue.record("expected busy port rejection")
            return
        }
        #expect(message.contains("9000"))
    }

    @Test func networkAPIKeyIsCreatedBeforeLaunchAndPasswordIsRequired() throws {
        var config = ServerConfig(port: .default, modelPath: "/models/model.gguf", mmprojPath: nil, shareOnNetwork: true, networkAuth: .apiKey)
        let (supervisor, _, secretStore, runtime, _) = makeFixture(config: config)
        supervisor.start()
        #expect(try supervisor.readAPIKey().hasPrefix("vk_"))
        #expect(runtime.launches.first?.secretFile == secretStore.apiKeyURL)

        config.networkAuth = .password
        let (pwSupervisor, _, _, pwRuntime, _) = makeFixture(config: config)
        pwSupervisor.start()
        #expect(pwSupervisor.state == .failed("Set a network password, or turn off network access"))
        #expect(pwRuntime.launches.isEmpty)
    }

    @Test func switchingTo27BWithRuntimeDefaultsTunesContextAndKVCache() async throws {
        let (supervisor, configStore, _, _, _) = makeFixture(physicalMemory: 32 * ModelRelease.gibibyte)
        supervisor.useModel(.decider27BQ4, applyRuntimeDefaults: true)
        await supervisor.waitForPendingRestart()

        let saved = try configStore.loadOrCreate()
        #expect(saved.modelAlias == "pplx-decider-v1.3")
        #expect(saved.contextSize == 16_384)
        #expect(saved.parallelSlots == 1)
        #expect(saved.batchSize == 16_384)
        #expect(saved.kvCacheType == .q8_0)

        supervisor.kvCacheType = .f16
        await supervisor.waitForPendingRestart()
        #expect(try configStore.loadOrCreate().kvCacheType == nil)
    }

    @Test func useLocalModelAttachesSiblingProjectorAndInfersAlias() async throws {
        let (supervisor, configStore, _, _, storage) = makeFixture()
        let modelURL = URL(filePath: "/custom/pplx-decider-v1.3-Q4_K_M.gguf")
        let projectorURL = URL(filePath: "/custom/mmproj-pplx-decider-v1.3-BF16.gguf")
        storage.setSiblingProjector(projectorURL, for: modelURL)

        supervisor.useLocalModel(at: modelURL)
        await supervisor.waitForPendingRestart()

        let saved = try configStore.loadOrCreate()
        #expect(saved.modelPath == modelURL.path(percentEncoded: false))
        #expect(saved.mmprojPath == projectorURL.path(percentEncoded: false))
        #expect(saved.modelAlias == "pplx-decider-v1.3")
    }

    @Test func restartReturnsImmediatelyWhileStubbornProcessStopsAndStopCancelsIt() async throws {
        let (supervisor, _, _, runtime, _) = makeFixture()
        runtime.stopDelay = .milliseconds(80)
        supervisor.start()
        #expect(runtime.launches.count == 1)

        let started = ContinuousClock.now
        supervisor.restart()
        #expect(ContinuousClock.now - started < .milliseconds(40))
        await supervisor.waitForPendingRestart()
        #expect(runtime.launches.count == 2)
        #expect(runtime.launches[0].process.asyncStopCount == 1)

        supervisor.restart()
        try await Task.sleep(for: .milliseconds(10))
        supervisor.stop()
        await supervisor.waitForPendingRestart()
        #expect(runtime.launches.count == 2)
        #expect(runtime.launches[1].process.syncStopCount == 1)
        #expect(supervisor.state == .stopped)
    }

    @Test func healthyServerTransitionsToReadyAndCrashingServerStopsAfterThreeRestarts() async throws {
        let (readySupervisor, _, _, readyRuntime, _) = makeFixture()
        readyRuntime.healthy = true
        readySupervisor.start()
        for _ in 0..<40 where !readySupervisor.state.isReady {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(readySupervisor.state == .ready(images: true))
        #expect(readySupervisor.supportsImages)
        readySupervisor.stop()
        #expect(readySupervisor.supportsImages)

        let textOnlyConfig = ServerConfig(port: .default, modelPath: "/models/model.gguf", mmprojPath: nil)
        let (textOnlySupervisor, _, _, _, _) = makeFixture(config: textOnlyConfig)
        #expect(!textOnlySupervisor.supportsImages)

        let (crashSupervisor, _, _, crashRuntime, _) = makeFixture()
        crashRuntime.autoCrashStatus = 3
        crashSupervisor.start()
        let expected = ServerState.failed("Server stopped (exit 3) after 3 restarts, see log")
        for _ in 0..<200 where crashSupervisor.state != expected {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(crashSupervisor.state == expected)
        #expect(crashRuntime.launches.count == 1 + ServerSupervisor.maxCrashRestarts)
    }
}
