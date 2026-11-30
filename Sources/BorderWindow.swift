import Cocoa

/// Draws a rounded-rectangle outline.
final class BorderView: NSView {
    var color: NSColor = .systemBlue { didSet { needsDisplay = true } }
    var thickness: CGFloat = 5 { didSet { needsDisplay = true } }
    var cornerRadius: CGFloat = 10 { didSet { needsDisplay = true } }

    override var isFlipped: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill(using: .copy)

        let rect = bounds.insetBy(dx: thickness / 2, dy: thickness / 2)
        let r = cornerRadius > 0 ? cornerRadius + thickness / 2 : 0
        let path = NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r)
        path.lineWidth = thickness
        color.setStroke()
        path.stroke()
    }
}

/// A transparent, click-through overlay window that sits around the focused window.
final class BorderWindow: NSWindow {
    let borderView = BorderView()

    init() {
        super.init(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        contentView = borderView
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Position the border around `target` (Cocoa coordinates).
    func show(around target: CGRect) {
        let t = borderView.thickness
        var frame = target.insetBy(dx: -t, dy: -t)

        // If the window fills the screen, pull the border back onto the screen
        // so it stays visible (it will overlap the window edge slightly).
        if let screen = NSScreen.screens.first(where: { $0.frame.intersects(target) }) {
            frame = frame.intersection(screen.frame)
        }
        guard !frame.isEmpty else { hide(); return }

        if self.frame != frame {
            setFrame(frame, display: true)
        }
        if !isVisible { orderFrontRegardless() }
    }

    func hide() {
        if isVisible { orderOut(nil) }
    }
}
