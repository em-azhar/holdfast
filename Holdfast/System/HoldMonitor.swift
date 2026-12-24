import AppKit

/// Watches the hold key and guards the pointer and clicks while the pad is in use.
///
/// With the macOS permission it uses an event tap. Without it, it can still read which
/// modifiers are down, so the parts of the app that need no permission keep working.
@MainActor
final class HoldMonitor {
    var spec = HoldSpec.standard { didSet { if spec != oldValue { evaluate(flags: currentFlags()) } } }
    var onHold: (Bool, _ clean: Bool) -> Void = { _, _ in }
    var shouldFreezePointer: () -> Bool = { false }
    /// Return true to keep the click away from the Mac.
    var onMouseDown: () -> Bool = { false }
    var onMouseUp: () -> Bool = { false }

    private(set) var held = false
    /// A normal key was pressed during the hold. Stay out of it until the modifiers are released.
    private var interrupted = false
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var poll: Timer?

    var hasTap: Bool { tap != nil }

    /// 27.3 split the old permission in two, so ask both ways. Neither call shows a prompt.
    static var trusted: Bool { AXIsProcessTrusted() || CGPreflightPostEventAccess() }

    /// Safe to call again and again. Picks up the permission as soon as it is given.
    func start() {
        if tap == nil, Self.trusted { installTap() }
        if let tap, !CGEvent.tapIsEnabled(tap: tap) { CGEvent.tapEnable(tap: tap, enable: true) }
        if tap == nil, poll == nil {
            let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.evaluate(flags: self.currentFlags())
                }
            }
            RunLoop.main.add(t, forMode: .common)
            poll = t
        }
    }

    func stop() {
        poll?.invalidate(); poll = nil
        removeTap()
        if held { held = false; onHold(false, false) }
        interrupted = false
    }

    private func installTap() {
        let kinds: [CGEventType] = [.flagsChanged, .keyDown, .mouseMoved, .leftMouseDown, .leftMouseUp, .leftMouseDragged,
                                    .rightMouseDown, .rightMouseUp, .rightMouseDragged]
        let mask = kinds.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let port = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                           eventsOfInterest: mask, callback: { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let me = Unmanaged<HoldMonitor>.fromOpaque(context).takeUnretainedValue()
            // The tap lives on the main run loop, so this is already the main thread.
            let keep = MainActor.assumeIsolated { me.handle(type, event) }
            return keep ? Unmanaged.passUnretained(event) : nil
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        tap = port
        source = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        poll?.invalidate()
        poll = nil
    }

    private func removeTap() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
    }

    /// Call now and then: if the permission was taken away, a dead tap must not linger.
    func checkHealth() {
        if tap != nil, !Self.trusted { removeTap() }
        start()
        catchMissedRelease()
    }

    /// A password field can swallow the key-up. Without this the pad would stay open.
    func catchMissedRelease() {
        guard held, tap != nil else { return }
        let anyModifier: UInt64 = 0x009E_0000
        if currentFlags() & anyModifier == 0, PhysicalModifier.pressed(flags: currentFlags()).isEmpty { evaluate(flags: 0) }
    }

    private func currentFlags() -> UInt64 {
        var f = CGEventSource.flagsState(.hidSystemState).rawValue
        // The left and right bits are not always filled in here, so read the keys themselves too.
        for (key, bit) in Self.modifierKeys where CGEventSource.keyState(.hidSystemState, key: key) { f |= bit }
        return f
    }

    private static let modifierKeys: [(CGKeyCode, UInt64)] = [
        (54, 0x10), (55, 0x08), (56, 0x02), (60, 0x04), (58, 0x20), (61, 0x40), (59, 0x01), (62, 0x2000),
    ]

    /// Returns false to drop the event.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            evaluate(flags: currentFlags())
            return true
        default: break
        }
        if event.getIntegerValueField(.eventSourceUserData) == KeyPoster.marker { return true }

        switch type {
        case .flagsChanged:
            evaluate(flags: event.flags.rawValue)
        case .keyDown:
            interrupt()
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged:
            return !shouldFreezePointer()
        case .leftMouseDown, .rightMouseDown:
            return !onMouseDown()
        case .leftMouseUp, .rightMouseUp:
            return !onMouseUp()
        default: break
        }
        return true
    }

    private func interrupt() {
        guard held else { return }
        interrupted = true
        held = false
        onHold(false, false)
    }

    func evaluate(flags: UInt64) {
        let pressed = PhysicalModifier.pressed(flags: flags)
        let match = spec.matches(pressed)
        if interrupted {
            // Wait for a full release so half a shortcut never opens the pad.
            if pressed.isEmpty { interrupted = false }
            return
        }
        if match, !held {
            held = true
            onHold(true, true)
        } else if !match, held {
            held = false
            // Adding another modifier means a shortcut is coming, not a finished gesture.
            onHold(false, pressed.isEmpty)
            if !pressed.isEmpty { interrupted = true }
        }
    }
}

/// Keeps the pointer in place while a finger works the pad.
@MainActor
final class PointerLock {
    private var anchor: CGPoint?

    /// Without this, putting the pointer back would block all input for a quarter of a second.
    private let source: CGEventSource? = {
        let s = CGEventSource(stateID: .combinedSessionState)
        s?.localEventsSuppressionInterval = 0
        return s
    }()

    var isOn: Bool { anchor != nil }

    func set(_ on: Bool) {
        if on, anchor == nil {
            anchor = CGEvent(source: nil)?.location
            CGAssociateMouseAndMouseCursorPosition(0)
        } else if !on, anchor != nil {
            hold()
            anchor = nil
            CGAssociateMouseAndMouseCursorPosition(1)
        }
    }

    /// Belt and braces: if the pointer slipped anyway, put it back.
    func hold() {
        guard let anchor, let now = CGEvent(source: nil)?.location else { return }
        if hypot(now.x - anchor.x, now.y - anchor.y) > 0.5 { CGWarpMouseCursorPosition(anchor) }
    }
}
