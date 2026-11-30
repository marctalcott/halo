import Cocoa
import ApplicationServices

/// Watches which window has focus (via the Accessibility API) and reports
/// its frame whenever focus changes or the window moves/resizes.
final class FocusTracker {
    /// Called on the main thread with the focused window's frame in
    /// Cocoa screen coordinates (bottom-left origin), or nil to hide.
    var onChange: ((CGRect?) -> Void)?

    private var observer: AXObserver?
    private var observedPid: pid_t = 0
    private var observedApp: AXUIElement?
    private var observedWindow: AXUIElement?
    private var fallbackTimer: Timer?
    private let ownPid = ProcessInfo.processInfo.processIdentifier

    private let appNotifications: [String] = [
        kAXFocusedWindowChangedNotification,
        kAXMainWindowChangedNotification,
        kAXWindowCreatedNotification,
        kAXApplicationHiddenNotification,
        kAXApplicationShownNotification,
        kAXWindowMovedNotification,
        kAXWindowResizedNotification,
    ]
    private let windowNotifications: [String] = [
        kAXWindowMovedNotification,
        kAXWindowResizedNotification,
        kAXWindowMiniaturizedNotification,
        kAXWindowDeminiaturizedNotification,
        kAXUIElementDestroyedNotification,
    ]

    func start() {
        let nc = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.activeSpaceDidChangeNotification,
        ]
        for name in names {
            nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.refresh()
            }
        }
        // Screen layout changes (monitors plugged in, resolution changes).
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in self?.refresh() }

        // Safety net for anything the notifications miss (some apps don't
        // emit every AX event). Cheap: one AX query every 0.3 s.
        fallbackTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        refresh()
    }

    func stop() {
        fallbackTimer?.invalidate()
        fallbackTimer = nil
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        detach()
        onChange?(nil)
    }

    // MARK: - Core

    func refresh() {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ownPid else {
            onChange?(nil)
            return
        }
        attach(to: app.processIdentifier)

        guard let appEl = observedApp, !app.isHidden,
              let window = Self.copyElement(appEl, kAXFocusedWindowAttribute) else {
            setObservedWindow(nil)
            onChange?(nil)
            return
        }
        setObservedWindow(window)
        onChange?(Self.visibleFrame(of: window))
    }

    fileprivate func handle(_ notification: String) {
        refresh()
    }

    // MARK: - Observer management

    private func attach(to pid: pid_t) {
        if pid == observedPid, observer != nil { return }
        detach()

        var obs: AXObserver?
        let callback: AXObserverCallback = { _, _, notification, refcon in
            guard let refcon else { return }
            let tracker = Unmanaged<FocusTracker>.fromOpaque(refcon).takeUnretainedValue()
            tracker.handle(notification as String)
        }
        guard AXObserverCreate(pid, callback, &obs) == .success, let obs else { return }

        let appEl = AXUIElementCreateApplication(pid)
        for n in appNotifications {
            AXObserverAddNotification(obs, appEl, n as CFString, refcon)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(obs), .defaultMode)

        observer = obs
        observedPid = pid
        observedApp = appEl
    }

    private func detach() {
        setObservedWindow(nil)
        if let obs = observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(obs), .defaultMode)
        }
        observer = nil
        observedApp = nil
        observedPid = 0
    }

    private func setObservedWindow(_ window: AXUIElement?) {
        if let old = observedWindow, let w = window, CFEqual(old, w) { return }
        if let obs = observer, let old = observedWindow {
            for n in windowNotifications { AXObserverRemoveNotification(obs, old, n as CFString) }
        }
        observedWindow = window
        if let obs = observer, let w = window {
            for n in windowNotifications { AXObserverAddNotification(obs, w, n as CFString, refcon) }
        }
    }

    private var refcon: UnsafeMutableRawPointer {
        Unmanaged.passUnretained(self).toOpaque()
    }

    // MARK: - AX helpers

    private static func copyElement(_ el: AXUIElement, _ attr: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func bool(_ el: AXUIElement, _ attr: String) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &value) == .success else { return false }
        return (value as? Bool) ?? false
    }

    /// Frame of the window in Cocoa coordinates, or nil if it shouldn't get a border.
    private static func visibleFrame(of window: AXUIElement) -> CGRect? {
        if bool(window, kAXMinimizedAttribute) { return nil }
        if bool(window, "AXFullScreen") { return nil }

        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posRef, let sizeRef else { return nil }

        var pos = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(posRef as! AXValue, .cgPoint, &pos)
        AXValueGetValue(sizeRef as! AXValue, .cgSize, &size)
        if size.width < 40 || size.height < 40 { return nil }

        // AX uses a top-left origin relative to the primary screen;
        // Cocoa uses bottom-left. Flip using the primary screen's height.
        guard let primary = NSScreen.screens.first else { return nil }
        let y = primary.frame.height - pos.y - size.height
        return CGRect(x: pos.x, y: y, width: size.width, height: size.height)
    }
}
