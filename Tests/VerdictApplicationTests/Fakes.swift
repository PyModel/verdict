import Foundation
import os
import VerdictDomain
@testable import VerdictApplication

final class FakeSystemEnvironment: SystemEnvironment, @unchecked Sendable {
    var physicalMemoryBytes: UInt64
    var hostName: String
    var operatingSystemVersionString: String

    init(
        physicalMemoryBytes: UInt64 = 64 * ModelRelease.gibibyte,
        hostName: String = "mac.local",
        operatingSystemVersionString: String = "Version 15.0"
    ) {
        self.physicalMemoryBytes = physicalMemoryBytes
        self.hostName = hostName
        self.operatingSystemVersionString = operatingSystemVersionString
    }
}

final class InMemoryConfigStore: ServerConfigStore, @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<State>(initialState: State())

    private struct State {
        var config: ServerConfig?
        var loadError: (any Error)?
        var saveError: (any Error)?
        var saveCount = 0
        var repairs: [String] = []
    }

    init(initial: ServerConfig? = nil) {
        lock.withLock { $0.config = initial }
    }

    var savedConfig: ServerConfig? {
        get { lock.withLock { $0.config } }
        set { lock.withLock { $0.config = newValue } }
    }

    var saveCount: Int {
        lock.withLock { $0.saveCount }
    }

    func setLoadError(_ error: (any Error)?) {
        lock.withLock { $0.loadError = error }
    }

    func setRepairs(_ repairs: [String]) {
        lock.withLock { $0.repairs = repairs }
    }

    func setSaveError(_ error: (any Error)?) {
        lock.withLock { $0.saveError = error }
    }

    func load() throws -> StoredServerConfig {
        try lock.withLock { state in
            if let error = state.loadError { throw error }
            if let config = state.config { return StoredServerConfig(config: config, repairs: state.repairs) }
            let created = ServerConfig.defaultConfig(modelsRoot: URL(filePath: "/models"), physicalMemory: 64 * ModelRelease.gibibyte)
            state.config = created
            return StoredServerConfig(config: created)
        }
    }

    func loadOrCreate() throws -> ServerConfig {
        try load().config
    }

    func save(_ config: ServerConfig) throws {
        try lock.withLock { state in
            if let error = state.saveError { throw error }
            state.config = config
            state.saveCount += 1
        }
    }
}

final class InMemorySecretStore: NetworkSecretStore, @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<State>(initialState: State())

    private struct State {
        var apiKey: NetworkSecret?
        var password: NetworkSecret?
        var readError: NetworkSecretError?
    }

    let apiKeyURL = URL(filePath: "/secrets/api-key")
    let passwordURL = URL(filePath: "/secrets/network-password")

    func setReadError(_ error: NetworkSecretError?) {
        lock.withLock { $0.readError = error }
    }

    func prepareLaunchSecret(_ kind: NetworkSecretKind) throws -> URL {
        try lock.withLock { state in
            if let error = state.readError { throw error }
            switch kind {
            case .apiKey:
                if state.apiKey == nil {
                    state.apiKey = NetworkSecret("vk_testkey000000000000000000000000000000000000000000000000000000")
                }
                return apiKeyURL
            case .password:
                guard state.password != nil else { throw NetworkSecretError.passwordNotSet }
                return passwordURL
            }
        }
    }

    func readSecret(_ kind: NetworkSecretKind) throws -> NetworkSecret {
        try lock.withLock { state in
            if let error = state.readError { throw error }
            switch kind {
            case .apiKey:
                guard let key = state.apiKey else { throw NetworkSecretError.missing }
                return key
            case .password:
                guard let password = state.password else { throw NetworkSecretError.passwordNotSet }
                return password
            }
        }
    }

    func hasPassword() -> Bool {
        lock.withLock { $0.password != nil }
    }

    func savePassword(_ password: NetworkPassword) throws {
        lock.withLock { $0.password = NetworkSecret(password.rawValue) }
    }
}

actor AsyncGate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func open() {
        guard !isOpen else { return }
        isOpen = true
        let pending = waiters
        waiters.removeAll()
        for waiter in pending {
            waiter.resume()
        }
    }

    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }
}

@MainActor
func eventually(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<20_000 where !condition() {
        await Task.yield()
    }
    return condition()
}

