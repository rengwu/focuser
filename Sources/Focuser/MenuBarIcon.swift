import AppKit

/// The menu bar glyph: an eye whose pupil is a window, after the app icon. A template image, so
/// macOS tints it for light and dark menu bars and for the highlighted state.
enum MenuBarIcon {
    static func make() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            NSColor.black.set()
            let eye = NSBezierPath()
            eye.move(to: NSPoint(x: 1.4, y: 9))
            eye.curve(to: NSPoint(x: 9, y: 3.6), controlPoint1: NSPoint(x: 3.6, y: 5.2), controlPoint2: NSPoint(x: 6.1, y: 3.6))
            eye.curve(to: NSPoint(x: 16.6, y: 9), controlPoint1: NSPoint(x: 11.9, y: 3.6), controlPoint2: NSPoint(x: 14.4, y: 5.2))
            eye.curve(to: NSPoint(x: 9, y: 14.4), controlPoint1: NSPoint(x: 14.4, y: 12.8), controlPoint2: NSPoint(x: 11.9, y: 14.4))
            eye.curve(to: NSPoint(x: 1.4, y: 9), controlPoint1: NSPoint(x: 6.1, y: 14.4), controlPoint2: NSPoint(x: 3.6, y: 12.8))
            eye.close()
            eye.lineWidth = 1.4; eye.lineJoinStyle = .round; eye.stroke()
            let window = NSBezierPath(roundedRect: NSRect(x: 5.6, y: 6.3, width: 6.8, height: 5.4), xRadius: 1.4, yRadius: 1.4)
            window.lineWidth = 1.2; window.stroke()
            let titleBar = NSBezierPath()
            titleBar.move(to: NSPoint(x: 5.8, y: 8.1)); titleBar.line(to: NSPoint(x: 12.2, y: 8.1))
            titleBar.lineWidth = 1; titleBar.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Focuser"
        return image
    }
}
