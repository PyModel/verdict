import AppKit
import Combine
import Observation
import Sparkle
import VerdictDomain

@MainActor
@Observable
final class SoftwareUpdater {
    let configuration: UpdateConfiguration?
    private(set) var canCheckForUpdates = false
    private(set) var allowsAutomaticUpdates = false
    private(set) var lastCheck: Date?

    var automaticallyChecksForUpdates = false {
        didSet {
            guard let updater, updater.automaticallyChecksForUpdates != automaticallyChecksForUpdates else { return }
            updater.automaticallyChecksForUpdates = automaticallyChecksForUpdates
        }
    }

    var automaticallyDownloadsUpdates = false {
        didSet {
            guard let updater, updater.automaticallyDownloadsUpdates != automaticallyDownloadsUpdates else { return }
            updater.automaticallyDownloadsUpdates = automaticallyDownloadsUpdates
        }
    }

    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private var observers: Set<AnyCancellable> = []

    init(bundle: Bundle = .main) {
        self.configuration = UpdateConfiguration(info: bundle.infoDictionary, bundleURL: bundle.bundleURL)
    }

    var isAvailable: Bool { configuration != nil }

    private var updater: SPUUpdater? { controller?.updater }

    func start() {
        guard isAvailable, controller == nil else { return }
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        self.controller = controller
        let updater = controller.updater
        mirror(updater, \.canCheckForUpdates) { $0.canCheckForUpdates = $1 }
        mirror(updater, \.allowsAutomaticUpdates) { $0.allowsAutomaticUpdates = $1 }
        mirror(updater, \.lastUpdateCheckDate) { $0.lastCheck = $1 }
        mirror(updater, \.automaticallyChecksForUpdates) { $0.automaticallyChecksForUpdates = $1 }
        mirror(updater, \.automaticallyDownloadsUpdates) { $0.automaticallyDownloadsUpdates = $1 }
    }

    func checkForUpdates() {
        guard let controller else { return }
        NSApp.activate()
        controller.checkForUpdates(nil)
    }

    private func mirror<Value>(_ updater: SPUUpdater, _ keyPath: KeyPath<SPUUpdater, Value>, into apply: @escaping (SoftwareUpdater, Value) -> Void) {
        updater.publisher(for: keyPath, options: [.initial, .new])
            .receive(on: RunLoop.main)
            .sink { [weak self] value in
                guard let self else { return }
                apply(self, value)
            }
            .store(in: &observers)
    }
}
