import AppKit

/// The menu bar glyph: the app icon's window creature in one colour, a filled squircle with two
/// eyes cut out. A template image, so macOS tints it for light and dark menu bars and for the
/// highlighted state.
enum MenuBarIcon {
    static func make() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            NSColor.black.set()
            let glyph = squircle(in: NSRect(x: 1.5, y: 2.4, width: 15, height: 13.4))
            glyph.append(NSBezierPath(ovalIn: NSRect(x: 5.75, y: 7.1, width: 2.6, height: 4.0)))
            glyph.append(NSBezierPath(ovalIn: NSRect(x: 9.65, y: 7.1, width: 2.6, height: 4.0)))
            glyph.windingRule = .evenOdd
            glyph.fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Peekaboo"
        return image
    }

    /// A superellipse (|x/a|^n + |y/b|^n = 1), the same shape as the app icon's window.
    private static func squircle(in rect: NSRect, exponent n: CGFloat = 4.2, steps: Int = 96) -> NSBezierPath {
        let path = NSBezierPath()
        let a = rect.width / 2, b = rect.height / 2
        for step in 0..<steps {
            let t = 2 * CGFloat.pi * CGFloat(step) / CGFloat(steps)
            let point = NSPoint(x: rect.midX + a * copysign(pow(abs(cos(t)), 2 / n), cos(t)),
                                y: rect.midY + b * copysign(pow(abs(sin(t)), 2 / n), sin(t)))
            step == 0 ? path.move(to: point) : path.line(to: point)
        }
        path.close()
        return path
    }
}
