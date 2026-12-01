import AppKit
import Observation
import os
import ServiceManagement

@MainActor
@Observable
final class LoginItem {
    private(set) var status: SMAppService.Status
    private(set) var lastError: String?

    @ObservationIgnored private let service: SMAppService

    init(service: SMAppService = .mainApp) {
        self.service = service
        self.status = service.status
    }

    var isEnabled: Bool {
        get { status == .enabled || status == .requiresApproval }
        set { setEnabled(newValue) }
    }

    var needsApproval: Bool { status == .requiresApproval }

    func refresh() {
        status = service.status
    }

    func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    private func setEnabled(_ enabled: Bool) {
        lastError = nil
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            lastError = error.localizedDescription
            Logger(subsystem: "com.pymodel.verdict", category: "login-item")
                .error("Could not change the login item: \(error.localizedDescription, privacy: .public)")
        }
        refresh()
    }
}
