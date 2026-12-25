import AppKit

/// What the indicator shows while a slider moves.
enum SliderReading: Equatable {
    case level(Double)
    /// How far we moved from where the finger started, in steps, and which way the last one went.
    case steps(Int, caption: String, going: Int = 0)
    case apps([AppIcon], selected: Int)
}

struct AppIcon: Equatable, Identifiable {
    var id: pid_t
    var name: String
    var image: NSImage?
    static func == (a: AppIcon, b: AppIcon) -> Bool { a.id == b.id }
}

struct SliderFeedback: Equatable {
    var reading: SliderReading
    var ticks = 0
    /// Just ran into the end.
    var bumped = false
}

@MainActor
protocol SliderDriver: AnyObject {
    func begin() -> SliderFeedback
    func move(_ mm: Double) -> SliderFeedback?
    func end()
}

/// Volume, brightness and keyboard light.
@MainActor
final class LevelSlider: SliderDriver {
    private let control: LevelControl
    private let travel: Double
    private let fallback: (Bool) -> Void
    private var value = 0.5
    private var written = 0.5
    private var direct = true
    private var spare = 0.0
    private var atEnd = false

    /// `travel` is how many millimetres cover the whole range.
    init(_ control: LevelControl, travel: Double, fallback: @escaping (_ up: Bool) -> Void) {
        self.control = control
        self.travel = travel
        self.fallback = fallback
    }

    func begin() -> SliderFeedback {
        if let v = control.read() { value = min(1, max(0, v)) } else { direct = false }
        written = value
        atEnd = value <= 0 || value >= 1
        return SliderFeedback(reading: direct ? .level(value) : .steps(0, caption: "Level"))
    }

    func move(_ mm: Double) -> SliderFeedback? {
        guard direct else {
            // Displays and speakers without a readable level still answer to the media keys.
            spare += mm
            let step = travel / 16
            let n = Int(spare / step)
            guard n != 0 else { return nil }
            spare -= Double(n) * step
            for _ in 0..<abs(n) { fallback(n > 0) }
            return SliderFeedback(reading: .steps(n, caption: "Level", going: n.signum()), ticks: 1)
        }
        let before = value
        value = min(1, max(0, value + mm / travel))
        let end = value <= 0 || value >= 1
        let bumped = end && !atEnd
        atEnd = end
        if abs(value - written) >= 0.004 || (end && written != value) {
            if !control.write(value) { direct = false }
            written = value
        }
        let ticks = abs(Int((value * 20).rounded(.down)) - Int((before * 20).rounded(.down)))
        return SliderFeedback(reading: .level(value), ticks: bumped ? 0 : ticks, bumped: bumped)
    }

    func end() {}
}

/// One action every few millimetres: tabs, zoom, undo, desktops, custom.
@MainActor
final class StepSlider: SliderDriver {
    private let step: Double
    private let minGap: Double
    private let caption: (_ total: Int, _ going: Int) -> String
    private let fire: (Bool) -> Void
    private var spare = 0.0
    private var total = 0
    private var lastFire = -1.0
    var now: () -> Double = { ProcessInfo.processInfo.systemUptime }

    init(step: Double, minGap: Double = 0, caption: @escaping (_ total: Int, _ going: Int) -> String, fire: @escaping (_ up: Bool) -> Void) {
        self.step = step
        self.minGap = minGap
        self.caption = caption
        self.fire = fire
    }

    func begin() -> SliderFeedback { SliderFeedback(reading: .steps(0, caption: caption(0, 0))) }

    func move(_ mm: Double) -> SliderFeedback? {
        // Turning round should answer at once instead of first undoing the leftover distance.
        if spare != 0, mm != 0, (spare > 0) != (mm > 0) { spare = 0 }
        spare += mm
        var ticks = 0, going = 0
        while abs(spare) >= step {
            if minGap > 0, now() - lastFire < minGap {
                spare = spare > 0 ? min(spare, step) : max(spare, -step)
                break
            }
            let up = spare > 0
            spare += up ? -step : step
            fire(up)
            lastFire = now()
            going = up ? 1 : -1
            total += going
            ticks += 1
        }
        return ticks > 0 ? SliderFeedback(reading: .steps(total, caption: caption(total, going), going: going), ticks: ticks) : nil
    }

    func end() {}
}

/// Smooth scrolling that keeps gliding a moment after the finger lifts.
@MainActor
final class ScrollSlider: SliderDriver {
    private let keys: KeySink
    private let speed: Double
    private let natural: Bool
    private var spare = 0.0
    private var velocity = 0.0
    private var glide: Timer?
    private var moved = 0.0

    init(keys: KeySink, speed: Double, natural: Bool) {
        self.keys = keys
        self.speed = speed
        self.natural = natural
    }

    func begin() -> SliderFeedback {
        glide?.invalidate()
        return SliderFeedback(reading: .steps(0, caption: "Scroll"))
    }

