import XCTest
@testable import Holdfast

final class Recorder: KeySink {
    var log: [String] = []
    func press(_ c: KeyCombo) { log.append(c.label) }
    func type(_ t: String) { log.append("type " + t) }
    func mediaKey(_ k: Int32) { log.append("media \(k)") }
    func scroll(_ p: Int32) { log.append("scroll \(p)") }
}

final class FakeLevel: LevelControl {
    var v: Double?
    var writes = 0
    init(_ v: Double?) { self.v = v }
    func read() -> Double? { v }
    func write(_ x: Double) -> Bool { v = x; writes += 1; return true }
}

@MainActor
final class SystemTests: XCTestCase {
    func testHoldKey() {
        let right = PhysicalModifier.pressed(flags: 0x100110), left = PhysicalModifier.pressed(flags: 0x100108)
        XCTAssertTrue(HoldSpec.standard.matches(right))
        XCTAssertFalse(HoldSpec.standard.matches(left))
        XCTAssertFalse(HoldSpec.standard.matches(right.union(left)))
        XCTAssertFalse(HoldSpec.standard.matches(PhysicalModifier.pressed(flags: 0x120114)), "shift added")
        XCTAssertTrue(HoldSpec(keys: [.command: .either]).matches(left))
        XCTAssertTrue(HoldSpec(keys: [.fn: .either]).matches(PhysicalModifier.pressed(flags: 0x800000)))
        XCTAssertTrue(HoldSpec(keys: [.option: .left, .control: .left]).matches(PhysicalModifier.pressed(flags: 0x21)))
        XCTAssertFalse(HoldSpec(keys: [:]).matches([]))
    }

    func testShortcutCancelsUntilRelease() {
        let h = HoldMonitor()
        var log: [String] = []
        h.onHold = { on, clean in log.append(on ? "on" : clean ? "off" : "cancel") }
        h.evaluate(flags: 0x10); h.evaluate(flags: 0)
        h.evaluate(flags: 0x10); h.evaluate(flags: 0x12); h.evaluate(flags: 0x10); h.evaluate(flags: 0)
        h.evaluate(flags: 0x10)
        XCTAssertEqual(log, ["on", "off", "on", "cancel", "on"])
    }

    func testLevelSlider() {
        let c = FakeLevel(0.5), s = LevelSlider(c, travel: 50) { _ in }
        XCTAssertEqual(s.begin().reading, .level(0.5))
        var ticks = 0
        for _ in 0..<10 { ticks += s.move(1)?.ticks ?? 0 }
        XCTAssertEqual(c.v!, 0.7, accuracy: 0.001)
        XCTAssertEqual(ticks, 4)
        var bumps = 0
        for _ in 0..<40 { if s.move(1)?.bumped == true { bumps += 1 } }
        XCTAssertEqual(c.v, 1)
        XCTAssertEqual(bumps, 1, "one thump at the end, not a buzz")
        let w = c.writes
        _ = s.move(1)
        XCTAssertEqual(c.writes, w)
    }

    func testLevelSliderFallsBackToMediaKeys() {
        var up = 0, down = 0
        let s = LevelSlider(FakeLevel(nil), travel: 48) { $0 ? (up += 1) : (down += 1) }
        _ = s.begin()
        for _ in 0..<12 { _ = s.move(1) }
        for _ in 0..<6 { _ = s.move(-1) }
        XCTAssertEqual(up, 4)
        XCTAssertEqual(down, 2)
    }

    func testStepSlider() {
        var log: [Bool] = []
        let s = StepSlider(step: 5, caption: { "\($0)" }) { log.append($0) }
        _ = s.begin()
        for _ in 0..<14 { _ = s.move(1) }
        XCTAssertEqual(log, [true, true])
        for _ in 0..<5 { _ = s.move(-1) }
        XCTAssertEqual(log, [true, true, false], "turning round answers at once")
    }

