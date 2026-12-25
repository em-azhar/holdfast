import XCTest
@testable import Holdfast

/// Drives the engine with made-up fingers.
final class Rig {
    let engine = PadEngine()
    var events: [PadEvent] = []
    var t = 0.0
    init(_ map: ZoneMap = ZoneMap()) {
        engine.map = map
        engine.emit = { [unowned self] in events.append($0) }
    }
    func hold(touching: Set<Int> = []) { engine.beginHold(touching: touching, time: t) }
    func release(clean: Bool = true) { engine.endHold(clean: clean, time: t) }
    func frame(_ c: (Int, Double, Double)...) {
        t += 0.008
        engine.process(c.map { Contact(id: $0.0, at: Pt(x: $0.1, y: $0.2)) }, time: t)
    }
    func drag(_ pts: [(Double, Double)], id: Int = 1, steps: Int = 12) {
        for (a, b) in zip(pts, pts.dropFirst()) {
            for i in 0...steps {
                let k = Double(i) / Double(steps)
                frame((id, a.0 + (b.0 - a.0) * k, a.1 + (b.1 - a.1) * k))
            }
        }
    }
    func lift() { frame() }
    func wait(_ s: Double) { t += s }
    var pressed: [Int] { events.compactMap { if case .buttonPressed(let i) = $0 { return i } else { return nil } } }
    var strokes: [[Pt]] { events.compactMap { if case .strokeEnded(let p) = $0 { return p } else { return nil } } }
    var slid: Double { events.reduce(0) { if case .sliderMoved(_, let d, _) = $1 { return $0 + d } else { return $0 } } }
    func has(_ e: PadEvent) -> Bool { events.contains(e) }
}

final class EngineTests: XCTestCase {
    func testNothingHappensWithoutTheKey() {
        let r = Rig()
        r.drag([(5, 10), (5, 50)]); r.lift()
        XCTAssertTrue(r.events.isEmpty)
        XCTAssertFalse(r.engine.mouseDown(time: r.t))
    }

    func testSlideUpTheRightEdge() {
        let r = Rig(); r.hold()
        r.drag([(120, 10), (120, 45)]); r.lift()
        XCTAssertTrue(r.has(.sliderBegan(.right)))
        XCTAssertTrue(r.has(.sliderEnded(.right)))
        XCTAssertGreaterThan(r.slid, 30)
        XCTAssertLessThanOrEqual(r.slid, 35)
        XCTAssertEqual(r.events.first, .pointerLock(true))
        XCTAssertEqual(r.events.last, .pointerLock(false))
    }

    func testSlideDownIsNegativeAndBottomGoesSideways() {
        let r = Rig(); r.hold()
        r.drag([(4, 50), (4, 20)]); r.lift()
        XCTAssertLessThan(r.slid, -25)
        var m = ZoneMap(); m.bottom = true
        let b = Rig(m); b.hold()
        b.drag([(40, 5), (80, 5)]); b.lift()
        XCTAssertTrue(b.has(.sliderBegan(.bottom)))
        XCTAssertGreaterThan(b.slid, 35)
    }

    func testSliderKeepsGoingWhenTheFingerDrifts() {
        let r = Rig(); r.hold()
        r.drag([(120, 10), (120, 20), (100, 40)])
        XCTAssertEqual(r.engine.phase, .slider(.right))
        r.lift()
        XCTAssertGreaterThan(r.slid, 25)
    }

    func testFarInwardIsFine() {
        let r = Rig(); r.hold()
        r.drag([(120, 10), (120, 20), (60, 20)])
        r.events = []
        r.drag([(60, 20), (60, 30)])
        XCTAssertEqual(r.slid, 3, accuracy: 0.05)
    }

    func testTapRunsButtonOnce() {
        let r = Rig(); r.hold()
        r.frame((1, 62, 70)); r.frame((1, 62, 70)); r.lift()
        XCTAssertEqual(r.pressed, [1])
        // Tap to click sends its click just after the finger lifts. It must not reach the app below.
        XCTAssertTrue(r.engine.mouseDown(time: r.t + 0.05))
        XCTAssertTrue(r.engine.mouseUp())
        XCTAssertEqual(r.pressed, [1])
    }

    func testClickAlsoSwallowedIfKeyIsReleasedFirst() {
        let r = Rig(); r.hold()
        r.frame((1, 62, 70)); r.lift(); r.release()
        XCTAssertTrue(r.engine.mouseDown(time: r.t + 0.05))
        XCTAssertFalse(r.engine.mouseDown(time: r.t + 1))
    }