    func move(_ mm: Double) -> SliderFeedback? {
        let px = mm * 16 * speed * (natural ? -1 : 1)
        velocity = velocity * 0.6 + px * 0.4
        send(px)
        let before = Int(moved / 6)
        moved += mm
        let ticks = abs(Int(moved / 6) - before)
        return SliderFeedback(reading: .steps(Int(moved / 6), caption: "Scroll", going: mm > 0 ? 1 : -1), ticks: ticks)
    }

    private func send(_ px: Double) {
        spare += px
        let whole = spare.rounded(.towardZero)
        spare -= whole
        if whole != 0 { keys.scroll(Int32(whole)) }
    }

    func end() {
        guard abs(velocity) > 2 else { return }
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self, abs(self.velocity) > 0.6 else { return timer.invalidate() }
                self.velocity *= 0.92
                self.send(self.velocity)
            }
        }
        RunLoop.main.add(t, forMode: .common)
        glide = t
    }

    func stopGlide() { glide?.invalidate() }
}

/// Slide along the running apps, lift to go there.
@MainActor
final class AppSlider: SliderDriver {
    private let apps: [NSRunningApplication]
    private let icons: [AppIcon]
    private let step: Double
    private var spare = 0.0
    private var index = 0
    private let choose: (NSRunningApplication) -> Void

    init(step: Double, choose: @escaping (NSRunningApplication) -> Void) {
        self.step = step
        self.choose = choose
        apps = Array(AppSwitcher.shared.recent().prefix(9))
        icons = apps.map { AppIcon(id: $0.processIdentifier, name: $0.localizedName ?? "App", image: $0.icon) }
    }

    func begin() -> SliderFeedback { SliderFeedback(reading: .apps(icons, selected: 0)) }

    func move(_ mm: Double) -> SliderFeedback? {
        guard !apps.isEmpty else { return nil }
        spare += mm
        let n = Int(spare / step)
        guard n != 0 else { return nil }
        spare -= Double(n) * step
        // From the first app, either direction starts moving along the list.
        let next = index == 0 && n < 0 ? min(apps.count - 1, -n) : min(apps.count - 1, max(0, index + n))
        let bumped = next == index
        index = next
        return SliderFeedback(reading: .apps(icons, selected: index), ticks: bumped ? 0 : 1, bumped: bumped)
    }

    func end() {
        if index > 0, index < apps.count { choose(apps[index]) }
    }
}

/// Who should skip when the slider moves, and how.
enum SkipTarget: Equatable {
    /// Music, Spotify and TV: move the place by exact seconds.
    case player(String)
    case quickTime
    case keys(back: KeyCombo, ahead: KeyCombo, seconds: Int?)

    static let arrows = SkipTarget.keys(back: KeyCombo(code: KeyCode.left), ahead: KeyCombo(code: KeyCode.right), seconds: nil)
    static let videoApps: Set<String> = ["com.colliderli.iina", "io.mpv", "tv.plex.desktop", "com.firecore.infuse",
                                         "com.movist.MovistPro", "com.Eltima.ElmediaPlayer"]

    /// What is in front wins. Music in the background is only reached when the app in front plays nothing itself.
    static func pick(front: String?, running: Set<String>, frontIsBrowser: Bool) -> SkipTarget {
        switch front {
        case "com.apple.Music": return .player("Music")
        case "com.spotify.client": return .player("Spotify")
        case "com.apple.TV": return .player("TV")
        case "com.apple.QuickTimePlayerX": return .quickTime
        case "org.videolan.vlc":
            // Plain arrows do nothing in VLC on the Mac.
            return .keys(back: KeyCombo(code: KeyCode.left, [.command, .option]),
                         ahead: KeyCombo(code: KeyCode.right, [.command, .option]), seconds: 10)
        default:
            if frontIsBrowser || videoApps.contains(front ?? "") { return .arrows }
            if running.contains("com.spotify.client") { return .player("Spotify") }
            if running.contains("com.apple.Music") { return .player("Music") }
            return .arrows
        }
    }

    /// How far one step goes, when that is known.
    var seconds: Int? {
        switch self {
        case .player, .quickTime: return 5
        case .keys(_, _, let s): return s
        }
    }

    func caption(total: Int, going: Int) -> String {
        guard going != 0 else { return "Slide to skip" }
        guard let seconds else { return going > 0 ? "Ahead" : "Back" }
        if total == 0 { return "Where you started" }
        return "\(abs(total) * seconds) s \(total < 0 ? "back" : "ahead")"
    }

    /// The script that moves the place, for apps that have one.
    func script(by seconds: Int) -> String? {
        switch self {
        case .player(let app): return "tell application \"\(app)\" to set player position to (player position + (\(seconds)))"
        case .quickTime:
            return "tell application \"QuickTime Player\" to tell document 1 to set current time to (current time + (\(seconds)))"
        case .keys: return nil
        }
    }
}

/// Is this app a web browser? It has to open both web links and web pages, which rules out terminals and editors.
enum BrowserCheck {
    static func isBrowser(_ app: NSRunningApplication?) -> Bool {
        guard let app else { return false }
        let id = app.bundleIdentifier ?? ""
        // Web pages saved as apps, such as YouTube in the Dock.
        if ["com.apple.Safari.WebApp", "com.google.Chrome.app", "com.brave.Browser.app", "com.microsoft.edgemac.app"].contains(where: id.hasPrefix) {
            return true
        }
        return app.bundleURL.flatMap { Bundle(url: $0) }.map { isBrowser(info: $0.infoDictionary ?? [:]) } ?? false
    }

