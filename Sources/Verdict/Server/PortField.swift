import SwiftUI
import VerdictApplication
import VerdictDomain

struct PortField: View {
    @Bindable var supervisor: ServerSupervisor

    @State private var text = ""
    @State private var problem: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            TextField("Port", text: $text)
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 72)
                .focused($isFocused)
                .onSubmit(apply)
                .help("A port from \(PortInput.allowed.lowerBound) to \(PortInput.allowed.upperBound). Press Return to apply; the server restarts. Leaving the field without Return keeps the current port.")
            if let problem {
                Text(problem)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize()
            }
        }
        .onAppear(perform: showCurrentPort)
        .onChange(of: supervisor.port, showCurrentPort)
        .onChange(of: isFocused) {
            if !isFocused { showCurrentPort() }
        }
    }

    private func showCurrentPort() {
        text = supervisor.port.description
        problem = nil
    }

    private func apply() {
        switch supervisor.validatePortInput(text) {
        case .invalid(let message):
            problem = message
        case .valid(let port) where port == supervisor.port:
            showCurrentPort()
        case .valid(let port):
            problem = nil
            supervisor.port = port
        }
    }
}
