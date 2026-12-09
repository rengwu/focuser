import AppKit
import Carbon
import PeekabooCore

@MainActor extension Shortcut {
    var label: String {
        var text = ""
        if modifiers.contains(.maskControl) { text += "⌃" }
        if modifiers.contains(.maskAlternate) { text += "⌥" }
        if modifiers.contains(.maskCommand) { text += "⌘" }
        if let number = Self.functionNumber(key) { return text + "F\(number)" }
        let named: [Int64: String] = [48: "Tab", 49: "Space", 51: "Delete", 71: "Clear", 114: "Help",
                                     115: "Home", 116: "Page Up", 117: "Forward Delete", 119: "End", 121: "Page Down"]
        if let name = named[key.code] { return text + name }
        let source = TISCopyCurrentKeyboardLayoutInputSource().takeRetainedValue()
        if let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) {
            let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue()
            let layout = UnsafeRawPointer(CFDataGetBytePtr(data)!).assumingMemoryBound(to: UCKeyboardLayout.self)
            var deadKeys: UInt32 = 0, length = 0
            var buffer = [UniChar](repeating: 0, count: 16)
            let status = UCKeyTranslate(layout, UInt16(key.code), UInt16(kUCKeyActionDisplay), 0,
                UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, buffer.count, &length, &buffer)
            if status == noErr, length > 0 {
                let characters = String(decoding: buffer.prefix(length), as: UTF16.self)
                if characters.rangeOfCharacter(from: .controlCharacters) == nil { return text + characters.uppercased() }
            }
        }
        return text + "Key \(key.code)"
    }
}

@MainActor final class ShortcutRecorder: NSButton {
    var value = Shortcut.commandTab { didSet { updateLabel() } }
    var saved: ((Shortcut) -> Void)?
    var editingChanged: ((Bool) -> Void)?
    var detailChanged: (() -> Void)?
    private(set) var recording = false
    private var rejection: Shortcut.Rejection?
    private var monitor: Any?
    private var hotKeyMode: UnsafeMutableRawPointer?

    init() {
        super.init(frame: .zero)
        bezelStyle = .rounded
        setButtonType(.momentaryPushIn)
        target = self
        action = #selector(startRecording)
        setAccessibilityLabel("Switch windows with")
        widthAnchor.constraint(greaterThanOrEqualToConstant: 100).isActive = true
        updateLabel()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    var detail: String {
        if let rejection { return rejection.rawValue }
        if recording { return "Press the shortcut. Escape cancels." }
        return value == .commandTab ? "⌘Tab replaces the macOS app switcher while Peekaboo runs." :
            "Other apps don’t receive this shortcut while Peekaboo runs."
    }
    @objc func startRecording() {
        guard !recording, let window else { return }
        recording = true
        if window.isKeyWindow {
            window.makeFirstResponder(self)
            editingChanged?(true)
            hotKeyMode = PushSymbolicHotKeyMode(OptionBits(kHIHotKeyModeAllDisabledExceptUniversalAccess))
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) { [weak self] event in
                guard let self, self.recording, self.window?.isKeyWindow == true else { return event }
                if event.type != .keyDown {
                    if event.window !== self.window || !self.bounds.contains(self.convert(event.locationInWindow, from: nil)) {
                        self.endRecording()
                    }
                    return event
                }
                if !event.isARepeat {
                    self.receive(ControlKey(code: Int64(event.keyCode)), flags: CGEventFlags(rawValue: UInt64(event.modifierFlags.rawValue)))
                }
                return nil
            }
        }
        updateLabel()
    }
    func receive(_ key: ControlKey, flags: CGEventFlags) {
        guard recording else { return }
        if key == .escape { endRecording(); return }
        do {
            let newValue = try Shortcut.record(key, flags: flags)
            value = newValue
            endRecording()
            saved?(newValue)
        } catch { rejection = error; updateLabel() }
    }
    func endRecording() {
        guard recording else { return }
        recording = false
        rejection = nil
        if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
        if let hotKeyMode { PopSymbolicHotKeyMode(hotKeyMode); self.hotKeyMode = nil }
        editingChanged?(false)
        updateLabel()
    }
    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { endRecording() }
        return resigned
    }
    private func updateLabel() {
        title = recording ? "Type shortcut…" : value.label
        setAccessibilityValue(title)
        detailChanged?()
    }
}
