import XCTest
import SwiftUI
@testable import Holdfast

/// Draws every screen to a PNG in renders/ so it can be looked at.
@MainActor
final class RenderTests: XCTestCase {
    let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("renders")

    func shot<V: View>(_ name: String, _ size: CGSize, dark: Bool = false, _ v: V) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let host = NSHostingView(rootView: v.frame(width: size.width, height: size.height))
        host.frame = CGRect(origin: .zero, size: size)
        let w = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        w.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: folder.appendingPathComponent(name + ".png"))
        w.contentView = nil
    }

    func store() -> Store {
        let s = Store(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "/s.json"))
        for id in ["com.apple.Safari", "com.microsoft.VSCode", "com.apple.finder"] {
            let t = Templates.forBundle(id)!
            s.add(t.layout.copy(bundleID: id, name: t.name))
        }
        return s
    }

    func testWindows() throws {
        let s = store(), pad = PadController(store: s, keys: Recorder())
        for t in SettingsTab.allCases {
            try shot("settings-\(t.rawValue)", CGSize(width: 900, height: 700), SettingsView(pad: pad, store: s, openGuide: {}, tab: t))
        }
        try shot("settings-layouts-dark", CGSize(width: 900, height: 700), dark: true, SettingsView(pad: pad, store: s, openGuide: {}))
        for p in 0...2 { try shot("guide-\(p)", CGSize(width: 600, height: 560), SetupGuide(pad: pad, store: s, close: {}, page: p)) }
        let l = s.everywhere
        try shot("edit-button", CGSize(width: 724, height: 700), LayoutsView(pad: pad, store: s, part: .button(l.buttons[1].id)))
        try shot("edit-shapes", CGSize(width: 724, height: 820), LayoutsView(pad: pad, store: s, part: .middle))
        try shot("teach-done", CGSize(width: 480, height: 640), TeachSheet(pad: pad, store: s, layoutID: l.id, lesson: ShapeLesson(),
                                                                          samples: [Starter.loop(1), Starter.loop(0.9), Starter.loop(0.8)]))
        try shot("templates", CGSize(width: 640, height: 520), TemplateSheet { _ in })
        try shot("teach", CGSize(width: 480, height: 540), TeachSheet(pad: pad, store: s, layoutID: s.everywhere.id, lesson: ShapeLesson()))
    }

    func testIndicators() throws {
        let l = Starter.everywhere
        let icons = AppSwitcher.shared.recent().prefix(6).map { AppIcon(id: $0.processIdentifier, name: $0.localizedName ?? "", image: $0.icon) }
        let vol = SliderSlot(kind: .volume)
        let states: [(String, HUDModel.Live)] = [
            ("level", .slider(.right, vol, .level(0.62), fine: false)), ("fine", .slider(.right, vol, .level(1), fine: true)),
            ("steps", .slider(.left, SliderSlot(kind: .undoRedo), .steps(-3, caption: "Undo"), fine: false)),
            ("apps", .slider(.left, SliderSlot(kind: .apps), .apps(Array(icons), selected: 2), fine: false)),
            ("button", .button(1, pressed: false)), ("ink", .ink(Starter.hook(1))),
            ("matched", .matched(name: "Loop", action: "Mission Control", symbol: "square.grid.2x2.fill", ink: Starter.loop(1))),
            ("unknown", .unknown(Starter.roof(1))), ("permission", .permission),
        ]
        for whole in [false, true] {
            let sheet = LazyVGrid(columns: Array(repeating: GridItem(.fixed(520)), count: 3), spacing: 0) {
                ForEach(states, id: \.0) { s in HUDView(model: self.model(l, s.1, whole)).frame(width: 520, height: 300) }
            }.background(LinearGradient(colors: [.gray, .white], startPoint: .top, endPoint: .bottom))
            try shot(whole ? "hud-pad" : "hud-minimal", CGSize(width: 1580, height: 920), sheet)
        }
    }

    private func model(_ l: Holdfast.Layout, _ live: HUDModel.Live, _ whole: Bool) -> HUDModel {
        let m = HUDModel()
        m.layout = l; m.live = live; m.padVisible = whole; m.shown = true
        return m
    }
}
