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
        let updates = UpdateChecker(version: "1.1", defaults: UserDefaults(suiteName: "holdfast-render")!) { throw URLError(.cancelled) }
        for t in SettingsTab.allCases {
            try shot("settings-\(t.rawValue)", CGSize(width: 900, height: 700), SettingsView(pad: pad, store: s, updates: updates, openGuide: {}, tab: t))
        }
        try shot("settings-layouts-dark", CGSize(width: 900, height: 700), dark: true, SettingsView(pad: pad, store: s, updates: updates, openGuide: {}))
        pad.showFingers = true
        pad.frame(1, [Contact(id: 1, at: Pt(x: 118, y: 40)), Contact(id: 2, at: Pt(x: 40, y: 30))], 0)
        try shot("fingers", CGSize(width: 440, height: 280),
                 PadPicture(layout: s.everywhere, shapes: s.everywhere.shapes, size: pad.padSize, selected: nil, fingers: pad.feed))
        for p in 0...2 { try shot("guide-\(p)", CGSize(width: 600, height: 560), SetupGuide(pad: pad, store: s, close: {}, page: p)) }
        let l = s.everywhere
        try shot("edit-button", CGSize(width: 724, height: 700), LayoutsView(pad: pad, store: s, part: .button(l.buttons[1].id)))
        try shot("edit-shapes", CGSize(width: 724, height: 820), LayoutsView(pad: pad, store: s, part: .middle))
        try shot("teach-done", CGSize(width: 480, height: 640), TeachSheet(pad: pad, store: s, layoutID: l.id, lesson: ShapeLesson(),
                                                                          samples: [Starter.loop(1), Starter.loop(0.9), Starter.loop(0.8)]))
        try shot("templates", CGSize(width: 640, height: 520), TemplateSheet { _ in })
        try shot("teach", CGSize(width: 480, height: 540), TeachSheet(pad: pad, store: s, layoutID: s.everywhere.id, lesson: ShapeLesson()))
        try newer(s, pad, updates)
    }

    private func newer(_ s: Store, _ pad: PadController, _ updates: UpdateChecker) throws {
        let loop = (0...40).map { i in Pt(x: 60 + 18 * cos(1 - Double(i) / 40 * 2 * .pi), y: 35 + 18 * sin(1 - Double(i) / 40 * 2 * .pi)) }
        s.layouts[0].shapes[0].samples = [loop, loop, loop, loop, loop]
        s.layouts[0].shapes[0].oneWay = true
        s.layouts[0].shapes[1].on = false
        let e = s.everywhere
        try shot("shapes-mixed", CGSize(width: 724, height: 820), LayoutsView(pad: pad, store: s, part: .middle))
        try shot("teach-more", CGSize(width: 480, height: 720), TeachSheet(pad: pad, store: s, layoutID: e.id, lesson: ShapeLesson(shape: e.shapes[0])))
        s.layouts[0].shapes[1].on = true
        try shot("practice", CGSize(width: 480, height: 600), PracticeSheet(pad: pad, store: s, layoutID: e.id))
        try shot("practice-hit", CGSize(width: 480, height: 600), PracticeSheet(pad: pad, store: s, layoutID: e.id, verdict: .hit(e.shapes[0].id),
                                                                              last: loop, hits: [e.shapes[0].id: 3, e.shapes[2].id: 1]))
        try shot("practice-miss", CGSize(width: 480, height: 600), dark: true,
                 PracticeSheet(pad: pad, store: s, layoutID: e.id, verdict: .miss(nearest: e.shapes[1].id), last: Starter.roof(0.6)))
        try shot("practice-between", CGSize(width: 480, height: 600),
                 PracticeSheet(pad: pad, store: s, layoutID: e.id, verdict: .between(e.shapes[1].id, e.shapes[2].id), last: Starter.hook(1)))
        for i in 0..<3 { s.layouts[0].shapes[i].on = false }
        try shot("shapes-all-off", CGSize(width: 724, height: 820), LayoutsView(pad: pad, store: s, part: .middle))
    }

    func testIndicators() throws {
        let l = Starter.everywhere
        let icons = AppSwitcher.shared.recent().prefix(6).map { AppIcon(id: $0.processIdentifier, name: $0.localizedName ?? "", image: $0.icon) }
        let vol = SliderSlot(kind: .volume)
        let states: [(String, HUDModel.Live)] = [
            ("level", .slider(.right, vol, .level(0.62), fine: false)), ("fine", .slider(.right, vol, .level(1), fine: true)),
            ("steps", .slider(.left, SliderSlot(kind: .undoRedo), .steps(-3, caption: "Undo"), fine: false)),
            ("skip", .slider(.bottom, SliderSlot(kind: .track), .steps(3, caption: "15 s ahead", going: 1), fine: false)),
            ("custom", .slider(.right, SliderSlot(kind: .custom), .steps(2, caption: "Copy / Paste"), fine: false)),
            ("apps", .slider(.left, SliderSlot(kind: .apps), .apps(Array(icons), selected: 2), fine: false)),
            ("button", .button(1, pressed: false)), ("ink", .ink(Starter.hook(1))),
            ("matched", .matched(name: "Loop", action: "Mission Control", symbol: "square.grid.2x2.fill", ink: Starter.loop(1))),
            ("unknown", .unknown(Starter.roof(1))), ("permission", .permission),
        ]
        for whole in [false, true] {
            let sheet = LazyVGrid(columns: Array(repeating: GridItem(.fixed(520)), count: 3), spacing: 0) {
                ForEach(states, id: \.0) { s in HUDView(model: self.model(l, s.1, whole)).frame(width: 520, height: 300) }
            }.background(LinearGradient(colors: [.gray, .white], startPoint: .top, endPoint: .bottom))
            try shot(whole ? "hud-pad" : "hud-minimal", CGSize(width: 1580, height: 1220), sheet)
        }
    }

    /// The pictures in docs/. Copy them from renders/ when the look changes.
    func testReadmePictures() throws {
        let s = store(), pad = PadController(store: s, keys: Recorder())
        let e = s.everywhere
        let vol = SliderSlot(kind: .volume)
        for (name, live) in [("slide", HUDModel.Live.slider(.right, vol, .level(0.62), fine: false)),
                             ("tap", .button(1, pressed: false)),
                             ("draw", .matched(name: "Loop", action: "Mission Control", symbol: "square.grid.2x2.fill", ink: Starter.loop(0.8))),
                             ("skip", .slider(.bottom, SliderSlot(kind: .track), .steps(3, caption: "15 s ahead", going: 1), fine: false))] {
            let v = WholePad(layout: e, live: live, size: .standard).padding(18)
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(red: 0.86, green: 0.85, blue: 0.82))
            try shot("readme-" + name, CGSize(width: 370, height: 242), v)
        }
        let v = HStack(spacing: 30) {
            SliderReadout(slot: vol, reading: .level(0.62), fine: false).padding(.horizontal, 18).padding(.vertical, 14).background(HUDPlate(radius: 14))
            SliderReadout(edge: .bottom, slot: SliderSlot(kind: .track), reading: .steps(3, caption: "15 s ahead", going: 1), fine: false)
                .padding(.horizontal, 18).padding(.vertical, 14).background(HUDPlate(radius: 14))
            SliderReadout(edge: .left, slot: SliderSlot(kind: .undoRedo), reading: .steps(-3, caption: "Undo", going: -1), fine: false)
                .padding(.horizontal, 18).padding(.vertical, 14).background(HUDPlate(radius: 14))
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(red: 0.86, green: 0.85, blue: 0.82))
        try shot("readme-small", CGSize(width: 880, height: 120), v)
        try shot("readme-layouts", CGSize(width: 724, height: 700), LayoutsView(pad: pad, store: s, part: .middle).background(Theme.ground))
        let safari = s.layout(for: "com.apple.Safari")
        try shot("readme-safari", CGSize(width: 440, height: 271), PadPicture(layout: safari, shapes: e.shapes, size: .standard, selected: nil))
        try shot("readme-practice", CGSize(width: 480, height: 566),
                 PracticeSheet(pad: pad, store: s, layoutID: e.id, verdict: .hit(e.shapes[0].id), last: Starter.loop(1),
                               hits: [e.shapes[0].id: 3, e.shapes[2].id: 1]))
        let zed = [(40.0, 52.0, 80.0, 18.0), (38, 54, 84, 20), (43, 50, 78, 16), (36, 55, 82, 15)].map { a in
            Starter.line([Pt(x: a.0, y: a.1), Pt(x: a.2, y: a.1 + 1), Pt(x: a.0 + 1, y: a.3), Pt(x: a.2 + 2, y: a.3 - 1)])
        }
        try shot("readme-teach", CGSize(width: 480, height: 566), TeachSheet(pad: pad, store: s, layoutID: e.id,
                 lesson: ShapeLesson(shape: PadShape(name: "Zed", samples: zed, action: .builtIn(.shotArea)))))
        try shot("readme-templates", CGSize(width: 640, height: 520), TemplateSheet { _ in })
    }

    private func model(_ l: Holdfast.Layout, _ live: HUDModel.Live, _ whole: Bool) -> HUDModel {
        let m = HUDModel()
        m.layout = l; m.live = live; m.padVisible = whole; m.shown = true
        return m
    }
}
