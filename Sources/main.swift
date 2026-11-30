import Cocoa
import ApplicationServices
import ServiceManagement
import Carbon.HIToolbox

// MARK: - Settings

enum Settings {
    private static let d = UserDefaults.standard

    static var enabled: Bool {
        get { d.object(forKey: "enabled") as? Bool ?? true }
        set { d.set(newValue, forKey: "enabled") }
    }
    static var thickness: CGFloat {
        get { d.object(forKey: "thickness") as? CGFloat ?? 5 }
        set { d.set(newValue, forKey: "thickness") }
    }
    static var cornerRadius: CGFloat {
        get { d.object(forKey: "cornerRadius") as? CGFloat ?? 10 }
        set { d.set(newValue, forKey: "cornerRadius") }
    }
    static var glow: CGFloat {
        get { d.object(forKey: "glow") as? CGFloat ?? 16 }
        set { d.set(newValue, forKey: "glow") }
    }
    /// The toggle shortcut, or nil if the user turned it off.
    static var shortcut: Shortcut? {
        get {
            if d.bool(forKey: "shortcutDisabled") { return nil }
            guard let data = d.data(forKey: "shortcut"),
                  let s = try? JSONDecoder().decode(Shortcut.self, from: data) else { return .default }
            return s
        }
        set {
            d.set(newValue == nil, forKey: "shortcutDisabled")
            if let newValue { d.set(try? JSONEncoder().encode(newValue), forKey: "shortcut") }
        }
    }
    static var color: NSColor {
        get {
            guard let data = d.data(forKey: "color"),
                  let c = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data)
            else { return .systemBlue }
            return c
        }
        set {
            let data = try? NSKeyedArchiver.archivedData(withRootObject: newValue, requiringSecureCoding: true)
            d.set(data, forKey: "color")
        }
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let border = BorderWindow()
    private let tracker = FocusTracker()
    private var permissionTimer: Timer?
    private var running = false
    private var toggleHotKey: HotKey?
    private let recorder = ShortcutRecorder()

    private let colors: [(String, NSColor)] = [
        ("Blue", .systemBlue), ("Red", .systemRed), ("Green", .systemGreen),
        ("Orange", .systemOrange), ("Yellow", .systemYellow), ("Purple", .systemPurple),
        ("Pink", .systemPink), ("Teal", .systemTeal), ("White", .white),
    ]
    private let thicknesses: [CGFloat] = [2, 3, 4, 5, 6, 8, 10, 14]
    private let radii: [(String, CGFloat)] = [
        ("Square", 0), ("Small (6)", 6), ("Medium (10)", 10), ("Large (16)", 16), ("Extra large (24)", 24),
    ]

    private let glows: [(String, CGFloat)] = [
        ("Off", 0), ("Subtle", 8), ("Medium", 16), ("Strong", 28),
    ]

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            if let img = NSImage(systemSymbolName: "square.dashed", accessibilityDescription: "Halo") {
                img.isTemplate = true
                button.image = img
            } else {
                button.title = "▢"
            }
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        applyStyle()
        tracker.onChange = { [weak self] frame in
            guard let self else { return }
            if let frame, Settings.enabled { self.border.show(around: frame) } else { self.border.hide() }
        }

        // Global shortcut that toggles the border (default ⌃⌥⌘B; changeable in the menu).
        if !registerHotKey(), let s = Settings.shortcut {
            NSLog("Halo: could not register shortcut \(s.display)")
        }

