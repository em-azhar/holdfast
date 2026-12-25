import Foundation

// MARK: Keys

struct ModSet: OptionSet, Codable, Hashable {
    let rawValue: Int
    static let command = ModSet(rawValue: 1)
    static let option = ModSet(rawValue: 2)
    static let control = ModSet(rawValue: 4)
    static let shift = ModSet(rawValue: 8)

    var symbols: String {
        (contains(.control) ? "⌃" : "") + (contains(.option) ? "⌥" : "")
            + (contains(.shift) ? "⇧" : "") + (contains(.command) ? "⌘" : "")
    }
}

/// A keyboard shortcut. `char` is preferred so it follows the user's keyboard layout;
/// `code` is used for keys that print nothing, such as arrows.
struct KeyCombo: Codable, Hashable {
    var char: String?
    var code: UInt16
    var mods: ModSet

    init(_ char: String, _ mods: ModSet = []) { self.char = char; code = 0; self.mods = mods }
    init(code: UInt16, _ mods: ModSet = []) { char = nil; self.code = code; self.mods = mods }

    static let names: [UInt16: String] = [
        36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "esc", 117: "⌦", 115: "Home", 119: "End",
        116: "Page Up", 121: "Page Down", 123: "←", 124: "→", 125: "↓", 126: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12",
    ]
    var label: String { mods.symbols + (char?.uppercased() ?? Self.names[code] ?? "Key \(code)") }
}

enum KeyCode {
    static let tab: UInt16 = 48, space: UInt16 = 49, escape: UInt16 = 53, returnKey: UInt16 = 36
    static let left: UInt16 = 123, right: UInt16 = 124, down: UInt16 = 125, up: UInt16 = 126
    static let pageUp: UInt16 = 116, pageDown: UInt16 = 121, delete: UInt16 = 51
}

// MARK: Actions

enum BuiltIn: String, Codable, CaseIterable, Hashable {
    case playPause, nextTrack, previousTrack, mute, volumeUp, volumeDown
    case brightnessUp, brightnessDown, sleepDisplay, lockScreen
    case shotArea, shotScreen, shotTools
    case missionControl, appWindows, showDesktop, spotlight, desktopLeft, desktopRight
    case copy, paste, cut, undo, redo, selectAll
    case newTab, closeTab, reopenTab, nextTab, previousTab, back, forward, reload
    case minimize, fullScreen, lastApp

    var title: String {
        switch self {
        case .playPause: return "Play or pause"
        case .nextTrack: return "Next track"
        case .previousTrack: return "Previous track"
        case .mute: return "Mute"
        case .volumeUp: return "Volume up"
        case .volumeDown: return "Volume down"
        case .brightnessUp: return "Brighter"
        case .brightnessDown: return "Dimmer"
        case .sleepDisplay: return "Sleep the display"
        case .lockScreen: return "Lock the screen"
        case .shotArea: return "Capture an area"
        case .shotScreen: return "Capture the screen"
        case .shotTools: return "Capture tools"
        case .missionControl: return "Mission Control"
        case .appWindows: return "This app's windows"
        case .showDesktop: return "Show the desktop"
        case .spotlight: return "Spotlight"
        case .desktopLeft: return "Desktop to the left"
        case .desktopRight: return "Desktop to the right"
        case .copy: return "Copy"
        case .paste: return "Paste"
        case .cut: return "Cut"
        case .undo: return "Undo"
        case .redo: return "Redo"
        case .selectAll: return "Select all"
        case .newTab: return "New tab"
        case .closeTab: return "Close tab"
        case .reopenTab: return "Reopen tab"
        case .nextTab: return "Next tab"
        case .previousTab: return "Previous tab"
        case .back: return "Back"
        case .forward: return "Forward"
        case .reload: return "Reload"
        case .minimize: return "Minimise window"
        case .fullScreen: return "Full screen"
        case .lastApp: return "Last app"
        }
    }

    /// Short enough for a keycap.
    var short: String {
        switch self {
        case .playPause: return "Play"
        case .nextTrack: return "Next"
        case .previousTrack: return "Prev"
        case .sleepDisplay: return "Sleep"
        case .lockScreen: return "Lock"
        case .shotArea: return "Area"
        case .shotScreen: return "Screen"
        case .shotTools: return "Capture"
        case .missionControl: return "Mission"
        case .appWindows: return "Windows"
        case .showDesktop: return "Desktop"
        case .desktopLeft, .desktopRight: return "Desktop"
        case .selectAll: return "All"
        case .newTab: return "New"
        case .closeTab: return "Close"
        case .reopenTab: return "Reopen"
        case .nextTab: return "Next"
        case .previousTab: return "Prev"
        case .minimize: return "Minimise"
        case .fullScreen: return "Full"
        default: return title
        }
    }