final class FakeManagedProcess: ManagedProcess, @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<State>(initialState: State())
    private let stopGate: AsyncGate?
    private let onExit: @Sendable (Int32) -> Void

    private struct State {
        var memoryBytes: UInt64?
        var syncStopCount = 0
        var asyncStopCount = 0
        var exited = false
    }

    init(memoryBytes: UInt64? = 4_000_000_000, stopGate: AsyncGate?, onExit: @escaping @Sendable (Int32) -> Void) {
        self.stopGate = stopGate
        self.onExit = onExit
        lock.withLock { $0.memoryBytes = memoryBytes }
    }

    var memoryBytes: UInt64? {
        lock.withLock { $0.exited ? nil : $0.memoryBytes }
    }

    var syncStopCount: Int { lock.withLock { $0.syncStopCount } }
    var asyncStopCount: Int { lock.withLock { $0.asyncStopCount } }
    var hasExited: Bool { lock.withLock { $0.exited } }

    func stopSynchronously(gracePeriod: Duration) {
        lock.withLock { $0.syncStopCount += 1 }
        exit(status: 15)
    }

    func stop(gracePeriod: Duration) async {
        await stopGate?.wait()
        guard !Task.isCancelled else { return }
        lock.withLock { $0.asyncStopCount += 1 }
        exit(status: 15)
    }

    func simulateCrash(status: Int32 = 3) {
        exit(status: status)
    }

    private func exit(status: Int32) {
        let shouldFire = lock.withLock { state -> Bool in
            guard !state.exited else { return false }
            state.exited = true
            return true
        }
        if shouldFire {
            onExit(status)
        }
    }
}

final class FakeInferenceRuntime: InferenceRuntime, @unchecked Sendable {
    struct LaunchRecord: Sendable {
        let config: ServerConfig
        let secretFile: URL?
        let process: FakeManagedProcess
    }

    private let lock = OSAllocatedUnfairLock<State>(initialState: State())

    private struct State {
        var launchError: InferenceLaunchError?
        var busyPorts: Set<ServerPort> = []
        var leftoverServerPorts: Set<ServerPort> = []
        var health = ServerHealth.loading
        var healthCheckGate: AsyncGate?
        var stopGate: AsyncGate?
        var reclaimGate: AsyncGate?
        var crashOnLaunch: Int32?
        var launches: [LaunchRecord] = []
    }

    var reclaimGate: AsyncGate? {
        get { lock.withLock { $0.reclaimGate } }
        set { lock.withLock { $0.reclaimGate = newValue } }
    }

    var launchError: InferenceLaunchError? {
        get { lock.withLock { $0.launchError } }
        set { lock.withLock { $0.launchError = newValue } }
    }

    var healthy: Bool {
        get { health == .ready }
        set { health = newValue ? .ready : .loading }
    }

    var health: ServerHealth {
        get { lock.withLock { $0.health } }
        set { lock.withLock { $0.health = newValue } }
    }

    var healthCheckGate: AsyncGate? {
        get { lock.withLock { $0.healthCheckGate } }
        set { lock.withLock { $0.healthCheckGate = newValue } }
    }

    var busyPorts: Set<ServerPort> {
        get { lock.withLock { $0.busyPorts } }
        set { lock.withLock { $0.busyPorts = newValue } }
    }

    var leftoverServerPorts: Set<ServerPort> {
        get { lock.withLock { $0.leftoverServerPorts } }
        set { lock.withLock { $0.leftoverServerPorts = newValue } }
    }

    var stopGate: AsyncGate? {
        get { lock.withLock { $0.stopGate } }
        set { lock.withLock { $0.stopGate = newValue } }
    }

    var crashOnLaunch: Int32? {
        get { lock.withLock { $0.crashOnLaunch } }
        set { lock.withLock { $0.crashOnLaunch = newValue } }
    }

    var launches: [LaunchRecord] {
        lock.withLock { $0.launches }
    }

    func hasListener(onLoopbackPort port: ServerPort) -> Bool {
        lock.withLock { $0.busyPorts.contains(port) || $0.leftoverServerPorts.contains(port) }
    }

    func hasLeftoverServer() -> Bool {
        lock.withLock { !$0.leftoverServerPorts.isEmpty }
    }

    func reclaimLeftoverServer(gracePeriod: Duration) async {
        let gate = lock.withLock { state in
            state.leftoverServerPorts = []
            return state.reclaimGate
        }
        await gate?.wait()
    }

