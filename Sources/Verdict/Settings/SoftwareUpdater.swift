import AppKit
import Combine
import Observation
import os
import Sparkle
import VerdictDomain

@MainActor
@Observable
final class SoftwareUpdater {
    let configuration: UpdateConfiguration?
    private(set) var canCheckForUpdates = false
    private(set) var allowsAutomaticUpdates = false
    private(set) var lastCheck: Date?
    private(set) var pendingUpdate: String?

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

    @ObservationIgnored private var updater: SPUUpdater?
    @ObservationIgnored private var observers: Set<AnyCancellable> = []
    @ObservationIgnored private let reminder = UpdateReminder()
    @ObservationIgnored private var notifier: UpdateNotifier?

    init(bundle: Bundle = .main) {
        self.configuration = UpdateConfiguration(info: bundle.infoDictionary, bundleURL: bundle.bundleURL)
        reminder.found = { [weak self] version in
            self?.pendingUpdate = version
            self?.notifier?.announce(version: version)
        }
        reminder.finished = { [weak self] in
            self?.pendingUpdate = nil
            self?.notifier?.withdraw()
        }
    }

    var isAvailable: Bool { configuration != nil }

    func start() {
        guard isAvailable, updater == nil else { return }
        let notifier = UpdateNotifier()
        notifier.onOpen = { [weak self] in self?.checkForUpdates() }
        self.notifier = notifier
        let driver = UpdateUserDriver(hostBundle: .main, delegate: reminder)
        let updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: driver, delegate: nil)
        self.updater = updater
        mirror(updater, \.canCheckForUpdates) { $0.canCheckForUpdates = $1 }
        mirror(updater, \.allowsAutomaticUpdates) { $0.allowsAutomaticUpdates = $1 }
        mirror(updater, \.lastUpdateCheckDate) { $0.lastCheck = $1 }
        mirror(updater, \.automaticallyChecksForUpdates) { $0.automaticallyChecksForUpdates = $1 }
        mirror(updater, \.automaticallyDownloadsUpdates) { $0.automaticallyDownloadsUpdates = $1 }
        do {
            try updater.start()
        } catch {
            Logger(subsystem: "com.pymodel.verdict", category: "updates").error("The updater could not start: \(error.localizedDescription, privacy: .public)")
            DispatchQueue.main.async { NSAlert(error: error).runModal() }
        }
    }

    func checkForUpdates() {
        guard let updater else { return }
        NSApp.activate()
        updater.checkForUpdates()
        WindowRaiser.raiseUpdater()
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

@MainActor
final class UpdateReminder: NSObject, @preconcurrency SPUStandardUserDriverDelegate {
    var found: (String) -> Void = { _ in }
    var finished: () -> Void = {}

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        false
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        guard !state.userInitiated else { return }
        found(update.displayVersionString)
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        finished()
    }

    func standardUserDriverWillFinishUpdateSession() {
        finished()
    }

    func standardUserDriverWillShowModalAlert() {
        RunLoop.main.perform(inModes: [.modalPanel]) {
            MainActor.assumeIsolated {
                _ = NSApp.modalWindow?.makeFirstResponder(nil)
            }
        }
    }
}
