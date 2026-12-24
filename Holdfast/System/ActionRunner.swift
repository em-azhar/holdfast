import AppKit

/// Turns an `Action` into something happening on the Mac.
@MainActor
final class ActionRunner {
    let keys: KeySink
    init(keys: KeySink) { self.keys = keys }

    func run(_ action: Action) {
        switch action {
        case .none: break
        case .builtIn(let b): run(b)
        case .keys(let k): keys.press(k)
        case .open(let path): open(path)
        case .link(let s):
            if let url = Self.url(from: s) { NSWorkspace.shared.open(url) }
        case .type(let t): keys.type(t)
        case .shortcut(let name):
            if !name.isEmpty { MacControl.run("/usr/bin/shortcuts", ["run", name]) }
        }
    }

    /// Accepts "example.com" as well as a full address, but nothing that is not a web, mail or app link.
    static func url(from s: String) -> URL? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if let u = URL(string: t), let scheme = u.scheme, !scheme.contains("."), scheme != "file" { return u }
        guard t.contains("."), !t.contains(" ") else { return nil }
        return URL(string: "https://" + t)
    }

    private func open(_ path: String) {
        guard !path.isEmpty else { return }
        let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        if path.hasSuffix(".app") {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        } else {
            NSWorkspace.shared.open(url)
        }
    }

    /// The shortcut a built-in action presses, if that is how it works.
    static func combo(for b: BuiltIn) -> KeyCombo? {
        switch b {
        case .shotArea: return KeyCombo(code: 21, [.command, .shift])
        case .shotScreen: return KeyCombo(code: 20, [.command, .shift])
        case .shotTools: return KeyCombo(code: 23, [.command, .shift])
        case .spotlight: return KeyCombo(code: KeyCode.space, .command)
        case .desktopLeft: return KeyCombo(code: KeyCode.left, .control)
        case .desktopRight: return KeyCombo(code: KeyCode.right, .control)
        case .copy: return KeyCombo("c", .command)
        case .paste: return KeyCombo("v", .command)
        case .cut: return KeyCombo("x", .command)
        case .undo: return KeyCombo("z", .command)
        case .redo: return KeyCombo("z", [.command, .shift])
        case .selectAll: return KeyCombo("a", .command)
        case .newTab: return KeyCombo("t", .command)
        case .closeTab: return KeyCombo("w", .command)
        case .reopenTab: return KeyCombo("t", [.command, .shift])
        case .nextTab: return KeyCombo(code: KeyCode.tab, .control)
        case .previousTab: return KeyCombo(code: KeyCode.tab, [.control, .shift])
        case .back: return KeyCombo("[", .command)
        case .forward: return KeyCombo("]", .command)
        case .reload: return KeyCombo("r", .command)
        case .minimize: return KeyCombo("m", .command)
        case .fullScreen: return KeyCombo("f", [.command, .control])
        default: return nil
        }
    }

    private func run(_ b: BuiltIn) {
        if let k = Self.combo(for: b) { return keys.press(k) }
        switch b {
        case .playPause: keys.mediaKey(MediaKey.play)
        case .nextTrack: keys.mediaKey(MediaKey.next)
        case .previousTrack: keys.mediaKey(MediaKey.previous)
        case .mute:
            let v = VolumeControl()
            if let m = v.muted { v.muted = !m } else { keys.mediaKey(MediaKey.mute) }
        case .volumeUp: nudge(VolumeControl(), 1.0 / 16, MediaKey.volumeUp)
        case .volumeDown: nudge(VolumeControl(), -1.0 / 16, MediaKey.volumeDown)
        case .brightnessUp: nudge(BrightnessControl(), 1.0 / 16, MediaKey.brightnessUp)
        case .brightnessDown: nudge(BrightnessControl(), -1.0 / 16, MediaKey.brightnessDown)
        case .sleepDisplay: MacControl.sleepDisplay()
        case .lockScreen:
            if !MacControl.lock() { keys.press(KeyCombo("q", [.command, .control])) }
        case .missionControl: MacControl.missionControl()
        case .appWindows: MacControl.appWindows()
        case .showDesktop: MacControl.showDesktop()
        case .lastApp: AppSwitcher.shared.last()
        default: break
        }
    }

    private func nudge(_ c: LevelControl, _ by: Double, _ fallback: Int32) {
        if let v = c.read(), c.write(min(1, max(0, v + by))) { return }
        keys.mediaKey(fallback)
    }

    /// Does this need the macOS permission?
    static func needsPermission(_ a: Action) -> Bool {
        switch a {
        case .keys, .type: return true
        case .builtIn(let b):
            return combo(for: b) != nil || [.playPause, .nextTrack, .previousTrack].contains(b)
        default: return false
        }
    }
}
