import SwiftUI
import VerdictApplication

struct PortPicker: View {
    @Bindable var supervisor: ServerSupervisor
    @Environment(\.desktopServices) private var desktop

    var body: some View {
        Picker("Port", selection: $supervisor.port) {
            ForEach(desktop.portOptions(including: supervisor.port), id: \.self) { port in
                Text(verbatim: port.description).tag(port)
            }
        }
        .help("The port the Decisions API serves on. Changing it restarts the server.")
    }
}