    static func isBrowser(info: [String: Any]) -> Bool {
        let schemes = (info["CFBundleURLTypes"] as? [[String: Any]] ?? []).flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        let pages = (info["CFBundleDocumentTypes"] as? [[String: Any]] ?? []).contains { t in
            (t["LSItemContentTypes"] as? [String] ?? []).contains("public.html")
                || (t["CFBundleTypeExtensions"] as? [String] ?? []).contains("html")
        }
        return pages && schemes.contains { $0.lowercased() == "https" }
    }
}

@MainActor
final class TrackSeeker {
    let target: SkipTarget
    private let keys: KeySink
    private var pending = 0
    private var busy = false

    convenience init(keys: KeySink) {
        let front = AppSwitcher.shared.front
        self.init(keys: keys, target: .pick(front: front?.bundleIdentifier,
                                            running: Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)),
                                            frontIsBrowser: BrowserCheck.isBrowser(front)))
    }

    init(keys: KeySink, target: SkipTarget) {
        self.keys = keys
        self.target = target
    }

    func seek(forward: Bool) {
        if case .keys(let back, let ahead, _) = target { return keys.press(forward ? ahead : back) }
        pending += forward ? 5 : -5
        flush()
    }

    private func flush() {
        guard !busy, pending != 0, let script = target.script(by: pending) else { return }
        busy = true
        pending = 0
        Task { @MainActor in
            _ = await MacControl.output("/usr/bin/osascript", ["-e", script])
            busy = false
            flush()
        }
    }
}

/// Most apps zoom with Command and plus or minus. Adobe's timelines use the bare keys.
enum ZoomKeys {
    static func combo(closer: Bool, front: String?) -> KeyCombo {
        let bare = front.map { $0.hasPrefix("com.adobe.PremierePro") || $0.hasPrefix("com.adobe.AfterEffects") } ?? false
        return KeyCombo(closer ? "=" : "-", bare ? [] : .command)
    }
}

@MainActor
enum SliderFactory {
    static func needsPermission(_ s: SliderSlot) -> Bool {
        switch s.kind {
        case .volume, .brightness, .keyboardLight, .apps: return false
        case .custom: return ActionRunner.needsPermission(s.up) || ActionRunner.needsPermission(s.down)
        default: return true
        }
    }

    static func make(_ slot: SliderSlot, runner: ActionRunner, speed: Double) -> SliderDriver {
        let keys = runner.keys
        let travel = 58 / speed
        func level(_ c: LevelControl, _ up: Int32, _ down: Int32) -> SliderDriver {
            LevelSlider(c, travel: travel) { keys.mediaKey($0 ? up : down) }
        }
        func steps(_ mm: Double, gap: Double = 0, _ caption: @escaping (Int, Int) -> String, _ fire: @escaping (Bool) -> Void) -> SliderDriver {
            StepSlider(step: mm / speed, minGap: gap, caption: caption, fire: fire)
        }
        switch slot.kind {
        case .volume: return level(VolumeControl(), MediaKey.volumeUp, MediaKey.volumeDown)
        case .brightness: return level(BrightnessControl(), MediaKey.brightnessUp, MediaKey.brightnessDown)
        case .keyboardLight: return level(KeyboardLightControl(), MediaKey.keyLightUp, MediaKey.keyLightDown)
        case .scroll:
            let natural = UserDefaults.standard.object(forKey: "com.apple.swipescrolldirection") as? Bool ?? true
            return ScrollSlider(keys: keys, speed: speed, natural: natural)
        case .zoom:
            let front = AppSwitcher.shared.front?.bundleIdentifier
            return steps(7, { _, _ in "Zoom" }) { keys.press(ZoomKeys.combo(closer: $0, front: front)) }
        case .apps:
            return AppSlider(step: 8 / speed) { AppSwitcher.shared.activate($0) }
        case .tabs:
            return steps(9, { _, _ in "Tabs" }) { runner.run(.builtIn($0 ? .nextTab : .previousTab)) }
        case .desktops:
            return steps(18, gap: 0.3, { _, _ in "Desktops" }) { runner.run(.builtIn($0 ? .desktopRight : .desktopLeft)) }
        case .undoRedo:
            return steps(7, { n, _ in n < 0 ? "Undo" : n > 0 ? "Redo" : "Undo / redo" }) { runner.run(.builtIn($0 ? .redo : .undo)) }
        case .track:
            let seeker = TrackSeeker(keys: keys)
            return steps(6, { seeker.target.caption(total: $0, going: $1) }) { seeker.seek(forward: $0) }
        case .custom:
            let up = slot.up, down = slot.down
            return steps(10, { _, going in going == 0 ? "\(down.short) / \(up.short)" : (going < 0 ? down : up).short }) {
                runner.run($0 ? up : down)
            }
        }
    }
}
