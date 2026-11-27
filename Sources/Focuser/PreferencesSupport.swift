/*
Adapted from Apparate’s native preference controls.
MIT License

Copyright (c) 2026 John Goh

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*/
import AppKit

final class PreferencesNativeWindow: NSWindow {
    let presentationAllowed: Bool
    private var positioned = false
    init(title: String, size: NSSize, presentationAllowed: Bool) {
        self.presentationAllowed = presentationAllowed
        super.init(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable], backing: .buffered, defer: true)
        self.title = title; isReleasedWhenClosed = false
    }
    override var canBecomeKey: Bool { presentationAllowed }
    override var canBecomeMain: Bool { presentationAllowed }
    override func orderFront(_ sender: Any?) { if presentationAllowed { super.orderFront(sender) } }
    override func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) {
        if presentationAllowed || place == .out { super.order(place, relativeTo: otherWin) }
    }
    func present() {
        guard presentationAllowed else { return }
        if !positioned { center(); positioned = true }
        let previous = NSWorkspace.shared.frontmostApplication
        makeKeyAndOrderFront(nil)
        if let previous, previous != .current, NSRunningApplication.current.activate(from: previous, options: []) { return }
        NSApp.activate()
    }
}
final class PreferencesContent: NSView {
    override var isOpaque: Bool { true }
    override func draw(_ dirtyRect: NSRect) { PreferencesStyle.background.setFill(); dirtyRect.fill() }
}
// Shared native preferences surfaces. Controls retain AppKit editing, focus and AX behavior.
@MainActor enum PreferencesStyle {
    static let background = NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 0.12, alpha: 1) : NSColor(white: 0.94, alpha: 1) }
    static func label(_ text: String, secondary: Bool = false) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: secondary ? 11 : 13)
        label.textColor = secondary ? .secondaryLabelColor : .labelColor
        label.isSelectable = false
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }
    static func vertical(_ views: [NSView], spacing: CGFloat = 12) -> NSStackView {
        let stack = NSStackView(views: views); stack.orientation = .vertical
        stack.alignment = .leading; stack.spacing = spacing; return stack
    }
    static func horizontal(_ views: [NSView]) -> NSStackView {
        let stack = NSStackView(views: views); stack.alignment = .centerY; stack.spacing = 8; stack.distribution = .fill; return stack
    }
    static func button(_ button: NSButton) {
        button.bezelStyle = .rounded; button.font = .systemFont(ofSize: 13)
        button.setContentHuggingPriority(.required, for: .horizontal)
    }
}
final class PreferencesRow: NSView {
    let title: NSTextField, detail = PreferencesStyle.label("", secondary: true)
    private var titleBottom: NSLayoutConstraint!, detailBottom: NSLayoutConstraint!
    init(_ text: String, control: NSView) {
        title = NSTextField(labelWithString: text); title.font = .systemFont(ofSize: 13); title.isSelectable = false
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        super.init(frame: .zero)
        let labels = NSView()
        detail.isHidden = true; detail.maximumNumberOfLines = 0; detail.lineBreakMode = .byWordWrapping
        for label in [title, detail] {
            labels.addSubview(label); label.translatesAutoresizingMaskIntoConstraints = false
            label.setContentHuggingPriority(.required, for: .vertical)
        }
        for view in [labels, control] { addSubview(view); view.translatesAutoresizingMaskIntoConstraints = false }
        control.setContentHuggingPriority(.required, for: .horizontal)
        control.setContentCompressionResistancePriority(.required, for: .horizontal)
        let naturalHeight = heightAnchor.constraint(equalTo: labels.heightAnchor, constant: 20); naturalHeight.priority = .defaultHigh
        titleBottom = labels.bottomAnchor.constraint(equalTo: title.bottomAnchor)
        detailBottom = labels.bottomAnchor.constraint(equalTo: detail.bottomAnchor)
        NSLayoutConstraint.activate([
            labels.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            labels.trailingAnchor.constraint(equalTo: control.leadingAnchor, constant: -16), labels.centerYAnchor.constraint(equalTo: centerYAnchor),
            title.leadingAnchor.constraint(equalTo: labels.leadingAnchor), title.trailingAnchor.constraint(equalTo: labels.trailingAnchor), title.topAnchor.constraint(equalTo: labels.topAnchor),
            detail.leadingAnchor.constraint(equalTo: labels.leadingAnchor), detail.trailingAnchor.constraint(equalTo: labels.trailingAnchor), detail.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 3), titleBottom,
            control.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12), control.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(greaterThanOrEqualTo: control.heightAnchor, constant: 16), heightAnchor.constraint(greaterThanOrEqualTo: labels.heightAnchor, constant: 20),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 44), naturalHeight])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layout() {
        super.layout()
        let width = detail.bounds.width
        if !detail.isHidden, width > 0, abs(detail.preferredMaxLayoutWidth - width) > 0.5 {
            detail.preferredMaxLayoutWidth = width
            detail.invalidateIntrinsicContentSize()
        }
    }
    func describe(_ text: String) {
        detail.stringValue = text; detail.isHidden = text.isEmpty
        titleBottom.isActive = false; detailBottom.isActive = false
        (text.isEmpty ? titleBottom : detailBottom)?.isActive = true
    }
}
final class PreferencesCard: NSStackView {
    init(_ rows: [NSView] = []) {
        super.init(frame: .zero); orientation = .vertical; alignment = .leading; spacing = 0
        setRows(rows)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func setRows(_ rows: [NSView]) {
        for view in arrangedSubviews { removeArrangedSubview(view); view.removeFromSuperview() }
        for (index, row) in rows.enumerated() {
            if index > 0 {
                let line = NSBox(); line.boxType = .separator
                let inset = NSView(); inset.addSubview(line); line.translatesAutoresizingMaskIntoConstraints = false
                NSLayoutConstraint.activate([line.leadingAnchor.constraint(equalTo: inset.leadingAnchor, constant: 12), line.trailingAnchor.constraint(equalTo: inset.trailingAnchor, constant: -12), line.centerYAnchor.constraint(equalTo: inset.centerYAnchor), inset.heightAnchor.constraint(equalToConstant: 1)])
                addArrangedSubview(inset); inset.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
            }
            addArrangedSubview(row); row.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        }
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 0.16, alpha: 1) : NSColor(white: 1, alpha: 0.7)
        }.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10).fill()
    }
}

extension PreferencesNativeWindow {
    // Preserve the top of the preferences window when switching tabs.
    func showPage(_ views: [NSView], width: CGFloat = 480) {
        let body = PreferencesContent()
        let stack = PreferencesStyle.vertical(views, spacing: 10)
        body.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: body.leadingAnchor, constant: 16),
            stack.topAnchor.constraint(equalTo: body.topAnchor, constant: 16),
            stack.widthAnchor.constraint(equalToConstant: width - 32)
        ])
        for view in views { view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
        contentView = body
        fitPage()
    }
    func fitPage() {
        guard let body = contentView, let stack = body.subviews.first as? NSStackView else { return }
        body.layoutSubtreeIfNeeded()
        let top = frame.maxY
        let size = NSSize(width: stack.frame.width + 32, height: ceil(stack.fittingSize.height) + 32)
        guard body.frame.size != size else { return }
        setContentSize(size)
        if isVisible { setFrameTopLeftPoint(NSPoint(x: frame.minX, y: top)) }
        body.layoutSubtreeIfNeeded()
    }
}