    var symbol: String {
        switch self {
        case .playPause: return "playpause.fill"
        case .nextTrack: return "forward.end.fill"
        case .previousTrack: return "backward.end.fill"
        case .mute: return "speaker.slash.fill"
        case .volumeUp: return "speaker.plus.fill"
        case .volumeDown: return "speaker.minus.fill"
        case .brightnessUp: return "sun.max.fill"
        case .brightnessDown: return "sun.min.fill"
        case .sleepDisplay: return "moon.fill"
        case .lockScreen: return "lock.fill"
        case .shotArea: return "crop"
        case .shotScreen: return "camera.viewfinder"
        case .shotTools: return "camera.fill"
        case .missionControl: return "square.grid.2x2.fill"
        case .appWindows: return "macwindow.on.rectangle"
        case .showDesktop: return "menubar.dock.rectangle"
        case .spotlight: return "magnifyingglass"
        case .desktopLeft: return "arrow.left.to.line"
        case .desktopRight: return "arrow.right.to.line"
        case .copy: return "doc.on.doc"
        case .paste: return "doc.on.clipboard"
        case .cut: return "scissors"
        case .undo: return "arrow.uturn.backward"
        case .redo: return "arrow.uturn.forward"
        case .selectAll: return "selection.pin.in.out"
        case .newTab: return "plus"
        case .closeTab: return "xmark"
        case .reopenTab: return "arrow.counterclockwise"
        case .nextTab: return "arrow.right.square"
        case .previousTab: return "arrow.left.square"
        case .back: return "chevron.left"
        case .forward: return "chevron.right"
        case .reload: return "arrow.clockwise"
        case .minimize: return "minus"
        case .fullScreen: return "arrow.up.left.and.arrow.down.right"
        case .lastApp: return "arrow.left.arrow.right"
        }
    }

    static let groups: [(String, [BuiltIn])] = [
        ("Sound", [.playPause, .nextTrack, .previousTrack, .mute, .volumeUp, .volumeDown]),
        ("Screen", [.brightnessUp, .brightnessDown, .sleepDisplay, .lockScreen]),
        ("Capture", [.shotArea, .shotScreen, .shotTools]),
        ("Mac", [.missionControl, .appWindows, .showDesktop, .spotlight, .desktopLeft, .desktopRight, .lastApp]),
        ("Editing", [.copy, .paste, .cut, .undo, .redo, .selectAll]),
        ("Tabs and windows", [.newTab, .closeTab, .reopenTab, .nextTab, .previousTab, .back, .forward,
                              .reload, .minimize, .fullScreen]),
    ]
}

enum Action: Codable, Hashable {
    case none
    case builtIn(BuiltIn)
    case keys(KeyCombo)
    case open(path: String)
    case link(String)
    case type(String)
    case shortcut(name: String)

    var title: String {
        switch self {
        case .none: return "Nothing"
        case .builtIn(let b): return b.title
        case .keys(let k): return k.label
        case .open(let p): return "Open " + Self.fileName(p)
        case .link(let s): return s.isEmpty ? "Open a link" : s
        case .type(let t): return t.isEmpty ? "Type text" : "Type “\(t.prefix(18))\(t.count > 18 ? "…" : "")”"
        case .shortcut(let n): return n.isEmpty ? "Run a Shortcut" : n
        }
    }

    var short: String {
        switch self {
        case .none: return "–"
        case .builtIn(let b): return b.short
        case .keys(let k): return k.label
        case .open(let p): return Self.fileName(p)
        case .link(let s): return URL(string: s)?.host()?.replacingOccurrences(of: "www.", with: "") ?? "Link"
        case .type: return "Text"
        case .shortcut(let n): return n.isEmpty ? "Shortcut" : n
        }
    }

    var symbol: String {
        switch self {
        case .none: return "circle.dotted"
        case .builtIn(let b): return b.symbol
        case .keys: return "command"
        case .open(let p): return p.hasSuffix(".app") ? "app.fill" : "folder.fill"
        case .link: return "link"
        case .type: return "text.cursor"
        case .shortcut: return "wand.and.stars"
        }
    }