    func start(
        config: ServerConfig,
        secretFile: URL?,
        stopGracePeriod: Duration,
        onExit: @escaping @Sendable (Int32) -> Void
    ) throws -> ServerLaunchResult {
        let (stopGate, crashStatus) = try lock.withLock { state -> (AsyncGate?, Int32?) in
            if let error = state.launchError { throw error }
            if state.leftoverServerPorts.contains(config.port) { throw InferenceLaunchError.portInUse(config.port) }
            if state.busyPorts.contains(config.port) { throw InferenceLaunchError.portInUse(config.port) }
            if config.networkBinding.secretKind != nil, secretFile == nil { throw InferenceLaunchError.missingNetworkSecret }
            return (state.stopGate, state.crashOnLaunch)
        }
        let process = FakeManagedProcess(stopGate: stopGate, onExit: onExit)
        lock.withLock {
            $0.launches.append(LaunchRecord(config: config, secretFile: secretFile, process: process))
        }
        if let crashStatus {
            Task { process.simulateCrash(status: crashStatus) }
        }
        return ServerLaunchResult(process: process, imagesEnabled: config.mmprojPath != nil)
    }

    func health(at url: URL) async -> ServerHealth {
        await healthCheckGate?.wait()
        return health
    }
}

final class InMemoryModelStorage: ModelStorage, @unchecked Sendable {
    let root: URL
    private let lock = OSAllocatedUnfairLock<State>(initialState: State())

    private struct State {
        var existingPaths: [String: Int64] = [:]
        var siblingProjectors: [URL: URL] = [:]
        var freeSpaceError: (any Error)?
        var installError: (any Error)?
        var installGate: AsyncGate?
        var installedFiles: [String] = []
        var verified: Set<String> = []
        var verifyError: (any Error)?
        var verifyGate: AsyncGate?
        var verifiedFiles: [String] = []
    }

    init(root: URL = URL(filePath: "/models")) {
        self.root = root
    }

    func markPresent(_ release: ModelRelease) {
        lock.withLock { state in
            for file in release.files {
                let path = release.location(of: file, in: root).path(percentEncoded: false)
                state.existingPaths[path] = file.size
            }
        }
    }

    func setFile(atPath path: String, size: Int64) {
        lock.withLock { $0.existingPaths[path] = size }
    }

    func setSiblingProjector(_ projector: URL, for model: URL) {
        lock.withLock { $0.siblingProjectors[model] = projector }
    }

    func setFreeSpaceError(_ error: (any Error)?) {
        lock.withLock { $0.freeSpaceError = error }
    }

    func setInstallError(_ error: (any Error)?) {
        lock.withLock { $0.installError = error }
    }

    var installedFiles: [String] {
        lock.withLock { $0.installedFiles }
    }

    var verifiedFiles: [String] {
        lock.withLock { $0.verifiedFiles }
    }

    func setVerifyError(_ error: (any Error)?) {
        lock.withLock { $0.verifyError = error }
    }

    func isVerified(_ file: ModelFile, of release: ModelRelease) -> Bool {
        lock.withLock { $0.verified.contains(release.location(of: file, in: root).path(percentEncoded: false)) }
    }

    func setVerifyGate(_ gate: AsyncGate?) {
        lock.withLock { $0.verifyGate = gate }
    }

    func verifyInstalledFile(_ file: ModelFile, of release: ModelRelease) async throws {
        await lock.withLock { $0.verifyGate }?.wait()
        try lock.withLock { state in
            if let error = state.verifyError { throw error }
            state.verified.insert(release.location(of: file, in: root).path(percentEncoded: false))
            state.verifiedFiles.append(file.name)
        }
    }

    func fileExists(atPath path: String) -> Bool {
        lock.withLock { $0.existingPaths[path] != nil }
    }

    func fileSize(atPath path: String) -> Int64? {
        lock.withLock { $0.existingPaths[path] }
    }

    func hasExpectedSize(for file: ModelFile, of release: ModelRelease) -> Bool {
        let path = release.location(of: file, in: root).path(percentEncoded: false)
        return lock.withLock { $0.existingPaths[path] == file.size }
    }

    func hasExpectedSizes(for release: ModelRelease) -> Bool {
        release.files.allSatisfy { hasExpectedSize(for: $0, of: release) }
    }

    func matches(_ release: ModelRelease, config: ServerConfig) -> Bool {
        config.modelPath == release.location(of: release.model, in: root).path(percentEncoded: false)
    }

    func siblingProjector(nextTo modelURL: URL) throws -> URL? {
        lock.withLock { $0.siblingProjectors[modelURL] }
    }

