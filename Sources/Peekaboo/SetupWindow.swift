import AppKit

@MainActor final class PermissionControl: NSView {
    let button = NSButton(title: "Allow…", target: nil, action: nil)
    private let label = PreferencesStyle.label("", secondary: true)
    init(step: PrivacyStep, target: AnyObject, action: Selector) {
        super.init(frame: .zero)
        button.target = target; button.action = action
        button.setAccessibilityLabel(step == .accessibility ? "Allow Accessibility" : "Allow Screen Recording")
        PreferencesStyle.button(button)
        for child in [label as NSView, button] {
            addSubview(child); child.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([child.trailingAnchor.constraint(equalTo: trailingAnchor), child.centerYAnchor.constraint(equalTo: centerYAnchor)])
        }
    }
    required init?(coder: NSCoder) { nil }
    override var intrinsicContentSize: NSSize { button.isHidden ? label.intrinsicContentSize : button.intrinsicContentSize }
    func update(_ state: PermissionSteps.Recording) {
        label.stringValue = state == .allowed ? "Allowed" : state == .confirming ? "Confirm in the dialog" : ""
        label.isHidden = label.stringValue.isEmpty
        button.isHidden = state == .allowed || state == .confirming
        button.title = state == .retry ? "Try Again" : state == .needsConfirmation ? "Confirm…" : "Allow…"
        invalidateIntrinsicContentSize()
    }
}

@MainActor final class SetupWindow: NSObject, NSWindowDelegate {
    let window: PreferencesNativeWindow
    let steps: PermissionSteps
    private lazy var access = PermissionControl(step: .accessibility, target: self, action: #selector(allowAccessibility))
    private lazy var screen = PermissionControl(step: .screenRecording, target: self, action: #selector(allowRecording))
    private let accessMark = NSImageView(), screenMark = NSImageView()
    init(steps: PermissionSteps, presentationAllowed: Bool) {
        self.steps = steps
        window = PreferencesNativeWindow(title: "Set up Peekaboo", size: NSSize(width: 480, height: 250), presentationAllowed: presentationAllowed)
        super.init()
        window.delegate = self
        let one = row("Allow Accessibility", detail: "Lets Peekaboo bring the window you choose to the front.", mark: accessMark, control: access)
        let two = row("Allow Screen Recording", detail: "Lets Peekaboo show a picture of each window. Without it, windows show their app icon.", mark: screenMark, control: screen)
        let done = NSButton(title: "Done", target: self, action: #selector(finish))
        done.keyEquivalent = "\r"; PreferencesStyle.button(done)
        let footer = PreferencesStyle.horizontal([NSView(), done])
        window.showPage([PreferencesCard([one,two]), footer], width: 490)
        update()
    }
    private func row(_ name: String, detail: String, mark: NSImageView, control: PermissionControl) -> NSView {
        let row = PreferencesRow(name, control: control)
        row.describe(detail)
        let content = PreferencesStyle.horizontal([mark, row])
        content.spacing = 0; content.edgeInsets.left = 12
        mark.widthAnchor.constraint(equalToConstant: 19).isActive = true
        return content
    }
    func update() {
        access.update(steps.accessibility ? .allowed : .needsGrant); screen.update(steps.recording)
        for (mark, allowed) in [(accessMark, steps.accessibility),(screenMark, steps.recording == .allowed)] {
            mark.image = NSImage(systemSymbolName: allowed ? "checkmark.circle.fill" : "circle",
                                 accessibilityDescription: nil)
            mark.contentTintColor = allowed ? .systemGreen : .tertiaryLabelColor
        }
        window.fitPage()
    }
    @objc func allowAccessibility() { steps.request(.accessibility, in: window) }
    @objc func allowRecording() { steps.request(.screenRecording, in: window) }
    func windowDidBecomeKey(_ notification: Notification) { steps.becameKey(window, setup: true) }
    @objc func finish() { window.close() }
    func windowWillClose(_ notification: Notification) {
        steps.defaults.set(true, forKey: "setupCompleted")
        steps.closed(window)
    }
}
