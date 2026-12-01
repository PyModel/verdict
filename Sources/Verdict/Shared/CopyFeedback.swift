import Observation

@MainActor
@Observable
final class CopyFeedback {
    private(set) var activeID: String?
    @ObservationIgnored private var resetTask: Task<Void, Never>?

    var isCopied: Bool { activeID != nil }

    func isCopied(_ id: String) -> Bool {
        activeID == id
    }

    func copy(_ text: String, id: String = "default", using desktop: any DesktopServices) {
        desktop.copyToClipboard(text)
        activeID = id
        resetTask?.cancel()
        resetTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            self?.activeID = nil
        }
    }
}