    private static func fileName(_ p: String) -> String {
        let n = (p as NSString).lastPathComponent
        return n.hasSuffix(".app") ? String(n.dropLast(4)) : (n.isEmpty ? "something" : n)
    }
}

// MARK: Sliders

enum SliderKind: String, Codable, CaseIterable, Hashable {
    case volume, brightness, keyboardLight, scroll, zoom, apps, tabs, desktops, undoRedo, track, custom

    var title: String {
        switch self {
        case .volume: return "Volume"
        case .brightness: return "Screen brightness"
        case .keyboardLight: return "Keyboard light"
        case .scroll: return "Scroll"
        case .zoom: return "Zoom"
        case .apps: return "Switch apps"
        case .tabs: return "Switch tabs"
        case .desktops: return "Switch desktops"
        case .undoRedo: return "Undo and redo"
        case .track: return "Skip in a song or video"
        case .custom: return "Two actions of mine"
        }
    }

    var symbol: String {
        switch self {
        case .volume: return "speaker.wave.2.fill"
        case .brightness: return "sun.max.fill"
        case .keyboardLight: return "keyboard"
        case .scroll: return "arrow.up.and.down"
        case .zoom: return "plus.magnifyingglass"
        case .apps: return "square.stack.3d.up.fill"
        case .tabs: return "rectangle.split.3x1"
        case .desktops: return "rectangle.on.rectangle"
        case .undoRedo: return "arrow.uturn.backward"
        case .track: return "timeline.selection"
        case .custom: return "slider.horizontal.3"
        }
    }
}

struct SliderSlot: Codable, Hashable {
    var on = true
    var kind: SliderKind
    /// Only used by `.custom`.
    var up: Action = .none
    var down: Action = .none
}

// MARK: Layouts

struct PadButton: Codable, Hashable, Identifiable {
    var id = UUID()
    var action: Action
    var name: String = ""
    var weight: Double = 1

    var label: String { name.isEmpty ? action.short : name }

    init(_ action: Action, name: String = "", weight: Double = 1) {
        self.action = action; self.name = name; self.weight = weight
    }
    init(_ b: BuiltIn) { self.init(.builtIn(b)) }
}

struct PadShape: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var samples: [[Pt]]
    var action: Action
    /// Switched off means kept, but never run.
    var on = true
    /// Only matters for closed shapes: a loop drawn the other way round is then not this shape.
    var oneWay = false

    static let maxSamples = 8
    var known: ShapeRecognizer.Known { .init(id: id, samples: samples, oneWay: oneWay) }
    var isClosed: Bool { samples.contains { ShapeRecognizer.isClosed(ShapeRecognizer.clean($0)) } }
}

extension PadShape {
    // Files written by 1.0 do not have the newer fields.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        samples = try c.decode([[Pt]].self, forKey: .samples)
        action = try c.decode(Action.self, forKey: .action)
        on = try c.decodeIfPresent(Bool.self, forKey: .on) ?? true
        oneWay = try c.decodeIfPresent(Bool.self, forKey: .oneWay) ?? false
    }
}

struct Layout: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    /// nil for the layout that is used everywhere.
    var bundleID: String?
    var left = SliderSlot(kind: .brightness)
    var right = SliderSlot(kind: .volume)
    var bottom = SliderSlot(on: false, kind: .track)
    var buttonsOn = true
    var buttons: [PadButton] = [PadButton(.previousTrack), PadButton(.playPause), PadButton(.nextTrack)]
    var shapesOn = true
    var shapes: [PadShape] = []
    /// App layouts can use the shapes of the everywhere layout too.
    var alsoSharedShapes = true

    static let maxButtons = 8

    subscript(edge: Edge) -> SliderSlot {
        get {
            switch edge {
            case .left: return left
            case .right: return right
            case .bottom: return bottom
            }
        }
        set {
            switch edge {
            case .left: left = newValue
            case .right: right = newValue
            case .bottom: bottom = newValue
            }
        }
    }

    /// Widths only apply up to three buttons. With more, every button is the same size.
    var weights: [Double] {
        guard buttonsOn else { return [] }
        return buttons.count <= 3 ? buttons.map(\.weight) : buttons.map { _ in 1 }
    }

    func zoneMap(size: PadSize, hasShapes: Bool) -> ZoneMap {
        var m = ZoneMap()
        m.left = left.on
        m.right = right.on
        m.bottom = bottom.on
        m.buttonWeights = weights
        m.shapes = hasShapes
        m.size = size
        return m
    }

    /// A copy with fresh identifiers, for importing and for templates.
    func copy(bundleID: String?, name: String) -> Layout {
        var l = self
        l.id = UUID()
        l.bundleID = bundleID
        l.name = name
        l.buttons = l.buttons.map { var b = $0; b.id = UUID(); return b }
        l.shapes = l.shapes.map { var s = $0; s.id = UUID(); return s }
        return l
    }
}

