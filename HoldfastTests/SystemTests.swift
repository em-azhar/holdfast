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
        let s = StepSlider(step: 5, caption: { n, _ in "\(n)" }) { log.append($0) }
        _ = s.begin()
        for _ in 0..<14 { _ = s.move(1) }
        XCTAssertEqual(log, [true, true])
        XCTAssertEqual(s.begin().reading, .steps(0, caption: "0"))
        for _ in 0..<5 { if let f = s.move(-1), f.ticks > 0 { XCTAssertEqual(f.reading, .steps(1, caption: "1", going: -1)) } }
        XCTAssertEqual(log, [true, true, false], "turning round answers at once")
    }

    func testDesktopStepsAreSpacedOut() {
        var n = 0, clock = 0.0
        let s = StepSlider(step: 5, minGap: 0.3, caption: { n, _ in "\(n)" }) { _ in n += 1 }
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
        // Codex and ChatGPT are one app on the Mac, so those two may share it.
        let ids = Templates.forApps.filter { $0.name != "Codex" }.flatMap(\.apps)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertEqual(Templates.forBundle("com.adobe.PremierePro.31")?.name, "Premiere Pro", "Adobe puts the year in the name")
        XCTAssertNil(Templates.forBundle("com.adobe.PremiereRush"))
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

    /// A file exactly as 1.0 wrote it has to come through whole.
    func testFileFrom10() throws {
        let url = temp(), s = Store(url: url)
        s.settings.setupDone = true
        s.layouts[0].name = "Mine"
        s.layouts[0].bottom.on = false
        var app = Templates.forBundle("com.apple.finder")!.layout
        app.shapes = [PadShape(name: "Zed", samples: [Starter.roof(1), Starter.roof(0.9), Starter.roof(0.8)], action: .builtIn(.copy))]
        app.bottom = SliderSlot(on: false, kind: .track)
        s.add(app)
        s.save()
        func strip(_ x: Any) -> Any {
            if let a = x as? [Any] { return a.map(strip) }
            guard var d = x as? [String: Any] else { return x }
            if d["samples"] != nil { d["on"] = nil; d["oneWay"] = nil }
            d["checkUpdates"] = nil
            if d["version"] != nil { d["version"] = 1 }
            return d.mapValues(strip)
        }
        let old = strip(try JSONSerialization.jsonObject(with: Data(contentsOf: url)))
        let text = try JSONSerialization.data(withJSONObject: old)
        XCTAssertFalse(String(decoding: text, as: UTF8.self).contains("oneWay"))
        try text.write(to: url)

        let t = Store(url: url)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.deletingPathExtension().appendingPathExtension("unreadable.json").path))
        XCTAssertEqual(t.layouts.map(\.name), ["Mine", app.name])
        XCTAssertTrue(t.settings.setupDone)
        XCTAssertTrue(t.settings.checkUpdates)
        XCTAssertEqual(t.layouts[1].shapes.first?.samples.count, 3)
        XCTAssertEqual(t.layouts[1].shapes.first?.on, true)
        XCTAssertTrue(t.layouts[0].bottom.on, "the untouched bottom edge now skips")
        XCTAssertFalse(t.layouts[1].bottom.on, "app layouts stay as they were")

        // And once it is 1.1, switching the edge off sticks.
        t.layouts[0].bottom.on = false
        t.save()
        XCTAssertFalse(Store(url: url).layouts[0].bottom.on)
    }

    func testShapesCanBeSwitchedOff() {
        let s = Store(url: temp())
        let first = s.layouts[0].shapes[0].id
        s.layouts[0].shapes[0].on = false
        XCTAssertFalse(s.shapes(for: s.everywhere).contains { $0.id == first })
        XCTAssertEqual(s.shapes(for: s.everywhere).count, 2)
        XCTAssertEqual(s.layouts[0].shapes.count, 3)
        while s.addSample(Starter.loop(1), to: first) {}
        XCTAssertEqual(s.layouts[0].shapes[0].samples.count, PadShape.maxSamples)
        XCTAssertFalse(s.addSample(Starter.loop(1), to: UUID()))
    }

    // MARK: Skipping

    func testSkipGoesToWhatIsInFront() {
        let music: Set<String> = ["com.spotify.client", "com.apple.Music"]
        func pick(_ f: String?, _ run: Set<String> = [], browser: Bool = false) -> SkipTarget { .pick(front: f, running: run, frontIsBrowser: browser) }
        for id in ["com.colliderli.iina", "io.mpv", "tv.plex.desktop"] { XCTAssertEqual(pick(id, music), .arrows, id) }
        XCTAssertEqual(pick("com.microsoft.edgemac", music, browser: true), .arrows)
        XCTAssertEqual(pick("com.apple.TV", music), .player("TV"))
        XCTAssertEqual(pick("com.apple.QuickTimePlayerX", music), .quickTime)
        XCTAssertEqual(pick("com.apple.Music", music), .player("Music"))
        XCTAssertEqual(pick("com.apple.finder", music), .player("Spotify"))
        XCTAssertEqual(pick("com.apple.finder", ["com.apple.Music"]), .player("Music"))
        XCTAssertEqual(pick("com.apple.finder"), .arrows)
        XCTAssertEqual(pick(nil), .arrows)

        let r = Recorder()
        TrackSeeker(keys: r, target: pick("org.videolan.vlc", music)).seek(forward: true)
        TrackSeeker(keys: r, target: .arrows).seek(forward: false)
        XCTAssertEqual(r.log, ["⌥⌘→", "←"])

        XCTAssertEqual(SkipTarget.player("TV").caption(total: -3, going: -1), "15 s back")
        XCTAssertEqual(pick("org.videolan.vlc").caption(total: 2, going: 1), "20 s ahead")
        XCTAssertEqual(SkipTarget.player("TV").caption(total: 0, going: -1), "Where you started")
        XCTAssertEqual(SkipTarget.arrows.caption(total: 3, going: -1), "Back")
        XCTAssertEqual(SkipTarget.arrows.caption(total: 0, going: 0), "Slide to skip")
    }

    func testSkipScriptsAreValid() async {
        for t in [SkipTarget.player("Music"), .player("TV"), .quickTime] {
            let out = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".scpt").path
            // Compiling checks the wording against the app without running anything.
            _ = await MacControl.output("/usr/bin/osacompile", ["-o", out, "-e", t.script(by: -15)!])
            XCTAssertTrue(FileManager.default.fileExists(atPath: out), "\(t)")
            try? FileManager.default.removeItem(atPath: out)
        }
    }

    func testBrowserCheck() {
        let web: [String: Any] = ["CFBundleURLTypes": [["CFBundleURLSchemes": ["http", "https"]]],
                                  "CFBundleDocumentTypes": [["LSItemContentTypes": ["public.html"]]]]
        XCTAssertTrue(BrowserCheck.isBrowser(info: web))
        XCTAssertFalse(BrowserCheck.isBrowser(info: ["CFBundleURLTypes": [["CFBundleURLSchemes": ["https"]]]]), "opens links only")
        XCTAssertFalse(BrowserCheck.isBrowser(info: ["CFBundleDocumentTypes": [["CFBundleTypeExtensions": ["html"]]]]), "an editor")
        XCTAssertFalse(BrowserCheck.isBrowser(info: [:]))
        // What is really on this Mac.
        for (path, yes) in [("/Applications/Safari.app", true), ("/Applications/Google Chrome.app", true), ("/System/Applications/TextEdit.app", false),
                            ("/System/Applications/Utilities/Terminal.app", false), ("/Applications/Visual Studio Code.app", false),
                            ("/Applications/VLC.app", false), ("/Applications/ChatGPT.app", false)] {
            guard let b = Bundle(path: path) else { continue }
            print("CONTROL browser \(b.bundleIdentifier ?? "") \(BrowserCheck.isBrowser(info: b.infoDictionary ?? [:]))")
            XCTAssertEqual(BrowserCheck.isBrowser(info: b.infoDictionary ?? [:]), yes, path)
        }
    }

    func testAdobeZoomsWithBareKeys() {
        XCTAssertEqual(ZoomKeys.combo(closer: true, front: "com.adobe.PremierePro.26").label, "=")
        XCTAssertEqual(ZoomKeys.combo(closer: false, front: "com.adobe.AfterEffects").label, "-")
        XCTAssertEqual(ZoomKeys.combo(closer: true, front: "com.apple.Safari").label, "⌘=")
        XCTAssertEqual(ZoomKeys.combo(closer: true, front: nil).label, "⌘=")
    }

    // MARK: New versions

    func testVersionNumbers() {
        for (a, b, newer) in [("v1.1", "1.0", true), ("v1.10", "1.9", true), ("v2", "1.9.9", true), ("v1.1.1", "1.1", true),
                              ("v1.1", "1.1", false), ("v1.1.0", "1.1", false), ("v1.0", "1.1", false), ("beta", "1.0", false),
                              ("v1.2-beta", "1.1", false), ("", "1.0", false), ("v1..2", "1.0", false)] {
            XCTAssertEqual(UpdateChecker.isNewer(a, than: b), newer, "\(a) against \(b)")
        }
        XCTAssertEqual(UpdateChecker.safePage("https://github.com/em-azhar/holdfast/releases/tag/v1.2").lastPathComponent, "v1.2")
        for bad in ["https://evil.example/em-azhar/holdfast/", "http://github.com/em-azhar/holdfast/releases", "https://github.com/someone/else", "file:///etc/hosts"] {
            XCTAssertEqual(UpdateChecker.safePage(bad), UpdateChecker.page, bad)
        }
    }

    /// Asks the real GitHub. Only when wanted: TEST_RUNNER_HOLDFAST_LIVE=1 Tools/test.sh SystemTests/testRealUpdateCheck
    func testRealUpdateCheck() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["HOLDFAST_LIVE"] == "1")
        let name = "holdfast-test-" + UUID().uuidString, d = UserDefaults(suiteName: name)!
        defer { d.removePersistentDomain(forName: name) }
        let old = UpdateChecker(version: "0.9", defaults: d), new = UpdateChecker(version: "99.0", defaults: d)
        await old.check(); await new.check()
        print("CONTROL update for 0.9: \(old.state), for 99.0: \(new.state)")
        guard case .newer = old.state else { return XCTFail() }
        XCTAssertEqual(new.state, .current)
    }

    func testUpdateCheckOncePerDay() async {
        let name = "holdfast-test-" + UUID().uuidString, d = UserDefaults(suiteName: name)!
        defer { d.removePersistentDomain(forName: name) }
        var asked = 0, answer: String? = #"{"tag_name":"v1.2","html_url":"https://github.com/em-azhar/holdfast/releases/tag/v1.2"}"#
        let u = UpdateChecker(version: "1.1", defaults: d) {
            asked += 1
            guard let answer else { throw URLError(.notConnectedToInternet) }
            return Data(answer.utf8)
        }
        let t = Date()
        await u.checkIfDue(now: t)
        guard case .newer("1.2", let page) = u.state else { return XCTFail("\(u.state)") }
        XCTAssertEqual(page.lastPathComponent, "v1.2")
        await u.checkIfDue(now: t.addingTimeInterval(3600))
        XCTAssertEqual(asked, 1)
        answer = nil
        await u.checkIfDue(now: t.addingTimeInterval(90000))
        XCTAssertEqual(asked, 2)
        guard case .newer = u.state else { return XCTFail("being offline hid the new version") }
        answer = #"{"tag_name":"v1.1"}"#
        await u.checkIfDue(now: t.addingTimeInterval(90001))
        XCTAssertEqual(asked, 3, "a failed try does not count as today's")
        XCTAssertEqual(u.state, .current)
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

    func testTeachingShowsInkOnTheBoardAndRunsNothing() {
        let r = Recorder(), s = Store(url: temp())
        s.settings.hud = .off
        let pad = PadController(store: s, keys: r)
        var got: [[Pt]] = []
        pad.teaching = { got.append($0) }
        pad.engine.map = ZoneMap(left: false, right: false, bottom: false, buttonWeights: [], shapes: true)
        pad.engine.beginHold(touching: [], time: 0)
        for (i, p) in Starter.loop(1).enumerated() { pad.engine.process([Contact(id: 1, at: p)], time: Double(i) * 0.01) }
        XCTAssertGreaterThan(pad.ink.points.count, 10)
        pad.engine.process([], time: 2)
        XCTAssertEqual(got.count, 1)
        XCTAssertEqual(pad.ink.points, [])
        XCTAssertEqual(r.log, [])
        XCTAssertEqual(pad.hud.live, .nothing)
    }

    func testRestingFingerDoesNotRedraw() {
        let f = FingerFeed()
        var n = 0
        let c = f.objectWillChange.sink { n += 1 }
        for i in 0..<50 { f.show([Contact(id: 1, at: Pt(x: 10 + (i % 2 == 0 ? 0.05 : 0), y: 10))]) }
        XCTAssertEqual(n, 1)
        f.show([Contact(id: 1, at: Pt(x: 12, y: 10))]); f.show([])
        XCTAssertEqual(n, 3)
        c.cancel()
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