    func testPhysicalPressRunsButtonOnce() {
        let r = Rig(); r.hold()
        r.frame((1, 10, 70))
        XCTAssertTrue(r.engine.mouseDown(time: r.t))
        r.frame((1, 10, 70))
        XCTAssertTrue(r.engine.mouseUp())
        r.lift()
        XCTAssertEqual(r.pressed, [0])
    }

    func testSlideAlongButtonsThenLift() {
        let r = Rig(); r.hold()
        r.drag([(10, 70), (110, 70)]); r.lift()
        XCTAssertEqual(r.pressed, [2])
        XCTAssertTrue(r.has(.buttonHover(1)))
    }

    func testButtonsCanBeEscapedDownward() {
        var m = ZoneMap(); m.shapes = false
        let r = Rig(m); r.hold()
        r.drag([(60, 70), (60, 40)]); r.lift()
        XCTAssertEqual(r.pressed, [])
    }

    func testShapeStartedInTheButtonRowIsStillAShape() {
        let r = Rig(); r.hold()
        r.drag([(40, 70), (80, 70), (40, 25), (80, 25)]); r.lift()
        XCTAssertEqual(r.pressed, [])
        XCTAssertEqual(r.strokes.count, 1)
        XCTAssertEqual(r.strokes[0].first, Pt(x: 40, y: 70))
    }

    func testShapeStartedAtTheEdgeIsStillAShape() {
        let r = Rig(); r.hold()
        r.drag([(12, 30), (60, 30)]); r.lift()
        XCTAssertEqual(r.strokes.count, 1)
        XCTAssertFalse(r.has(.sliderBegan(.left)))
    }

    func testStillTapInTheMiddleIsAnOrdinaryClick() {
        let r = Rig(); r.hold()
        r.frame((1, 60, 30)); r.frame((1, 60.4, 30.2))
        XCTAssertFalse(r.engine.mouseDown(time: r.t))
        XCTAssertFalse(r.engine.pointerLocked, "a press may become an ordinary drag")
        XCTAssertFalse(r.engine.mouseUp())
        r.lift()
        XCTAssertTrue(r.strokes.isEmpty)
        // Tap to click: the click comes after the lift.
        r.frame((2, 60, 30)); r.lift()
        XCTAssertFalse(r.engine.mouseDown(time: r.t + 0.05))
    }

    func testPressingHardWhileDrawingDoesNotClick() {
        let r = Rig(); r.hold()
        r.drag([(40, 20), (60, 40)])
        XCTAssertTrue(r.engine.mouseDown(time: r.t))
        r.drag([(60, 40), (80, 20)])
        XCTAssertTrue(r.engine.mouseUp())
        r.lift()
        XCTAssertEqual(r.strokes.count, 1)
    }

    func testTwoFingersBelongToTheMac() {
        let r = Rig(); r.hold()
        r.frame((1, 5, 30), (2, 30, 30))
        for i in 0..<20 { r.frame((1, 5, 30 + Double(i)), (2, 30, 30 + Double(i))) }
        r.frame((1, 5, 50)); r.frame((1, 5, 60)); r.lift()
        XCTAssertFalse(r.events.contains { if case .pointerLock = $0 { return false } else { return true } })
    }

    func testSecondFingerStopsASlider() {
        let r = Rig(); r.hold()
        r.drag([(120, 10), (120, 30)])
        r.frame((1, 120, 30), (2, 90, 30))
        XCTAssertEqual(r.engine.phase, .handsOff)
        XCTAssertTrue(r.has(.sliderEnded(.right)))
        XCTAssertFalse(r.engine.pointerLocked)
    }

    func testRestingThumbIsIgnored() {
        let r = Rig()
        r.hold(touching: [9])
        r.frame((9, 60, 5))
        r.wait(0.5)
        for i in 0..<20 { r.frame((9, 60, 5), (1, 120, 20 + Double(i))) }
        XCTAssertEqual(r.engine.phase, .slider(.right))
        r.frame((9, 60, 5))
        XCTAssertTrue(r.has(.sliderEnded(.right)))
        XCTAssertGreaterThan(r.slid, 14)
        // And it works again with the thumb still there.
        r.events = []
        for i in 0..<20 { r.frame((9, 60, 5), (2, 4, 20 + Double(i))) }
        XCTAssertTrue(r.has(.sliderBegan(.left)))
    }

