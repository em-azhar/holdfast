import AppKit

/// What the indicator shows while a slider moves.
enum SliderReading: Equatable {
    case level(Double)
    /// How far we moved from where the finger started, in steps.
    case steps(Int, caption: String)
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
            return SliderFeedback(reading: .steps(n, caption: "Level"), ticks: 1)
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
    private let caption: (Int) -> String
    private let fire: (Bool) -> Void
    private var spare = 0.0
    private var total = 0
    private var lastFire = -1.0
    var now: () -> Double = { ProcessInfo.processInfo.systemUptime }

    init(step: Double, minGap: Double = 0, caption: @escaping (Int) -> String, fire: @escaping (_ up: Bool) -> Void) {
        self.step = step
        self.minGap = minGap
        self.caption = caption
        self.fire = fire
    }

    func begin() -> SliderFeedback { SliderFeedback(reading: .steps(0, caption: caption(0))) }

    func move(_ mm: Double) -> SliderFeedback? {
        // Turning round should answer at once instead of first undoing the leftover distance.
        if spare != 0, mm != 0, (spare > 0) != (mm > 0) { spare = 0 }
        spare += mm
        var ticks = 0
        while abs(spare) >= step {
            if minGap > 0, now() - lastFire < minGap {
                spare = spare > 0 ? min(spare, step) : max(spare, -step)
                break
            }
            let up = spare > 0
            spare += up ? -step : step
            fire(up)
            lastFire = now()
            total += up ? 1 : -1
            ticks += 1
        }
        return ticks > 0 ? SliderFeedback(reading: .steps(total, caption: caption(total)), ticks: ticks) : nil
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
        return SliderFeedback(reading: .steps(Int(moved / 6), caption: "Scroll"), ticks: ticks)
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

/// Moves through a song in Music or Spotify, and uses the arrow keys everywhere else.
@MainActor
final class TrackSeeker {
    private let keys: KeySink
    private var pending = 0
    private var busy = false
    private let player: String?

    init(keys: KeySink) {
        self.keys = keys
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let front = AppSwitcher.shared.front?.bundleIdentifier
        switch front {
        case "com.apple.Music": player = "Music"
        case "com.spotify.client": player = "Spotify"
        default:
            // A video player or browser in front takes the arrows. Otherwise reach the music in the background.
            let video = ["com.apple.QuickTimePlayerX", "org.videolan.vlc", "com.apple.Safari", "com.google.Chrome",
                         "com.brave.Browser", "org.mozilla.firefox", "company.thebrowser.Browser"].contains(front ?? "")
            if video { player = nil }
            else if running.contains("com.spotify.client") { player = "Spotify" }
            else if running.contains("com.apple.Music") { player = "Music" }
            else { player = nil }
        }
    }

    func seek(forward: Bool) {
        guard player != nil else {
            return keys.press(KeyCombo(code: forward ? KeyCode.right : KeyCode.left))
        }
        pending += forward ? 5 : -5
        flush()
    }

    private func flush() {
        guard !busy, pending != 0, let player else { return }
        busy = true
        let by = pending
        pending = 0
        let script = "tell application \"\(player)\" to set player position to (player position + \(by))"
        Task { @MainActor in
            _ = await MacControl.output("/usr/bin/osascript", ["-e", script])
            busy = false
            flush()
        }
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
        func steps(_ mm: Double, gap: Double = 0, _ caption: @escaping (Int) -> String, _ fire: @escaping (Bool) -> Void) -> SliderDriver {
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
            return steps(7, { _ in "Zoom" }) { keys.press(KeyCombo($0 ? "=" : "-", .command)) }
        case .apps:
            return AppSlider(step: 8 / speed) { AppSwitcher.shared.activate($0) }
        case .tabs:
            return steps(9, { _ in "Tabs" }) { runner.run(.builtIn($0 ? .nextTab : .previousTab)) }
        case .desktops:
            return steps(18, gap: 0.3, { _ in "Desktops" }) { runner.run(.builtIn($0 ? .desktopRight : .desktopLeft)) }
        case .undoRedo:
            return steps(7, { $0 < 0 ? "Undo" : $0 > 0 ? "Redo" : "Undo / redo" }) { runner.run(.builtIn($0 ? .redo : .undo)) }
        case .track:
            let seeker = TrackSeeker(keys: keys)
            return steps(6, { "\(abs($0) * 5) s \($0 < 0 ? "back" : "ahead")" }) { seeker.seek(forward: $0) }
        case .custom:
            let up = slot.up, down = slot.down
            return steps(10, { ($0 < 0 ? down : up).short }) { runner.run($0 ? up : down) }
        }
    }
}
