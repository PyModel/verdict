import Foundation
import VerdictApplication
import VerdictDomain
import VerdictInfrastructure

@MainActor
final class AppContainer {
    let desktop: any DesktopServices
    let supervisor: ServerSupervisor
    let downloader: ModelDownloader
    let onboarding: ModelOnboardingModel
    let dashboard: DashboardModel
    let usage: UsageModel
    let serverLog: ServerLogModel
    let reporter: IssueReporter
    let updater: SoftwareUpdater
    let supportPrompt: SupportPrompt
    let loginItem: LoginItem

    init(
        desktop: any DesktopServices,
        supervisor: ServerSupervisor,
        downloader: ModelDownloader,
        dashboard: DashboardModel,
        usage: UsageModel,
        serverLog: ServerLogModel,
        reporter: IssueReporter,
        updater: SoftwareUpdater,
        onboarding: ModelOnboardingModel,
        supportPrompt: SupportPrompt,
        loginItem: LoginItem
    ) {
        self.desktop = desktop
        self.supervisor = supervisor
        self.downloader = downloader
        self.dashboard = dashboard
        self.usage = usage
        self.serverLog = serverLog
        self.reporter = reporter
        self.updater = updater
        self.onboarding = onboarding
        self.supportPrompt = supportPrompt
        self.loginItem = loginItem
    }

    static func live(bundle: Bundle = .main, paths: AppPaths = .standard) -> AppContainer {
        let system = MacSystemInfo()
        let desktop = MacDesktopServices(paths: paths, repositoryURL: AppBuild.repositoryURL)
        let configStore = FileServerConfigStore(
            fileURL: paths.configURL,
            defaultConfig: .defaultConfig(modelsRoot: paths.modelsRoot, physicalMemory: system.physicalMemoryBytes)
        )
        let secretStore = FileNetworkSecretStore(apiKeyURL: paths.apiKeyURL, passwordURL: paths.passwordURL)
        let modelStorage = FileModelStorage(root: paths.modelsRoot, verificationDirectory: paths.verifiedModelsDirectory)
        let runtime = LlamaServerRuntime(
            executableURL: bundle.url(forAuxiliaryExecutable: "llama-server"),
            pidFileURL: paths.pidFileURL,
            logURL: paths.serverLogURL,
            requestLogURL: paths.requestLogURL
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
            transfer: HuggingFaceArtifactTransfer()
        )
        let decisionsGateway = ServerDecisionsGateway(
            resolveConfig: { await MainActor.run { supervisor.config } },
            secretStore: secretStore,
            transport: URLSessionDecisionsClient()
        )
        let dashboard = DashboardModel(gateway: decisionsGateway)
        let preferences = UserDefaultsPreferencesStore()
        let usage = UsageModel(reader: FileRequestLogReader(fileURL: paths.requestLogURL), preferences: preferences)
        let serverLog = ServerLogModel(reader: FileLogReader(fileURL: paths.serverLogURL))
        let reporter = IssueReporter(
            crashStore: DiagnosticReportsStore(folder: paths.diagnosticReportsDirectory),
            telemetry: URLSessionCrashTelemetry(),
            preferences: preferences
        )
        let updater = SoftwareUpdater(bundle: bundle)
        let onboarding = ModelOnboardingModel(
            supervisor: supervisor,
            downloader: downloader,
            tokenStore: KeychainTokenStore(),
            system: system
        )

        return AppContainer(
            desktop: desktop,
            supervisor: supervisor,
            downloader: downloader,
            dashboard: dashboard,
            usage: usage,
            serverLog: serverLog,
            reporter: reporter,
            updater: updater,
            onboarding: onboarding,
            supportPrompt: SupportPrompt(preferences: preferences),
            loginItem: LoginItem()
        )
    }
}
