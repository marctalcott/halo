// Generates Resources/AppIcon.icns.
// Usage (from the project folder): swift tools/make-icon.swift
import Cocoa

func renderIcon(size px: Int) -> Data {
    let s = CGFloat(px) / 1024.0   // design on a 1024 grid, scale to output
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: s, y: s)

    // --- Background tile (standard macOS icon grid: 824pt tile, 100pt margin) ---
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28,
                  color: NSColor.black.withAlphaComponent(0.35).cgColor)
    NSColor.black.setFill()
    tilePath.fill()
    ctx.restoreGState()

    ctx.saveGState()
    tilePath.addClip()
    NSGradient(colors: [
        NSColor(srgbRed: 0.16, green: 0.20, blue: 0.36, alpha: 1),
        NSColor(srgbRed: 0.05, green: 0.07, blue: 0.15, alpha: 1),
    ])!.draw(in: tile, angle: -90)
    ctx.restoreGState()

    // --- The window ---
    let win = CGRect(x: 262, y: 300, width: 500, height: 400)
    let winRadius: CGFloat = 44

    // Halo glow (several soft passes for a rich glow)
    let haloColor = NSColor(srgbRed: 0.25, green: 0.62, blue: 1.0, alpha: 1)
    let haloRect = win.insetBy(dx: -22, dy: -22)
    let haloPath = NSBezierPath(roundedRect: haloRect, xRadius: winRadius + 22, yRadius: winRadius + 22)
    haloPath.lineWidth = 22
    for (blur, alpha) in [(70.0, 0.9), (35.0, 0.9), (12.0, 1.0)] {
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: blur, color: haloColor.withAlphaComponent(alpha).cgColor)
        haloColor.setStroke()
        haloPath.stroke()
        ctx.restoreGState()
    }
    // Bright core of the ring
    let core = NSBezierPath(roundedRect: haloRect, xRadius: winRadius + 22, yRadius: winRadius + 22)
    core.lineWidth = 8
    NSColor(srgbRed: 0.75, green: 0.90, blue: 1.0, alpha: 1).setStroke()
    core.stroke()

    // Window body
    let winPath = NSBezierPath(roundedRect: win, xRadius: winRadius, yRadius: winRadius)
    ctx.saveGState()
    winPath.addClip()
    NSGradient(colors: [
        NSColor(srgbRed: 0.97, green: 0.97, blue: 0.99, alpha: 1),
        NSColor(srgbRed: 0.86, green: 0.88, blue: 0.93, alpha: 1),
    ])!.draw(in: win, angle: -90)

    // Title bar
    let bar = CGRect(x: win.minX, y: win.maxY - 78, width: win.width, height: 78)
    NSColor(srgbRed: 0.80, green: 0.82, blue: 0.88, alpha: 1).setFill()
    bar.fill()
    ctx.restoreGState()

    // Traffic lights
    let dots: [NSColor] = [
        NSColor(srgbRed: 1.00, green: 0.37, blue: 0.34, alpha: 1),
        NSColor(srgbRed: 1.00, green: 0.74, blue: 0.18, alpha: 1),
        NSColor(srgbRed: 0.16, green: 0.79, blue: 0.25, alpha: 1),
    ]
    for (i, c) in dots.enumerated() {
        c.setFill()
        let d: CGFloat = 30
        NSBezierPath(ovalIn: CGRect(x: win.minX + 38 + CGFloat(i) * 46, y: bar.midY - d / 2,
                                    width: d, height: d)).fill()
    }

    // Content lines
    NSColor(srgbRed: 0.68, green: 0.71, blue: 0.80, alpha: 1).setFill()
    let lines: [CGFloat] = [380, 300, 340, 220]
    for (i, w) in lines.enumerated() {
        let y = bar.minY - 62 - CGFloat(i) * 58
        NSBezierPath(roundedRect: CGRect(x: win.minX + 50, y: y, width: w, height: 24),
                     xRadius: 12, yRadius: 12).fill()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let root = URL(fileURLWithPath: fm.currentDirectoryPath)
let iconset = root.appendingPathComponent("build/AppIcon.iconset")
try? fm.removeItem(at: iconset)
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)

for base in [16, 32, 128, 256, 512] {
    try renderIcon(size: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try renderIcon(size: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try fm.createDirectory(at: root.appendingPathComponent("Resources"), withIntermediateDirectories: true)

let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", root.appendingPathComponent("Resources/AppIcon.icns").path]
try p.run()
p.waitUntilExit()
print(p.terminationStatus == 0 ? "Wrote Resources/AppIcon.icns" : "iconutil failed")