// MARK: Settings

enum HUDMode: String, Codable, CaseIterable, Hashable { case minimal, pad, off }
enum HUDPlace: String, Codable, CaseIterable, Hashable { case bottom, pointer }
enum HapticLevel: String, Codable, CaseIterable, Hashable { case off, light, medium, strong }

struct Settings: Codable, Hashable {
    var enabled = true
    var hold = HoldSpec.standard
    var hud = HUDMode.minimal
    var place = HUDPlace.bottom
    var haptics = HapticLevel.light
    /// 1 is standard. Higher covers more with less movement.
    var speed = 1.0
    var setupDone = false
    /// Ask GitHub once a day whether there is a newer version.
    var checkUpdates = true

    init() {}

    // Files written by an older version may miss newer fields.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        hold = try c.decodeIfPresent(HoldSpec.self, forKey: .hold) ?? .standard
        hud = try c.decodeIfPresent(HUDMode.self, forKey: .hud) ?? .minimal
        place = try c.decodeIfPresent(HUDPlace.self, forKey: .place) ?? .bottom
        haptics = try c.decodeIfPresent(HapticLevel.self, forKey: .haptics) ?? .light
        speed = try c.decodeIfPresent(Double.self, forKey: .speed) ?? 1
        setupDone = try c.decodeIfPresent(Bool.self, forKey: .setupDone) ?? false
        checkUpdates = try c.decodeIfPresent(Bool.self, forKey: .checkUpdates) ?? true
    }
}

struct SavedState: Codable {
    static let latest = 2
    var version = SavedState.latest
    var settings = Settings()
    /// The first layout is always the one used everywhere.
    var layouts: [Layout] = [Starter.everywhere]

    /// Brings a file from an older version up to date. Anything the user changed stays.
    mutating func upgrade() {
        // 1.0 shipped with the bottom edge off. Where it was never set to anything, it now skips.
        if version < 2, !layouts.isEmpty, layouts[0].bottom == SliderSlot(on: false, kind: .track) {
            layouts[0].bottom.on = true
        }
        version = Self.latest
    }
}

// MARK: What a new user starts with

enum Starter {
    static var everywhere: Layout {
        var l = Layout(name: "Everywhere", bundleID: nil)
        l.bottom.on = true
        l.shapes = [
            PadShape(name: "Loop", samples: [loop(1), loop(0.7)], action: .builtIn(.missionControl)),
            PadShape(name: "Roof", samples: [roof(1), roof(0.6)], action: .builtIn(.showDesktop)),
            PadShape(name: "Hook", samples: [hook(1), hook(0.65)], action: .builtIn(.lastApp)),
        ]
        return l
    }

    static func loop(_ squash: Double) -> [Pt] {
        (0...40).map { i in
            let a = Double.pi / 2 + Double(i) / 40 * 2 * .pi
            return Pt(x: 60 + 20 * cos(a), y: 35 + 20 * squash * sin(a))
        }
    }

    /// Up then down, like the outline of a roof.
    static func roof(_ squash: Double) -> [Pt] {
        line([Pt(x: 35, y: 20), Pt(x: 60, y: 20 + 32 * squash), Pt(x: 85, y: 20)])
    }

    /// Down then right.
    static func hook(_ squash: Double) -> [Pt] {
        line([Pt(x: 45, y: 52), Pt(x: 45, y: 16), Pt(x: 45 + 34 * squash, y: 16)])
    }

    static func line(_ corners: [Pt]) -> [Pt] {
        var out: [Pt] = []
        for (a, b) in zip(corners, corners.dropFirst()) {
            for i in 0..<16 {
                let t = Double(i) / 16
                out.append(Pt(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
            }
        }
        if let last = corners.last { out.append(last) }
        return out
    }
}