    func testDesktopStepsAreSpacedOut() {
        var n = 0, clock = 0.0
        let s = StepSlider(step: 5, minGap: 0.3, caption: { "\($0)" }) { _ in n += 1 }
        s.now = { clock }
        _ = s.begin()
        for _ in 0..<50 { clock += 0.008; _ = s.move(1) }
        XCTAssertEqual(n, 2)
    }

    func testActionsPressTheRightKeys() {
        let r = Recorder(), a = ActionRunner(keys: r)
        for b in [BuiltIn.copy, .redo, .nextTab, .previousTab, .spotlight, .fullScreen, .desktopRight, .playPause, .shotArea] { a.run(.builtIn(b)) }
        a.run(.keys(KeyCombo("k", [.command, .option]))); a.run(.type("héllo 👋")); a.run(.none)
        XCTAssertEqual(r.log, ["⌘C", "⇧⌘Z", "⌃⇥", "⌃⇧⇥", "⌘Space", "⌃⌘F", "⌃→", "media 16", "⇧⌘Key 21", "⌥⌘K", "type héllo 👋"])
    }

    func testEveryBuiltInDoesSomething() {
        let handled: Set<BuiltIn> = [.playPause, .nextTrack, .previousTrack, .mute, .volumeUp, .volumeDown, .brightnessUp, .brightnessDown,
                                     .sleepDisplay, .lockScreen, .missionControl, .appWindows, .showDesktop, .lastApp]
        for b in BuiltIn.allCases { XCTAssertTrue(handled.contains(b) || ActionRunner.combo(for: b) != nil, b.rawValue) }
        XCTAssertEqual(Set(BuiltIn.groups.flatMap(\.1)), Set(BuiltIn.allCases), "all of them can be chosen")
        for b in BuiltIn.allCases { XCTAssertNotNil(NSImage(systemSymbolName: b.symbol, accessibilityDescription: nil), b.symbol) }
        for k in SliderKind.allCases { XCTAssertNotNil(NSImage(systemSymbolName: k.symbol, accessibilityDescription: nil), k.symbol) }
    }

    func testLinks() {
        XCTAssertEqual(ActionRunner.url(from: "example.com")?.absoluteString, "https://example.com")
        XCTAssertEqual(ActionRunner.url(from: " https://a.b/c ")?.absoluteString, "https://a.b/c")
        XCTAssertEqual(ActionRunner.url(from: "mailto:a@b.c")?.scheme, "mailto")
        XCTAssertNil(ActionRunner.url(from: "file:///etc/hosts"))
        XCTAssertNil(ActionRunner.url(from: "just words"))
        XCTAssertNil(ActionRunner.url(from: ""))
    }

    func testKeysExistOnThisKeyboard() {
        XCTAssertNotNil(KeyMap.shared.code(for: "c"))
        var missing: Set<String> = []
        for t in Templates.all { for b in t.layout.buttons {
            if case .keys(let k) = b.action, let c = k.char, KeyMap.shared.code(for: c) == nil { missing.insert(c) }
        } }
        XCTAssertEqual(missing, [])
    }

    func testTemplates() {
        XCTAssertEqual(Set(Templates.all.map(\.id)).count, Templates.all.count)
        let ids = Templates.forApps.flatMap(\.apps)
        XCTAssertEqual(Set(ids).count, ids.count)
        for t in Templates.all { XCTAssertLessThanOrEqual(t.layout.buttons.count, Layout.maxButtons, t.name) }
        print("TEMPLATES \(Templates.all.count): \(Templates.forApps.count) for apps, \(Templates.general.count) general")
    }

    // MARK: Saving

