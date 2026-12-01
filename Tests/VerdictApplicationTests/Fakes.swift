import Foundation
import os
import VerdictDomain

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

    func loadOrCreate() throws -> ServerConfig {
        try lock.withLock { state in
            if let error = state.loadError { throw error }
            if let config = state.config { return config }
            let created = ServerConfig.defaultConfig(modelsRoot: URL(filePath: "/models"))
            state.config = created
            return created
        }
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
        var apiKey: String?
        var password: String?
    }

    let apiKeyURL = URL(filePath: "/secrets/api-key")
    let passwordURL = URL(filePath: "/secrets/network-password")

    func secretLocation(for auth: NetworkAuth) -> URL? {
        switch auth {
        case .none: nil
        case .apiKey: apiKeyURL
        case .password: passwordURL
        }
    }

    func readAPIKey() throws -> String {
        try lock.withLock { state in
            guard let key = state.apiKey else { throw NetworkSecretError.missing }
            return key
        }
    }

    @discardableResult
    func ensureAPIKey() throws -> String {
        lock.withLock { state in
            if let key = state.apiKey { return key }
            let key = "vk_testkey000000000000000000000000000000000000000000000000000000"
            state.apiKey = key
            return key
        }
    }

    func hasPassword() -> Bool {
        lock.withLock { $0.password != nil }
    }

    func readPassword() throws -> String {
        try lock.withLock { state in
            guard let password = state.password else { throw NetworkSecretError.missing }
            return password
        }
    }

    func savePassword(_ password: String) throws {
        guard NetworkSecretPolicy.isAcceptablePassword(password) else { throw NetworkSecretError.weakPassword }
        lock.withLock { $0.password = password }
    }
}

final class FakeManagedProcess: ManagedProcess, @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<State>(initialState: State())
    private let stopDelay: Duration
    private let onExit: @Sendable (Int32) -> Void

    private struct State {
        var memoryBytes: UInt64?
        var syncStopCount = 0
        var asyncStopCount = 0
        var exited = false
    }

    init(memoryBytes: UInt64? = 4_000_000_000, stopDelay: Duration = .zero, onExit: @escaping @Sendable (Int32) -> Void) {
        self.stopDelay = stopDelay
        self.onExit = onExit
        lock.withLock { $0.memoryBytes = memoryBytes }
    }

    var memoryBytes: UInt64? {
        lock.withLock { $0.exited ? nil : $0.memoryBytes }
    }

    var syncStopCount: Int { lock.withLock { $0.syncStopCount } }
    var asyncStopCount: Int { lock.withLock { $0.asyncStopCount } }

    func stopSynchronously(gracePeriod: Duration) {
        lock.withLock {
            $0.syncStopCount += 1
            $0.exited = true
        }
    }

    func stop(gracePeriod: Duration) async {
        if stopDelay > .zero {
            try? await Task.sleep(for: stopDelay)
        }
        lock.withLock {
            $0.asyncStopCount += 1
            $0.exited = true
        }
    }

    func simulateCrash(status: Int32 = 3) {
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
        var isExecutableAvailable = true
        var busyPorts: Set<Int> = []
        var healthy = false
        var imagesEnabled = true
        var stopDelay: Duration = .zero
        var autoCrashStatus: Int32?
        var launches: [LaunchRecord] = []
    }

    var isExecutableAvailable: Bool {
        get { lock.withLock { $0.isExecutableAvailable } }
        set { lock.withLock { $0.isExecutableAvailable = newValue } }
    }

    var healthy: Bool {
        get { lock.withLock { $0.healthy } }
        set { lock.withLock { $0.healthy = newValue } }
    }

    var busyPorts: Set<Int> {
        get { lock.withLock { $0.busyPorts } }
        set { lock.withLock { $0.busyPorts = newValue } }
    }

    var stopDelay: Duration {
        get { lock.withLock { $0.stopDelay } }
        set { lock.withLock { $0.stopDelay = newValue } }
    }

    var autoCrashStatus: Int32? {
        get { lock.withLock { $0.autoCrashStatus } }
        set { lock.withLock { $0.autoCrashStatus = newValue } }
    }

    var launches: [LaunchRecord] {
        lock.withLock { $0.launches }
    }

    func hasListener(onLoopbackPort port: Int) -> Bool {
        lock.withLock { $0.busyPorts.contains(port) }
    }

    func start(
        config: ServerConfig,
        secretFile: URL?,
        stopGracePeriod: Duration,
        onExit: @escaping @Sendable (Int32) -> Void
    ) throws -> ServerLaunchResult {
        let (available, images, delay, crashStatus) = lock.withLock {
            ($0.isExecutableAvailable, $0.imagesEnabled, $0.stopDelay, $0.autoCrashStatus)
        }
        guard available else { throw InferenceLaunchError.executableMissing }
        let process = FakeManagedProcess(stopDelay: delay, onExit: onExit)
        lock.withLock {
            $0.launches.append(LaunchRecord(config: config, secretFile: secretFile, process: process))
        }
        if let crashStatus {
            Task {
                try? await Task.sleep(for: .milliseconds(5))
                process.simulateCrash(status: crashStatus)
            }
        }
        return ServerLaunchResult(process: process, imagesEnabled: images && config.mmprojPath != nil)
    }

    func isHealthy(at url: URL) async -> Bool {
        lock.withLock { $0.healthy }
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
        var installedFiles: [String] = []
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
        release.matches(config: config, root: root)
    }

    func siblingProjector(nextTo modelURL: URL) -> URL? {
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

    func installVerifiedFile(from temporaryURL: URL, file: ModelFile, of release: ModelRelease) async throws {
        try lock.withLock { state in
            if let error = state.installError { throw error }
            let path = release.location(of: file, in: root).path(percentEncoded: false)
            state.existingPaths[path] = file.size
            state.installedFiles.append(file.name)
        }
    }
}

final class FakeArtifactTransfer: ArtifactTransfer, @unchecked Sendable {
    struct Request: Sendable {
        let url: URL
        let token: String?
    }

    private let lock = OSAllocatedUnfairLock<State>(initialState: State())

    private struct State {
        var requests: [Request] = []
        var delay: Duration = .zero
        var error: (any Error)?
    }

    var requests: [Request] { lock.withLock { $0.requests } }

    func setDelay(_ delay: Duration) {
        lock.withLock { $0.delay = delay }
    }

    func setError(_ error: (any Error)?) {
        lock.withLock { $0.error = error }
    }

    func download(from url: URL, token: String?, onProgress: @escaping @Sendable (Int64) -> Void) async throws -> URL {
        let (delay, error) = lock.withLock { state -> (Duration, (any Error)?) in
            state.requests.append(Request(url: url, token: token))
            return (state.delay, state.error)
        }
        onProgress(100)
        if delay > .zero {
            try await Task.sleep(for: delay)
        }
        try Task.checkCancellation()
        if let error { throw error }
        return URL(filePath: "/tmp/fake-\(url.lastPathComponent)")
    }
}

final class InMemoryTokenStore: TokenStore, @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<String?>(initialState: nil)

    init(initial: String? = nil) {
        lock.withLock { $0 = initial }
    }

    func exists() throws -> Bool {
        lock.withLock { $0 != nil }
    }

    func load() throws -> String? {
        lock.withLock { $0 }
    }

    func save(_ token: String) throws {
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

    func readLinesIfChanged(since previous: LogStamp?, limit: Int) throws -> LogReadResult? {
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

    func findReports(after cutoff: Date?) -> [CrashReport] {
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
