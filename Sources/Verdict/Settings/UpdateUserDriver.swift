import AppKit
import Sparkle

final class UpdateUserDriver: SPUStandardUserDriver {
    override func showDownloadInitiated(cancellation: @escaping () -> Void) {
        super.showDownloadInitiated(cancellation: cancellation)
        mirrorProgress()
    }

    override func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
        super.showDownloadDidReceiveExpectedContentLength(expectedContentLength)
        mirrorProgress()
    }

    override func showDownloadDidReceiveData(ofLength length: UInt64) {
        super.showDownloadDidReceiveData(ofLength: length)
        mirrorProgress()
    }

    override func showDownloadDidStartExtractingUpdate() {
        super.showDownloadDidStartExtractingUpdate()
        mirrorProgress()
    }

    override func showExtractionReceivedProgress(_ progress: Double) {
        super.showExtractionReceivedProgress(progress)
        mirrorProgress()
    }

    override func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        super.showReady(toInstallAndRelaunch: reply)
        mirrorProgress()
    }

    override func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void) {
        super.showInstallingUpdate(withApplicationTerminated: applicationTerminated, retryTerminatingApplication: retryTerminatingApplication)
        mirrorProgress()
    }

    private func mirrorProgress() {
        for window in NSApp.windows where window.isVisible && Self.isSparkleStatusWindow(window) {
            guard let bar = window.contentView.flatMap(Self.progressBar(in:)), let parent = bar.superview else { continue }
            let mirror = parent.subviews.lazy.compactMap { $0 as? InstantProgressBar }.first(where: { $0.source === bar }) ?? {
                let mirror = InstantProgressBar(source: bar)
                parent.addSubview(mirror, positioned: .above, relativeTo: bar)
                return mirror
            }()
            mirror.sync()
        }
    }

    static func isSparkleStatusWindow(_ window: NSWindow) -> Bool {
        window.windowController.map { NSStringFromClass(type(of: $0)) == "SUStatusController" } ?? false
    }

    private static func progressBar(in view: NSView) -> NSProgressIndicator? {
        if let bar = view as? NSProgressIndicator { return bar }
        return view.subviews.lazy.compactMap(progressBar(in:)).first
    }
}

final class InstantProgressBar: NSView {
    private(set) weak var source: NSProgressIndicator?

    init(source: NSProgressIndicator) {
        self.source = source
        super.init(frame: source.frame)
        autoresizingMask = source.autoresizingMask
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        guard let window else { return }
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(keyStateChanged), name: name, object: window)
        }
    }

    @objc private func keyStateChanged() {
        needsDisplay = true
    }

    var fillColor: NSColor {
        window?.isKeyWindow == true ? .controlAccentColor : .tertiaryLabelColor
    }

    var fraction: Double {
        guard let source else { return 0 }
        let span = source.maxValue - source.minValue
        guard span > 0 else { return 0 }
        return min(max((source.doubleValue - source.minValue) / span, 0), 1)
    }

    func sync() {
        guard let source else { return }
        frame = source.frame
        isHidden = source.isIndeterminate || source.isHidden
        source.alphaValue = isHidden ? 1 : 0
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let height = min(bounds.height, 6)
        let track = NSRect(x: bounds.minX, y: bounds.midY - height / 2, width: bounds.width, height: height)
        NSColor.quaternaryLabelColor.setFill()
        NSBezierPath(roundedRect: track, xRadius: height / 2, yRadius: height / 2).fill()
        guard fraction > 0 else { return }
        var filled = track
        filled.size.width = max(height, track.width * fraction)
        fillColor.setFill()
        NSBezierPath(roundedRect: filled, xRadius: height / 2, yRadius: height / 2).fill()
    }
}
