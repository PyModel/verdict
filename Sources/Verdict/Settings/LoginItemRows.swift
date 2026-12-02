import SwiftUI

struct LoginItemRows: View {
    @Bindable var loginItem: LoginItem

    private var detail: String {
        if let error = loginItem.lastError { return error }
        if loginItem.needsApproval { return "Allow Verdict in Login Items to finish turning this on." }
        return "Starts the server when you log in, ready for your agents."
    }

    var body: some View {
        SettingsToggleRow(title: "Open Verdict at login", detail: detail, isOn: $loginItem.isEnabled)
        if loginItem.needsApproval {
            LabeledContent("Login Items") {
                Button("Open System Settings", action: loginItem.openSystemSettings)
                    .controlSize(.small)
            }
        }
    }
}
