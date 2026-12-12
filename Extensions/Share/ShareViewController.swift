import AppKit
import UniformTypeIdentifiers

@objc(ShareViewController)
final class ShareViewController: NSViewController {
    private let preview = NSTextField(wrappingLabelWithString: "Reading selection…")
    private let send = NSButton(title: "Open in Verdict", target: nil, action: nil)
    private var text: String?

    override func loadView() {
        let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancelShare))
        cancel.keyEquivalent = "\u{1b}"
        send.target = self
        send.action = #selector(sendSelection)
        send.isEnabled = false
        send.keyEquivalent = "\r"
        preview.maximumNumberOfLines = 5
        preview.lineBreakMode = .byTruncatingTail
        let title = NSTextField(labelWithString: "Add text to Quick Decision")
        title.font = .preferredFont(forTextStyle: .headline)
        let controls = NSStackView(views: [cancel, send])
        let stack = NSStackView(views: [title, preview, controls])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 16
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        preview.widthAnchor.constraint(equalToConstant: 340).isActive = true
        preferredContentSize = NSSize(width: 380, height: 210)
        view = stack
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        let providers = items.flatMap { $0.attachments ?? [] }
        if providers.isEmpty, items.count == 1 {
            show(items.first?.attributedContentText?.string)
            return
        }
        guard providers.count == 1, let provider = providers.first, provider.canLoadObject(ofClass: NSString.self) else {
            show(nil)
            return
        }
        provider.loadObject(ofClass: NSString.self) { [weak self] value, _ in
            let text = value as? String
            Task { @MainActor in self?.show(text) }
        }
    }

    private func show(_ value: String?) {
        guard let value, value.utf8.count <= 1_048_576,
              !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            preview.stringValue = "Share one text selection up to 1 MB."
            return
        }
        text = value
        preview.stringValue = String(value.prefix(500))
        send.isEnabled = true
    }

    @objc private func cancelShare() {
        extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
    }

    @objc private func sendSelection() {
        guard let text, let name = Bundle.main.object(forInfoDictionaryKey: "VerdictService") as? String else { return }
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        guard board.setString(text, forType: .string), NSPerformService(name, board) else {
            preview.stringValue = "Open Verdict and enable its service in Keyboard settings, then try again."
            return
        }
        extensionContext?.completeRequest(returningItems: nil)
    }
}
