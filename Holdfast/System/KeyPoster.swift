import AppKit
import Carbon.HIToolbox

/// Everything that presses keys goes through this, so tests can record instead of typing.
protocol KeySink: AnyObject {
    func press(_ combo: KeyCombo)
    func type(_ text: String)
    func mediaKey(_ key: Int32)
    /// Pixels. Positive shows what is above.
    func scroll(_ pixels: Int32)
}

enum MediaKey {
    static let volumeUp: Int32 = 0, volumeDown: Int32 = 1, brightnessUp: Int32 = 2, brightnessDown: Int32 = 3
    static let mute: Int32 = 7, play: Int32 = 16, next: Int32 = 17, previous: Int32 = 18
    static let keyLightUp: Int32 = 21, keyLightDown: Int32 = 22
}

final class KeyPoster: KeySink {
    /// Marks our own events so the event tap leaves them alone.
    static let marker: Int64 = 0x484F_4C44

    private let source: CGEventSource? = {
        let s = CGEventSource(stateID: .privateState)
        s?.userData = KeyPoster.marker
        return s
    }()

    func press(_ combo: KeyCombo) {
        let code = combo.char.flatMap(KeyMap.shared.code(for:)) ?? combo.code
        var flags = Self.flags(combo.mods)
        // Arrows carry these two bits on a real keyboard, and the desktop shortcuts look for them.
        if (KeyCode.left...KeyCode.up).contains(code) { flags.formUnion([.maskSecondaryFn, .maskNumericPad]) }
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { return }
            // Set the flags outright: the hold key is physically down and must not leak in.
            e.flags = flags
            e.post(tap: .cgSessionEventTap)
        }
    }

    func type(_ text: String) {
        let units = Array(text.utf16)
        var i = 0
        while i < units.count {
            var end = min(i + 18, units.count)
            // Do not cut an emoji in half.
            if end < units.count, UTF16.isLeadSurrogate(units[end - 1]) { end -= 1 }
            let part = Array(units[i..<end])
            for down in [true, false] {
                guard let e = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down) else { return }
                e.flags = []
                e.keyboardSetUnicodeString(stringLength: part.count, unicodeString: part)
                e.post(tap: .cgSessionEventTap)
            }
            i = end
        }
    }

    func mediaKey(_ key: Int32) {
        for state in [0xA, 0xB] {
            let e = NSEvent.otherEvent(with: .systemDefined, location: .zero,
                                       modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)),
                                       timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                                       data1: Int(key) << 16 | state << 8, data2: -1)
            let cg = e?.cgEvent
            cg?.setIntegerValueField(.eventSourceUserData, value: Self.marker)
            cg?.post(tap: .cgSessionEventTap)
        }
    }

    func scroll(_ pixels: Int32) {
        let e = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 1, wheel1: pixels, wheel2: 0, wheel3: 0)
        e?.flags = []
        e?.post(tap: .cgSessionEventTap)
    }

    static func flags(_ m: ModSet) -> CGEventFlags {
        var f: CGEventFlags = []
        if m.contains(.command) { f.insert(.maskCommand) }
        if m.contains(.option) { f.insert(.maskAlternate) }
        if m.contains(.control) { f.insert(.maskControl) }
        if m.contains(.shift) { f.insert(.maskShift) }
        return f
    }
}

/// Finds which key prints a character on the current keyboard layout, so Cmd-Z is right on AZERTY too.
final class KeyMap {
    static let shared = KeyMap()
    private var codes: [String: UInt16] = [:]
    private var layoutID = ""

    func code(for char: String) -> UInt16? {
        refresh()
        return codes[char.lowercased()]
    }

    private func refresh() {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let idRef = TISGetInputSourceProperty(source, kTISPropertyInputSourceID),
              let dataRef = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return }
        let id = Unmanaged<CFString>.fromOpaque(idRef).takeUnretainedValue() as String
        guard id != layoutID else { return }
        layoutID = id
        codes = [:]
        let data = Unmanaged<CFData>.fromOpaque(dataRef).takeUnretainedValue() as Data
        data.withUnsafeBytes { raw in
            guard let layout = raw.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return }
            for code in UInt16(0)..<UInt16(51) {
                var dead: UInt32 = 0, length = 0
                var chars = [UniChar](repeating: 0, count: 4)
                let ok = UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), 0, UInt32(LMGetKbdType()),
                                        OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &length, &chars)
                guard ok == noErr, length > 0 else { continue }
                let s = String(utf16CodeUnits: chars, count: length).lowercased()
                if codes[s] == nil { codes[s] = code }
            }
        }
    }
}