    func prepareFolder(for release: ModelRelease) throws -> URL {
        release.folder(in: root)
    }

    func requireFreeSpace(_ bytes: Int64, for release: ModelRelease) throws {
        if let error = lock.withLock({ $0.freeSpaceError }) {
            throw error
        }
    }

    func setInstallGate(_ gate: AsyncGate?) {
        lock.withLock { $0.installGate = gate }
    }

    func installVerifiedFile(from temporaryURL: URL, file: ModelFile, of release: ModelRelease) async throws {
        await lock.withLock { $0.installGate }?.wait()
        try lock.withLock { state in
            if let error = state.installError { throw error }
            let path = release.location(of: file, in: root).path(percentEncoded: false)
            state.existingPaths[path] = file.size
            state.verified.insert(path)
            state.installedFiles.append(file.name)
        }
    }
}

final class FakeArtifactTransfer: ArtifactTransfer, @unchecked Sendable {
    struct Request: Sendable {
        let url: URL
        let token: HuggingFaceToken?
    }

    private let lock = OSAllocatedUnfairLock<State>(initialState: State())

    private struct State {
        var requests: [Request] = []
        var gate: AsyncGate?
        var error: (any Error)?
        var lateProgress: [@Sendable () -> Void] = []
    }

    var requests: [Request] { lock.withLock { $0.requests } }

    func setGate(_ gate: AsyncGate?) {
        lock.withLock { $0.gate = gate }
    }

    func setError(_ error: (any Error)?) {
        lock.withLock { $0.error = error }
    }

    func deliverLateProgress() {
        let pending = lock.withLock { state in
            defer { state.lateProgress.removeAll() }
            return state.lateProgress
        }
        for report in pending { report() }
    }

    func download(from url: URL, token: HuggingFaceToken?, onProgress: @escaping @Sendable (Int64) -> Void) async throws -> URL {
        let (gate, error) = lock.withLock { state -> (AsyncGate?, (any Error)?) in
            state.requests.append(Request(url: url, token: token))
            state.lateProgress.append { onProgress(1) }
            return (state.gate, state.error)
        }
        onProgress(50)
        onProgress(100)
        await gate?.wait()
        try Task.checkCancellation()
        if let error { throw error }
        return URL(filePath: "/tmp/fake-\(url.lastPathComponent)")
    }
}

final class InMemoryTokenStore: TokenStore, @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<HuggingFaceToken?>(initialState: nil)

    init(initial: HuggingFaceToken? = nil) {
        lock.withLock { $0 = initial }
    }

    func exists() throws -> Bool {
        lock.withLock { $0 != nil }
    }

    func load() throws -> HuggingFaceToken? {
        lock.withLock { $0 }
    }

    func save(_ token: HuggingFaceToken) throws {
        lock.withLock { $0 = token }
    }

    func delete() throws {
        lock.withLock { $0 = nil }
    }
}

final class InMemoryPreferencesStore: PreferencesStore, @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<State>(initialState: State())

    private struct State {
        var bools: [String: Bool] = [:]
        var dates: [String: Date] = [:]
        var strings: [String: String] = [:]
    }

    func bool(forKey key: String) -> Bool {
        lock.withLock { $0.bools[key] ?? false }
    }

    func set(_ value: Bool, forKey key: String) {
        lock.withLock { $0.bools[key] = value }
    }

    func date(forKey key: String) -> Date? {
        lock.withLock { $0.dates[key] }
    }

    func set(_ value: Date?, forKey key: String) {
        lock.withLock { $0.dates[key] = value }
    }

    func string(forKey key: String) -> String? {
        lock.withLock { $0.strings[key] }
    }

    func set(_ value: String?, forKey key: String) {
        lock.withLock { $0.strings[key] = value }
    }
}