    func testRestingThumbOnTheBottomEdge() {
        var m = ZoneMap(); m.bottom = true
        // Parked before the key goes down, and it drifts a little while waiting.
        let r = Rig(m); r.hold(touching: [9])
        for i in 0..<60 { r.frame((9, 60 + Double(i) * 0.05, 5)) }
        XCTAssertEqual(r.slid, 0, "a drifting thumb skips nothing")
        for i in 0..<20 { r.frame((9, 63, 5), (1, 120, 20 + Double(i))) }
        XCTAssertEqual(r.engine.phase, .slider(.right), "and the other hand still works")

        // Put down after the key and left there.
        let q = Rig(m); q.hold()
        for i in 0..<100 { q.frame((9, 60 + (i > 50 ? Double(i - 50) * 0.06 : 0), 5)) }
        XCTAssertEqual(q.slid, 0)

        // A real slide, also after a pause, still answers.
        let s = Rig(m); s.hold()
        for _ in 0..<60 { s.frame((1, 40, 5)) }
        s.drag([(40, 5), (80, 5)]); s.lift()
        XCTAssertTrue(s.has(.sliderBegan(.bottom)))
        XCTAssertGreaterThan(s.slid, 30)
        let f = Rig(m); f.hold()
        f.drag([(40, 5), (43, 5)]); f.lift()
        XCTAssertTrue(f.has(.sliderBegan(.bottom)), "a quick one answers right away")
    }

    func testFingerParkedOnButtonsBeforeTheKeyDoesNothing() {
        let r = Rig(); r.hold(touching: [1])
        r.frame((1, 60, 70)); r.lift()
        XCTAssertEqual(r.pressed, [])
    }

    func testPartsThatAreOffAreJustTrackpad() {
        let r = Rig(ZoneMap(left: false, right: false, bottom: false, buttonWeights: [], shapes: false)); r.hold()
        r.drag([(4, 10), (4, 60)]); r.lift()
        r.drag([(60, 10), (60, 70)]); r.lift()
        XCTAssertTrue(r.events.isEmpty)
        XCTAssertFalse(r.engine.mouseDown(time: r.t))
    }

    func testLettingGoOfTheKey() {
        let r = Rig(); r.hold()
        r.drag([(40, 20), (80, 40)]); r.release()
        XCTAssertEqual(r.strokes.count, 1, "a finished line counts even if the key goes up first")
        XCTAssertFalse(r.engine.pointerLocked)
        let s = Rig(); s.hold()
        s.drag([(40, 20), (80, 40)]); s.release(clean: false)
        XCTAssertTrue(s.strokes.isEmpty, "a shortcut cancels")
        XCTAssertTrue(s.has(.strokeCancelled))
        let b = Rig(); b.hold()
        b.frame((1, 60, 70)); b.release()
        XCTAssertEqual(b.pressed, [])
    }

    func testTinyScribbleIsNotAShape() {
        let r = Rig(); r.hold()
        r.drag([(60, 30), (66, 30)]); r.lift()
        XCTAssertTrue(r.strokes.isEmpty)
        XCTAssertTrue(r.has(.strokeCancelled))
    }

    func testLockAlwaysComesInPairs() {
        // Random fingers and keys: the pointer must never stay frozen.
        var g = SystemRandomNumberGenerator()
        for _ in 0..<400 {
            let r = Rig()
            for _ in 0..<60 {
                switch Int.random(in: 0..<9, using: &g) {
                case 0: r.hold(touching: Bool.random() ? [1] : [])
                case 1: r.release(clean: .random())
                case 2: r.lift()
                case 3: _ = r.engine.mouseDown(time: r.t)
                case 4: _ = r.engine.mouseUp()
                case 5: r.frame((1, .random(in: 0...124), .random(in: 0...76)), (2, .random(in: 0...124), .random(in: 0...76)))
                default: r.frame((1, .random(in: 0...124), .random(in: 0...76)))
                }
            }
            r.release(); r.lift()
            XCTAssertFalse(r.engine.pointerLocked)
            var on = false
            for case .pointerLock(let l) in r.events { XCTAssertNotEqual(l, on); on = l }
            XCTAssertFalse(on)
            let begins = r.events.filter { if case .sliderBegan = $0 { return true } else { return false } }.count
            let ends = r.events.filter { if case .sliderEnded = $0 { return true } else { return false } }.count
            XCTAssertEqual(begins, ends)
        }
    }

    func testButtonWidths() {
        let m = ZoneMap(buttonWeights: [1, 2, 1])
        XCTAssertEqual(m.buttonIndex(x: 10), 0)
        XCTAssertEqual(m.buttonIndex(x: 40), 1)
        XCTAssertEqual(m.buttonIndex(x: 90), 1)
        XCTAssertEqual(m.buttonIndex(x: 124.8), 2)
    }
}