    private func temp() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "/state.json") }

    func testSaveAndLoad() throws {
        let url = temp(), s = Store(url: url)
        s.settings.hold = HoldSpec(keys: [.option: .left, .fn: .either])
        s.settings.hud = .pad
        s.add(Templates.forBundle("com.apple.Safari")!.layout)
        s.save()
        let t = Store(url: url)
        XCTAssertEqual(t.settings, s.settings)
        XCTAssertEqual(t.layouts, s.layouts)
        XCTAssertEqual(t.layout(for: "com.apple.Safari").name, "Safari")
        XCTAssertEqual(t.layout(for: "nope").name, "Everywhere")
        XCTAssertEqual(t.layout(for: nil).name, "Everywhere")
    }

    func testDamagedFileIsPutAsideNotLost() throws {
        let url = temp()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: url)
        let s = Store(url: url)
        XCTAssertEqual(s.layouts.count, 1)
        let kept = url.deletingPathExtension().appendingPathExtension("unreadable.json")
        XCTAssertEqual(try String(contentsOf: kept, encoding: .utf8), "not json")
    }

    func testOldFileWithMissingSettings() throws {
        XCTAssertEqual(try JSONDecoder().decode(Settings.self, from: Data(#"{"enabled":false}"#.utf8)).enabled, false)
    }

    func testExportImport() throws {
        let l = Templates.forBundle("com.apple.finder")!.layout
        let back = try Store.importLayout(Store.export(l))
        XCTAssertNotEqual(back.id, l.id)
        XCTAssertEqual(back.buttons.map(\.action), l.buttons.map(\.action))
        XCTAssertThrowsError(try Store.importLayout(Data("{}".utf8)))
    }

    func testSharedShapes() {
        let s = Store(url: temp())
        var l = s.everywhere.copy(bundleID: "x", name: "X")
        l.shapes = []
        s.add(l)
        XCTAssertEqual(s.shapes(for: l).count, 3)
        l.alsoSharedShapes = false
        XCTAssertEqual(s.shapes(for: l).count, 0)
        s.remove(s.everywhere.id)
        XCTAssertEqual(s.layouts.count, 2, "the everywhere layout cannot be removed")
    }

    // MARK: The real Mac. Reads levels and writes the same value back, so nothing changes.

    func testRealControls() {
        for (name, c) in [("volume", VolumeControl() as LevelControl), ("screen", BrightnessControl()), ("keys", KeyboardLightControl())] {
            let v = c.read()
            let wrote = v.map { c.write($0) }
            print("CONTROL \(name): reads \(v.map { String(format: "%.3f", $0) } ?? "nothing"), writes \(wrote.map(String.init) ?? "-")")
        }
        print("CONTROL dock \(MacControl.canTalkToDock), mute \(String(describing: VolumeControl().muted))")
    }

    /// One real tap in the trackpad, and a check that a real pad is found.
    func testRealTrackpad() {
        TouchService.shared.start()
        let d = TouchService.shared.devices
        print("CONTROL pads \(d.map { "\($0.size.width)x\($0.size.height)" }), tap \(d.first.map { Haptics.shared.actuate(3, device: $0.id) } ?? false)")
        XCTAssertTrue(TouchService.shared.available)
    }

    func testSliderThatNeedsPermissionExplainsItself() {
        let r = Recorder(), s = Store(url: temp())
        s.settings.hud = .off
        let pad = PadController(store: s, keys: r)
        XCTAssertTrue(SliderFactory.needsPermission(SliderSlot(kind: .scroll)))
        XCTAssertFalse(SliderFactory.needsPermission(SliderSlot(kind: .apps)))
        XCTAssertTrue(SliderFactory.needsPermission(SliderSlot(kind: .custom, up: .builtIn(.copy))))
        XCTAssertFalse(pad.permitted)
    }

    func testWholeChainWithFakeKeys() {
        let r = Recorder(), s = Store(url: temp())
        s.settings.hud = .off
        s.layouts[0].right = SliderSlot(kind: .zoom)
        let pad = PadController(store: s, keys: r)
        // Not started, so there is no trackpad and no tap. Events go straight in.
        pad.engine.map = s.everywhere.zoneMap(size: .standard, hasShapes: true)
        XCTAssertFalse(pad.permitted)
        pad.engine.beginHold(touching: [], time: 0)
        pad.engine.process([Contact(id: 1, at: Pt(x: 60, y: 70))], time: 0.01)
        pad.engine.process([], time: 0.05)
        XCTAssertEqual(r.log, [], "playback needs the permission, so it explains instead")
        XCTAssertEqual(pad.hud.live, .permission)
        XCTAssertTrue(pad.tried.contains(.tap))
    }
}