final class FakeUsageStore: UsageStore, @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<State>(initialState: State())

    private struct State {
        var stored: UsageReport?
        var importReports: [URL: UsageReport] = [:]
        var importedURLs: [URL] = []
        var loadError: (any Error)?
    }

    var hasStoredReport: Bool { lock.withLock { $0.stored != nil } }
    var importedURLs: [URL] { lock.withLock { $0.importedURLs } }

    func setStored(_ report: UsageReport?) {
        lock.withLock { $0.stored = report }
    }

    func setLoadError(_ error: (any Error)?) {
        lock.withLock { $0.loadError = error }
    }

    func registerImport(_ report: UsageReport, for url: URL) {
        lock.withLock { $0.importReports[url] = report }
    }

    func load() throws -> UsageReport {
        try lock.withLock { state in
            if let error = state.loadError { throw error }
            guard let stored = state.stored else { throw UsageReportError.unreadable }
            return stored
        }
    }

    func importFile(from source: URL) throws -> UsageReport {
        try lock.withLock { state in
            state.importedURLs.append(source)
            guard let report = state.importReports[source] else { throw UsageReportError.unreadable }
            state.stored = report
            return report
        }
    }
}

final class FakeLogReader: LogReader, @unchecked Sendable {
    let displayPath = "/fake/server.log"
    let byteLimit = 256_000
    private let lock = OSAllocatedUnfairLock<State>(initialState: State())

    private struct State {
        var stamp = LogStamp(fileNumber: 1, size: 10, modified: nil)
        var lines: [LogLine] = []
        var error: (any Error)?
        var readCount = 0
    }

    var readCount: Int { lock.withLock { $0.readCount } }

    func set(lines: [LogLine], size: UInt64) {
        lock.withLock { state in
            state.lines = lines
            state.stamp = LogStamp(fileNumber: 1, size: size, modified: nil)
            state.error = nil
        }
    }

    func setError(_ error: (any Error)?) {
        lock.withLock { $0.error = error }
    }

    func setLinesKeepingStamp(_ lines: [LogLine]) {
        lock.withLock { $0.lines = lines }
    }

    func readLinesIfChanged(since previous: LogStamp?) throws -> LogReadResult? {
        try lock.withLock { state in
            state.readCount += 1
            if let error = state.error { throw error }
            guard state.stamp != previous else { return nil }
            return LogReadResult(stamp: state.stamp, lines: state.lines)
        }
    }
}

final class FakeCrashReportStore: CrashReportStore, @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<[CrashReport]>(initialState: [])

    init(reports: [CrashReport] = []) {
        lock.withLock { $0 = reports }
    }

    func findReports(after cutoff: Date?) throws -> [CrashReport] {
        lock.withLock { reports in
            reports.filter { report in
                guard let cutoff else { return true }
                return report.modified > cutoff
            }
            .sorted { $0.modified > $1.modified }
        }
    }
}

final class FakeCrashTelemetryGateway: CrashTelemetryGateway, @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<State>(initialState: State())

    private struct State {
        var sent: [CrashReport] = []
        var failingFileNames: Set<String> = []
        var issueURL: URL?
    }

    var sent: [CrashReport] { lock.withLock { $0.sent } }

    func fail(forFileName name: String) {
        lock.withLock { _ = $0.failingFileNames.insert(name) }
    }

    func setIssueURL(_ url: URL?) {
        lock.withLock { $0.issueURL = url }
    }

    func send(_ report: CrashReport) async throws -> URL? {
        try lock.withLock { state in
            if state.failingFileNames.contains(report.fileName) {
                throw CrashTelemetryError.rejected(503)
            }
            state.sent.append(report)
            return state.issueURL
        }
    }
}

final class FakeDecisionsTransport: DecisionsTransport, @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<State>(initialState: State())

    private struct State {
        var endpoints: [DecisionEndpoint] = []
        var response: DecisionResponse?
    }

    init(response: DecisionResponse) {
        lock.withLock { $0.response = response }
    }

    var endpoints: [DecisionEndpoint] { lock.withLock { $0.endpoints } }

    func send(_ request: DecisionRequest, to endpoint: DecisionEndpoint) async throws -> DecisionResponse {
        lock.withLock { state in
            state.endpoints.append(endpoint)
            return state.response!
        }
    }
}

struct ClosureDecisionsGateway: DecisionsGateway {
    let handler: @Sendable (DecisionRequest) async throws -> DecisionResponse

    func send(_ request: DecisionRequest) async throws -> DecisionResponse {
        try await handler(request)
    }
}

extension DashboardModel {
    convenience init(send: @escaping @Sendable (DecisionRequest) async throws -> DecisionResponse) {
        self.init(gateway: ClosureDecisionsGateway(handler: send))
    }
}

extension HealthPolicy {
    static let fast = HealthPolicy(
        firstInterval: .milliseconds(1),
        maxInterval: .milliseconds(1),
        slowLoadNotice: .seconds(600),
        noAnswerLimit: .seconds(600)
    )
}
