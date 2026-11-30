import Cocoa
import Carbon.HIToolbox

/// A keyboard shortcut: a key plus modifier keys.
struct Shortcut: Codable, Equatable {
    var keyCode: Int
    var modifiers: UInt      // NSEvent.ModifierFlags raw value
    var keyLabel: String     // what to show for the key, e.g. "B" or "F5"

    static let `default` = Shortcut(
        keyCode: kVK_ANSI_B,
        modifiers: NSEvent.ModifierFlags([.control, .option, .command]).rawValue,
        keyLabel: "B")

    var flags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifiers) }

    /// Modifiers in the format the Carbon hotkey API expects.
    var carbonModifiers: Int {
        var m = 0
        if flags.contains(.command) { m |= cmdKey }
        if flags.contains(.option) { m |= optionKey }
        if flags.contains(.control) { m |= controlKey }
        if flags.contains(.shift) { m |= shiftKey }
        return m
    }

    /// e.g. "⌃⌥⌘B"
    var display: String {
        var s = ""
        if flags.contains(.control) { s += "⌃" }
        if flags.contains(.option) { s += "⌥" }
        if flags.contains(.shift) { s += "⇧" }
        if flags.contains(.command) { s += "⌘" }
        return s + keyLabel
    }

    static let functionKeys: Set<Int> = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8,
        kVK_F9, kVK_F10, kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15,
        kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]

    private static let specialNames: [Int: String] = [
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5",
        kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10",
        kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15",
        kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫",
        kVK_ForwardDelete: "⌦", kVK_Escape: "⎋",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
    ]

    static func label(for event: NSEvent) -> String {
        if let name = specialNames[Int(event.keyCode)] { return name }
        let chars = event.characters(byApplyingModifiers: [])?.uppercased() ?? ""
        return chars.isEmpty ? "Key \(event.keyCode)" : chars
    }
}

/// A small window that captures the next key combination the user presses.
final class ShortcutRecorder: NSObject, NSWindowDelegate {
    private var panel: NSPanel?
    private var monitor: Any?
    private var completion: ((Shortcut?) -> Void)?
    private let hint = NSTextField(wrappingLabelWithString: "")

    private let defaultHint = "Use ⌘, ⌃ or ⌥ together with a key (or an F-key on its own).\nPress Esc to cancel."

    /// Shows the recorder. `completion` gets the new shortcut, or nil if cancelled.
    func begin(completion: @escaping (Shortcut?) -> Void) {
        if let panel {
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
            return
        }
        self.completion = completion

        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 130),
                        styleMask: [.titled, .closable], backing: .buffered, defer: false)
        p.title = "Halo Keyboard Shortcut"
        p.isReleasedWhenClosed = false
        p.level = .floating
        p.delegate = self

        let title = NSTextField(labelWithString: "Press the new shortcut now")
        title.font = .boldSystemFont(ofSize: 15)
        title.alignment = .center
        hint.stringValue = defaultHint
        hint.textColor = .secondaryLabelColor
        hint.alignment = .center

        let stack = NSStackView(views: [title, hint])
        stack.orientation = .vertical
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        p.contentView = stack

        panel = p
        p.center()
        NSApp.activate(ignoringOtherApps: true)
        p.makeKeyAndOrderFront(nil)

        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.panel else { return event }
            self.handle(event)
            return nil
        }
    }

    private func handle(_ event: NSEvent) {
        let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let code = Int(event.keyCode)

        if code == kVK_Escape && mods.isEmpty {
            finish(nil, closePanel: true)
            return
        }
        let hasMainModifier = !mods.intersection([.command, .option, .control]).isEmpty
        if !hasMainModifier && !Shortcut.functionKeys.contains(code) {
            hint.stringValue = "That needs ⌘, ⌃ or ⌥ too (so it doesn't block normal typing).\nPress Esc to cancel."
            NSSound.beep()
            return
        }
        finish(Shortcut(keyCode: code, modifiers: mods.rawValue, keyLabel: Shortcut.label(for: event)),
               closePanel: true)
    }

    func windowWillClose(_ notification: Notification) {
        finish(nil, closePanel: false)   // closed with the red button = cancel
    }

    private func finish(_ result: Shortcut?, closePanel: Bool) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        let p = panel
        panel = nil
        p?.delegate = nil
        if closePanel { p?.close() }
        let done = completion
        completion = nil
        done?(result)
    }
}
