import AppKit
import Carbon.HIToolbox
import SwiftUI
import VerdictApplication
import VerdictDomain
import VerdictInfrastructure

@MainActor
@Observable
final class QuickDecision {
    private(set) var importID = UUID()
    static let windowID = "quick-decision"
    let model: DashboardModel
    private var importing: Task<Void, Never>?

    var isImporting: Bool { importing != nil }

    func cancelImport() {
        importing?.cancel()
    }

    init(gateway: any DecisionsGateway) {
        model = DashboardModel(gateway: gateway)
        model.mode = .decide
    }

    func receive(_ text: String) throws {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DecisionDocumentImporter.Failure.noText
        }
        let combined = VerificationDraft.appending(text, to: model[draft: .decide].content)
        guard combined.utf8.count <= DecisionDocumentImporter.textLimit else { throw DecisionDocumentImporter.Failure.tooLarge }
        model[draft: .decide].content = combined
        importID = UUID()
    }

    func receive(_ urls: [URL], supportsImages: Bool) {
        guard importing == nil else {
            let alert = NSAlert()
            alert.messageText = "Wait for the current import to finish, then open these files again."
            alert.runModal()
            return
        }
        importing = Task {
            defer { importing = nil }
            do {
                let files = try await DecisionDocumentImporter.load(urls, readImages: false, supportsImages: supportsImages,
                                                                    existing: model[draft: .decide].images)
                try Task.checkCancellation()
                guard DecisionImage.fits(model[draft: .decide].images + files.images) else {
                    throw DecisionDocumentImporter.Failure.imageLimit
                }
                if !files.text.isEmpty {
                    try receive(files.text)
                } else {
                    importID = UUID()
                }
                model[draft: .decide].images += files.images
            } catch is CancellationError {
                return
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }
}

@MainActor
@Observable
final class DecisionHotKey {
    static let shared = DecisionHotKey()
    private static let key = "enableQuickDecisionShortcut"
    private static let signature: OSType = 0x56524454
    private var reference: EventHotKeyRef?
    private var handler: EventHandlerRef?
    var open: (() -> Void)?
    private(set) var enabled = false

    func start() {
        if UserDefaults.standard.bool(forKey: Self.key) { setEnabled(true) }
    }

    func setEnabled(_ value: Bool) {
        guard enabled != value else { return }
        if value {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            let result = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var id = EventHotKeyID()
                guard let event, GetEventParameter(event, EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
                    id.signature == DecisionHotKey.signature, id.id == 1 else { return OSStatus(eventNotHandledErr) }
                Task { @MainActor in DecisionHotKey.shared.open?() }
                return noErr
            }, 1, &spec, nil, &handler)
            guard result == noErr,
                  RegisterEventHotKey(UInt32(kVK_ANSI_D), UInt32(cmdKey | optionKey | controlKey),
                                      EventHotKeyID(signature: Self.signature, id: 1),
                                      GetApplicationEventTarget(), 0, &reference) == noErr else {
                if let handler { RemoveEventHandler(handler) }
                handler = nil
                UserDefaults.standard.set(false, forKey: Self.key)
                let alert = NSAlert()
                alert.messageText = "Could not enable ⌃⌥⌘D."
                alert.informativeText = "Check whether another app uses this keyboard shortcut."
                alert.runModal()
                return
            }
        } else {
            if let reference { UnregisterEventHotKey(reference) }
            if let handler { RemoveEventHandler(handler) }
            reference = nil
            handler = nil
        }
        enabled = value
        UserDefaults.standard.set(value, forKey: Self.key)
    }
}
