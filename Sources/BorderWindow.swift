import Cocoa

/// Draws a rounded-rectangle outline, optionally with a soft glow around it.
final class BorderView: NSView {
    var color: NSColor = .systemBlue { didSet { needsDisplay = true } }
    var thickness: CGFloat = 5 { didSet { needsDisplay = true } }
    var cornerRadius: CGFloat = 10 { didSet { needsDisplay = true } }
    /// Blur radius of the glow in points; 0 = no glow.
    var glow: CGFloat = 16 { didSet { needsDisplay = true } }
    /// Centerline of the outline, in this view's coordinates.
    var ringRect: CGRect = .zero { didSet { if ringRect != oldValue { needsDisplay = true } } }

    override var isFlipped: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill(using: .copy)
        guard !ringRect.isEmpty, let ctx = NSGraphicsContext.current?.cgContext else { return }

        let r = cornerRadius > 0 ? cornerRadius + thickness / 2 : 0
        let path = NSBezierPath(roundedRect: ringRect, xRadius: r, yRadius: r)
        path.lineWidth = thickness
        color.setStroke()

        if glow > 0 {
            // A wide, faint pass plus a tighter, brighter one gives a natural glow.
            for (blur, alpha) in [(glow, 0.9), (glow / 2.5, 1.0)] {
                ctx.saveGState()
                ctx.setShadow(offset: .zero, blur: blur,
                              color: color.withAlphaComponent(color.alphaComponent * alpha).cgColor)
                path.stroke()
                ctx.restoreGState()
            }
        }
        path.stroke()   // crisp line on top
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

    /// AppKit normally nudges windows so they don't overlap the menu bar.
    /// For a window near the top of the screen, our frame (which extends past
    /// the target for the line and glow) reaches into the menu bar, so AppKit
    /// would push the whole border down by about the menu bar's height.
    /// The overlay must sit exactly where we put it, so opt out.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    /// Position the border around `target` (Cocoa coordinates).
    func show(around target: CGRect) {
        let t = borderView.thickness
        let pad = t / 2 + borderView.glow * 1.5   // room for the glow to fade out

        // The outline's centerline sits half a line-width outside the window.
        var ring = target.insetBy(dx: -t / 2, dy: -t / 2)
        var frame = ring.insetBy(dx: -pad, dy: -pad)

        // If the window fills the screen, pull the line back onto the screen
        // so it stays visible (it will overlap the window edge slightly).
        if let screen = NSScreen.screens.first(where: { $0.frame.intersects(target) }) {
            ring = ring.intersection(screen.frame.insetBy(dx: t / 2, dy: t / 2))
            frame = frame.intersection(screen.frame)
        }
        guard !frame.isEmpty, !ring.isEmpty else { hide(); return }

        if self.frame != frame {
            setFrame(frame, display: false)
        }
        borderView.ringRect = ring.offsetBy(dx: -frame.minX, dy: -frame.minY)
        if !isVisible { orderFrontRegardless() }
    }

    func hide() {
        if isVisible { orderOut(nil) }
    }
}
