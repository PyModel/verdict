import SwiftUI

struct LoginItemRows: View {
    @Bindable var loginItem: LoginItem

    private var detail: String {
        if let error = loginItem.lastError { return error }
        if loginItem.needsApproval { return "Allow Verdict in Login Items to finish turning this on." }
        return "Starts the server when you log in, ready for your agents."
    }

    var body: some View {
        Toggle(isOn: $loginItem.isEnabled) {
            Text("Open Verdict at login")
            Text(detail)
        }
        if loginItem.needsApproval {
            LabeledContent("Login Items") {
                Button("Open System Settings", action: loginItem.openSystemSettings)
                    .controlSize(.small)
            }
        }
    }
}
