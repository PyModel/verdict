import SwiftUI
import VerdictCore

struct PortPicker: View {
    @Bindable var supervisor: ServerSupervisor

    var body: some View {
        Picker("Port", selection: $supervisor.port) {
            ForEach(ServerActions.portOptions(including: supervisor.port), id: \.self) { port in
                Text(verbatim: String(port)).tag(port)
            }
        }
        .help("The port the Decisions API serves on. Changing it restarts the server.")
    }
}
