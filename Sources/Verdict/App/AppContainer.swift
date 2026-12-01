import Foundation
import VerdictApplication
import VerdictDomain
import VerdictInfrastructure

@MainActor
final class AppContainer {
    let paths: AppPaths
    let system: any SystemEnvironment
    let desktop: any DesktopServices
    let supervisor: ServerSupervisor
    let downloader: ModelDownloader
    let dashboard: DashboardModel
    let usage: UsageModel
    let serverLog: ServerLogModel
    let reporter: IssueReporter
    let updater: SoftwareUpdater

    private let tokenStore: any TokenStore

    init(
        paths: AppPaths,
        system: any SystemEnvironment,
        desktop: any DesktopServices,
        supervisor: ServerSupervisor,
        downloader: ModelDownloader,
        dashboard: DashboardModel,
        usage: UsageModel,
        serverLog: ServerLogModel,
        reporter: IssueReporter,
        updater: SoftwareUpdater,
        tokenStore: any TokenStore
    ) {
        self.paths = paths
        self.system = system
        self.desktop = desktop
        self.supervisor = supervisor
        self.downloader = downloader
        self.dashboard = dashboard
        self.usage = usage
        self.serverLog = serverLog
        self.reporter = reporter
        self.updater = updater
        self.tokenStore = tokenStore
    }

    func makeOnboardingModel() -> ModelOnboardingModel {
        ModelOnboardingModel(
            supervisor: supervisor,
            downloader: downloader,
            tokenStore: tokenStore,
            system: system
        )
    }

    static func live(bundle: Bundle = .main, paths: AppPaths = .standard) -> AppContainer {
        let system = MacSystemInfo()
        let desktop = MacDesktopServices(paths: paths, repositoryURL: AppBuild.repositoryURL)
        let configStore = FileServerConfigStore(fileURL: paths.configURL, modelsRoot: paths.modelsRoot)
        let secretStore = FileNetworkSecretStore(apiKeyURL: paths.apiKeyURL, passwordURL: paths.passwordURL)
        let modelStorage = FileModelStorage(root: paths.modelsRoot)
        let runtime = LlamaServerRuntime(
            executableURL: bundle.url(forAuxiliaryExecutable: "llama-server"),
            pidFileURL: paths.pidFileURL,
            logURL: paths.serverLogURL
        )
        let supervisor = ServerSupervisor(
            configStore: configStore,
            secretStore: secretStore,
            runtime: runtime,
            modelStorage: modelStorage,
            system: system
        )
        let downloader = ModelDownloader(
            storage: modelStorage,
            transfer: HuggingFaceArtifactTransfer(),
            catalog: StaticModelCatalog()
        )
        let decisionsGateway = ServerDecisionsGateway(
            resolveConfig: { await MainActor.run { supervisor.config } },
            secretStore: secretStore,
            transport: URLSessionDecisionsClient()
        )
        let dashboard = DashboardModel(gateway: decisionsGateway)
        let preferences = UserDefaultsPreferencesStore()
        let usage = UsageModel(store: FileUsageStore(storedURL: paths.usageURL), preferences: preferences)
        let serverLog = ServerLogModel(reader: FileLogReader(fileURL: paths.serverLogURL))
        let reporter = IssueReporter(
            crashStore: DiagnosticReportsStore(folder: paths.diagnosticReportsDirectory),
            telemetry: URLSessionCrashTelemetry(),
            preferences: preferences
        )
        let updater = SoftwareUpdater(bundle: bundle)
        let tokenStore = KeychainTokenStore()

        return AppContainer(
            paths: paths,
            system: system,
            desktop: desktop,
            supervisor: supervisor,
            downloader: downloader,
            dashboard: dashboard,
            usage: usage,
            serverLog: serverLog,
            reporter: reporter,
            updater: updater,
            tokenStore: tokenStore
        )
    }
}
