import SwiftUI
import VerdictApplication
import VerdictDomain

struct IdleUnloadPicker: View {
    @Bindable var supervisor: ServerSupervisor

    private var idleChoices: [Int] {
        let choices = ServerConfig.idleSleepChoices
        return choices.contains(supervisor.idleSleepMinutes) ? choices : (choices + [supervisor.idleSleepMinutes]).sorted()
    }

    static func idleTitle(_ minutes: Int) -> String {
        switch minutes {
        case 0: "Never"
        case 1: "After 1 minute"
        case 60: "After 1 hour"
        default: "After \(minutes) minutes"
        }
    }

    var body: some View {
        Picker("Unload when idle", selection: $supervisor.idleSleepMinutes) {
            ForEach(idleChoices, id: \.self) { minutes in
                Text(Self.idleTitle(minutes)).tag(minutes)
            }
        }
        .labelsHidden()
        .fixedSize()
        .help("Changing this restarts the server. The next request loads an idle model again.")
    }
}
