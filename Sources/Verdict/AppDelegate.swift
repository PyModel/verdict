import AppKit
import VerdictCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let supervisor = ServerSupervisor(executableURL: Bundle.main.url(forAuxiliaryExecutable: "llama-server"))

    func applicationDidFinishLaunching(_ notification: Notification) {
        supervisor.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        supervisor.stop()
    }
}