        enableLaunchAtLoginOnFirstRun()
        ensureAccessibilityThenStart()
    }

    /// Turn on Launch at Login automatically the first time the app runs from
    /// /Applications. After that, the menu toggle is the user's choice.
    private func enableLaunchAtLoginOnFirstRun() {
        let key = "didSetUpLaunchAtLogin"
        guard !UserDefaults.standard.bool(forKey: key),
              Bundle.main.bundlePath.hasPrefix("/Applications/") else { return }
        do {
            try SMAppService.mainApp.register()
            UserDefaults.standard.set(true, forKey: key)
        } catch {
            NSLog("Halo: could not enable launch at login: \(error)")
        }
    }

    // MARK: Permissions

    private func ensureAccessibilityThenStart() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if AXIsProcessTrustedWithOptions(opts) {
            startTracking()
            return
        }
        // Wait for the user to grant access in System Settings.
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] t in
            if AXIsProcessTrusted() {
                t.invalidate()
                self?.startTracking()
            }
        }
    }

    private func startTracking() {
        guard !running else { return }
        running = true
        if Settings.enabled { tracker.start() }
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if !AXIsProcessTrusted() {
            let warn = NSMenuItem(title: "⚠️ Grant Accessibility Access…", action: #selector(openAccessibilitySettings), keyEquivalent: "")
            warn.target = self
            menu.addItem(warn)
            menu.addItem(.separator())
        }

        let toggle = NSMenuItem(title: "Show Border", action: #selector(toggleEnabled), keyEquivalent: "")
        if let s = Settings.shortcut, s.keyLabel.count == 1 {
            toggle.keyEquivalent = s.keyLabel.lowercased()
            toggle.keyEquivalentModifierMask = s.flags
        }
        toggle.target = self
        toggle.state = Settings.enabled ? .on : .off
        menu.addItem(toggle)
        menu.addItem(.separator())

        // Color
        let colorMenu = NSMenu()
        let current = Settings.color
        var matched = false
        for (i, (name, color)) in colors.enumerated() {
            let item = NSMenuItem(title: name, action: #selector(pickColor(_:)), keyEquivalent: "")
            item.target = self
            item.tag = i
            item.image = swatch(color)
            if colorsMatch(current, color) { item.state = .on; matched = true }
            colorMenu.addItem(item)
        }
        colorMenu.addItem(.separator())
        let custom = NSMenuItem(title: "Custom…", action: #selector(pickCustomColor), keyEquivalent: "")
        custom.target = self
        custom.image = swatch(current)
        if !matched { custom.state = .on }
        colorMenu.addItem(custom)
        let colorItem = NSMenuItem(title: "Color", action: nil, keyEquivalent: "")
        colorItem.image = swatch(current)
        colorItem.submenu = colorMenu
        menu.addItem(colorItem)

        // Thickness
        let thickMenu = NSMenu()
        for t in thicknesses {
            let item = NSMenuItem(title: "\(Int(t)) pt", action: #selector(pickThickness(_:)), keyEquivalent: "")
            item.target = self
            item.tag = Int(t)
            item.state = Settings.thickness == t ? .on : .off
            thickMenu.addItem(item)
        }
        let thickItem = NSMenuItem(title: "Thickness", action: nil, keyEquivalent: "")
        thickItem.submenu = thickMenu
        menu.addItem(thickItem)

        // Corner radius
        let radiusMenu = NSMenu()
        for (name, r) in radii {
            let item = NSMenuItem(title: name, action: #selector(pickRadius(_:)), keyEquivalent: "")
            item.target = self
            item.tag = Int(r)
            item.state = Settings.cornerRadius == r ? .on : .off
            radiusMenu.addItem(item)
        }
        let radiusItem = NSMenuItem(title: "Corners", action: nil, keyEquivalent: "")
        radiusItem.submenu = radiusMenu
        menu.addItem(radiusItem)

        // Glow
        let glowMenu = NSMenu()
        for (name, g) in glows {
            let item = NSMenuItem(title: name, action: #selector(pickGlow(_:)), keyEquivalent: "")
            item.target = self
            item.tag = Int(g)
            item.state = Settings.glow == g ? .on : .off
            glowMenu.addItem(item)
        }
        let glowItem = NSMenuItem(title: "Glow", action: nil, keyEquivalent: "")
        glowItem.submenu = glowMenu
        menu.addItem(glowItem)

        menu.addItem(.separator())

        // Keyboard shortcut
        let keyMenu = NSMenu()
        let currentKey = NSMenuItem(title: "Toggle Border: \(Settings.shortcut?.display ?? "None")", action: nil, keyEquivalent: "")
        currentKey.isEnabled = false
        keyMenu.addItem(currentKey)
        keyMenu.addItem(.separator())
        let change = NSMenuItem(title: "Change Shortcut…", action: #selector(changeShortcut), keyEquivalent: "")
        change.target = self
        keyMenu.addItem(change)
        if Settings.shortcut != .default {
            let reset = NSMenuItem(title: "Reset to \(Shortcut.default.display)", action: #selector(resetShortcut), keyEquivalent: "")
            reset.target = self
            keyMenu.addItem(reset)
        }
        if Settings.shortcut != nil {
            let off = NSMenuItem(title: "Turn Off Shortcut", action: #selector(disableShortcut), keyEquivalent: "")
            off.target = self
            keyMenu.addItem(off)
        }
        let keyItem = NSMenuItem(title: "Keyboard Shortcut", action: nil, keyEquivalent: "")
        keyItem.submenu = keyMenu
        menu.addItem(keyItem)
        menu.addItem(.separator())

        let login = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Halo", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func toggleEnabled() {
        Settings.enabled.toggle()
        if Settings.enabled {
            if running { tracker.start() }
        } else {
            tracker.stop()
        }
    }

    @objc private func pickColor(_ sender: NSMenuItem) {
        Settings.color = colors[sender.tag].1
        applyStyle()
    }

    @objc private func pickCustomColor() {
        let panel = NSColorPanel.shared
        panel.color = Settings.color
        panel.showsAlpha = true
        panel.setTarget(self)
        panel.setAction(#selector(customColorChanged(_:)))
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    @objc private func customColorChanged(_ sender: NSColorPanel) {
        Settings.color = sender.color
        applyStyle()
    }

    @objc private func pickThickness(_ sender: NSMenuItem) {
        Settings.thickness = CGFloat(sender.tag)
        applyStyle()
    }

    @objc private func pickRadius(_ sender: NSMenuItem) {
        Settings.cornerRadius = CGFloat(sender.tag)
        applyStyle()
    }

    @objc private func pickGlow(_ sender: NSMenuItem) {
        Settings.glow = CGFloat(sender.tag)
        applyStyle()
    }

    /// (Re)registers the global toggle shortcut from Settings. Returns false on failure.
    @discardableResult
    private func registerHotKey() -> Bool {
        toggleHotKey = nil   // unregisters the old one
        guard let s = Settings.shortcut else { return true }
        toggleHotKey = HotKey(keyCode: s.keyCode, modifiers: s.carbonModifiers) { [weak self] in
            self?.toggleEnabled()
        }
        return toggleHotKey != nil
    }

    @objc private func changeShortcut() {
        toggleHotKey = nil   // so pressing the current shortcut gets recorded instead of firing
        recorder.begin { [weak self] newShortcut in
            guard let self else { return }
            guard let newShortcut else { self.registerHotKey(); return }   // cancelled
            let previous = Settings.shortcut
            Settings.shortcut = newShortcut
            if !self.registerHotKey() {
                Settings.shortcut = previous
                self.registerHotKey()
                let alert = NSAlert()
                alert.messageText = "Couldn't use \(newShortcut.display)"
                alert.informativeText = "macOS or another app has reserved that shortcut. Please try a different one."
                NSApp.activate(ignoringOtherApps: true)
                alert.runModal()
            }
        }
    }

    @objc private func resetShortcut() {
        Settings.shortcut = .default
        registerHotKey()
    }

    @objc private func disableShortcut() {
        Settings.shortcut = nil
        registerHotKey()
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't change Launch at Login"
            alert.informativeText = "\(error.localizedDescription)\n\nTip: move the app into /Applications first."
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    @objc private func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Helpers

    private func applyStyle() {
        border.borderView.color = Settings.color
        border.borderView.thickness = Settings.thickness
        border.borderView.cornerRadius = Settings.cornerRadius
        border.borderView.glow = Settings.glow
        if running && Settings.enabled { tracker.refresh() }
    }

    private func swatch(_ color: NSColor) -> NSImage {
        let img = NSImage(size: NSSize(width: 14, height: 14), flipped: false) { rect in
            color.setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 3, yRadius: 3).fill()
            NSColor.gray.withAlphaComponent(0.6).setStroke()
            NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 3, yRadius: 3).stroke()
            return true
        }
        return img
    }

    private func colorsMatch(_ a: NSColor, _ b: NSColor) -> Bool {
        guard let x = a.usingColorSpace(.sRGB), let y = b.usingColorSpace(.sRGB) else { return false }
        return abs(x.redComponent - y.redComponent) < 0.01
            && abs(x.greenComponent - y.greenComponent) < 0.01
            && abs(x.blueComponent - y.blueComponent) < 0.01
            && abs(x.alphaComponent - y.alphaComponent) < 0.01
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
