import XCTest
@testable import Holdfast

final class ShapeTests: XCTestCase {
    /// A hand is never exact: wobble, tilt, stretch, size and position all vary.
    struct Hand {
        var g = SplitMix(seed: 7)
        mutating func draw(_ p: [Pt], wobble: Double = 1.0, tilt: Double = 0.12) -> [Pt] {
            let a = Double.random(in: -tilt...tilt, using: &g), s = Double.random(in: 0.5...1.3, using: &g)
            let sx = s * .random(in: 0.88...1.12, using: &g), sy = s * .random(in: 0.88...1.12, using: &g)
            let ox = Double.random(in: -10...10, using: &g), oy = Double.random(in: -8...8, using: &g)
            let ph = Double.random(in: 0...6, using: &g), f = Double.random(in: 0.1...0.35, using: &g)
            return p.enumerated().map { i, q in
                let x = (q.x - 60) * sx, y = (q.y - 35) * sy
                return Pt(x: 60 + ox + x * cos(a) - y * sin(a) + wobble * sin(Double(i) * f + ph),
                          y: 35 + oy + x * sin(a) + y * cos(a) + wobble * cos(Double(i) * f * 1.3 + ph))
            }
        }
    }
    struct SplitMix: RandomNumberGenerator {
        var s: UInt64
        init(seed: UInt64) { s = seed }
        mutating func next() -> UInt64 {
            s &+= 0x9E3779B97F4A7C15
            var z = s
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }

    static let l = Starter.line
    static func pts(_ a: (Double, Double)...) -> [Pt] { l(a.map { Pt(x: $0.0, y: $0.1) }) }
    static let kinds: [(String, [Pt])] = [
        ("loop", Starter.loop(1)), ("roof", Starter.roof(1)), ("hook", Starter.hook(1)),
        ("tick", pts((35, 35), (50, 18), (88, 55))), ("zed", pts((38, 55), (82, 55), (38, 18), (82, 18))),
        ("up", pts((60, 15), (60, 58))), ("down", pts((60, 58), (60, 15))),
        ("right", pts((35, 35), (88, 35))), ("left", pts((88, 35), (35, 35))),
        ("triangle", pts((60, 58), (85, 18), (35, 18), (60, 58))),
    ]

    func testEveryShapeIsKnownAndNothingIsMixedUp() {
        var hand = Hand()
        let known = Self.kinds.map { k in (id: UUID(), name: k.0, base: k.1, samples: (0..<3).map { _ in hand.draw(k.1) }) }
        var right = 0, nothing = 0, wrong: [String] = []
        for _ in 0..<60 {
            for k in known {
                switch ShapeRecognizer.recognize(hand.draw(k.base), among: known.map { .init(id: $0.id, samples: $0.samples) }) {
                case .match(let m) where m.id == k.id: right += 1
                case .match(let m): wrong.append("\(k.name) taken for \(known.first { $0.id == m.id }!.name)")
                default: nothing += 1
                }
            }
        }
        print("SHAPES right \(right) nothing \(nothing) wrong \(wrong.count) \(Set(wrong))")
        XCTAssertEqual(wrong, [])
        XCTAssertGreaterThan(Double(right) / 600, 0.95)
    }

    func testLoopFromAnyStartEitherWay() {
        var hand = Hand()
        let id = UUID()
        let shapes = [ShapeRecognizer.Known(id: id, samples: [Starter.loop(1)]), ShapeRecognizer.Known(id: UUID(), samples: [Starter.roof(1)])]
        for k in 0..<24 {
            let a0 = Double(k) / 24 * 2 * .pi, dir = k % 2 == 0 ? 1.0 : -1.0
            // Sometimes stops short, sometimes runs past the start.
            let sweep = [0.9, 1.0, 1.12][k % 3] * 2 * Double.pi
            let c = (0...40).map { i -> Pt in
                let a = a0 + dir * Double(i) / 40 * sweep
                return Pt(x: 60 + 18 * cos(a), y: 35 + 18 * sin(a))
            }
            guard case .match(let m) = ShapeRecognizer.recognize(hand.draw(c, wobble: 0.6), among: shapes) else { XCTFail("missed loop \(k)"); continue }
            XCTAssertEqual(m.id, id)
        }
    }

    func testScribblesDoNothing() {
        var g = SplitMix(seed: 3)
        let shapes = Self.kinds.map { ShapeRecognizer.Known(id: UUID(), samples: [$0.1]) }
        var hits = 0
        for _ in 0..<300 {
            let corners = (0..<7).map { _ in Pt(x: .random(in: 15...110, using: &g), y: .random(in: 5...60, using: &g)) }
            if case .match = ShapeRecognizer.recognize(Starter.line(corners), among: shapes) { hits += 1 }
        }
        print("SCRIBBLES matched \(hits) of 300")
        XCTAssertLessThan(hits, 6)
    }

    func testTooCloseAndConsistent() {
        var hand = Hand()
        XCTAssertTrue(ShapeRecognizer.tooClose([hand.draw(Starter.loop(1))], [Starter.loop(1)]))
        XCTAssertFalse(ShapeRecognizer.tooClose([Starter.loop(1)], [Starter.roof(1)]))
        XCTAssertTrue(ShapeRecognizer.consistent((0..<3).map { _ in hand.draw(Starter.hook(1)) }))
        XCTAssertFalse(ShapeRecognizer.consistent([Starter.hook(1), Starter.roof(1)]))
    }

    func testTwinsRunNeither() {
        let r = ShapeRecognizer.recognize(Starter.loop(1), among: [.init(id: UUID(), samples: [Starter.loop(1)]), .init(id: UUID(), samples: [Starter.loop(0.95)])])
        XCTAssertEqual(r, .ambiguous)
    }

    private func loop(_ dir: Double, from a0: Double = 1, sweep: Double = 1) -> [Pt] {
        (0...40).map { i in
            let a = a0 + dir * Double(i) / 40 * sweep * 2 * .pi
            return Pt(x: 60 + 18 * cos(a), y: 35 + 18 * sin(a))
        }
    }

    func testOneWayLoops() {
        var hand = Hand()
        let cw = UUID(), ccw = UUID()
        let one = [ShapeRecognizer.Known(id: cw, samples: [loop(-1)], oneWay: true)]
        let both = one + [ShapeRecognizer.Known(id: ccw, samples: [loop(1)], oneWay: true)]
        for k in 0..<30 {
            let start = Double(k) / 30 * 2 * .pi, sweep = [0.92, 1, 1.1][k % 3]
            let right = hand.draw(loop(-1, from: start, sweep: sweep), wobble: 0.6), left = hand.draw(loop(1, from: start, sweep: sweep), wobble: 0.6)
            XCTAssertEqual(ShapeRecognizer.recognize(left, among: one), .none, "the other way does nothing")
            guard case .match(let a) = ShapeRecognizer.recognize(right, among: both),
                  case .match(let b) = ShapeRecognizer.recognize(left, among: both) else { XCTFail("missed \(k)"); continue }
            XCTAssertEqual(a.id, cw)
            XCTAssertEqual(b.id, ccw)
        }
        XCTAssertFalse(ShapeRecognizer.tooClose(both[0], both[1]), "two directions are two shapes")
        XCTAssertTrue(ShapeRecognizer.tooClose(both[0], .init(id: UUID(), samples: [loop(1)])), "unless one of them takes either way")
    }

    func testMoreDrawingsHelpAndStrangersStayOut() {
        var hand = Hand()
        let zed = Self.kinds[4].1
        var samples: [[Pt]] = []
        for _ in 0..<PadShape.maxSamples {
            let s = hand.draw(zed)
            XCTAssertTrue(ShapeRecognizer.fits(s, with: samples))
            samples.append(s)
        }
        for other in Self.kinds where other.0 != "zed" { XCTAssertFalse(ShapeRecognizer.fits(other.1, with: Array(samples.prefix(3))), other.0) }
        // A sloppy one that is missed at first is caught once it has been added.
        let id = UUID(), few = Array(samples.prefix(3))
        let narrow = stride(from: 1.0, to: 0.1, by: -0.05).map { w in zed.map { Pt(x: 60 + ($0.x - 60) * w, y: $0.y) } }
        guard let odd = narrow.first(where: { ShapeRecognizer.distance($0, toShape: few) > ShapeRecognizer.acceptDistance + 0.03 }) else {
            return XCTFail("no sloppy version found")
        }
        XCTAssertTrue(ShapeRecognizer.fits(odd, with: few), "it may join as an extra drawing")
        XCTAssertEqual(ShapeRecognizer.recognize(odd, among: [.init(id: id, samples: few)]), .none)
        guard case .match = ShapeRecognizer.recognize(hand.draw(odd, wobble: 0.5, tilt: 0.05), among: [.init(id: id, samples: few + [odd])]) else {
            return XCTFail("still missed")
        }
    }

    func testPracticeVerdicts() {
        let loop = PadShape(name: "Loop", samples: [Starter.loop(1)], action: .builtIn(.copy))
        let roof = PadShape(name: "Roof", samples: [Starter.roof(1)], action: .builtIn(.paste))
        let twin = PadShape(name: "Twin", samples: [Starter.loop(0.9)], action: .builtIn(.cut))
        XCTAssertEqual(PracticeSheet.judge(Starter.loop(1.1), among: [loop, roof]), .hit(loop.id))
        XCTAssertEqual(PracticeSheet.judge([Pt(x: 1, y: 1), Pt(x: 4, y: 1)], among: [loop, roof]), .tooShort)
        guard case .between(let a, let b) = PracticeSheet.judge(Starter.loop(1), among: [loop, roof, twin]) else { return XCTFail("not between") }
        XCTAssertEqual(Set([a, b]), [loop.id, twin.id])
        guard case .miss = PracticeSheet.judge(Self.pts((60, 15), (60, 58)), among: [loop, roof]) else { return XCTFail("not a miss") }
        XCTAssertEqual(PracticeSheet.judge(Starter.loop(1), among: []), .miss(nearest: nil))
        XCTAssertEqual(PracticeSheet.owner(of: Starter.loop(1), besides: roof.id, among: [loop, roof])?.id, loop.id)
        XCTAssertNil(PracticeSheet.owner(of: Starter.loop(1), besides: loop.id, among: [loop, roof]))
    }

    func testStarterShapesAreFarApart() {
        let s = Starter.everywhere.shapes
        for i in s.indices { for j in s.indices where j > i { XCTAssertFalse(ShapeRecognizer.tooClose(s[i].samples, s[j].samples)) } }
    }

    func testOddInput() {
        XCTAssertEqual(ShapeRecognizer.recognize([], among: [.init(id: UUID(), samples: [Starter.loop(1)])]), .none)
        XCTAssertEqual(ShapeRecognizer.recognize([Pt(x: 1, y: 1)], among: [.init(id: UUID(), samples: [Starter.loop(1)])]), .none)
        XCTAssertEqual(ShapeRecognizer.recognize(Starter.loop(1), among: []), .none)
    }

    func testFastEnough() {
        let shapes = (0..<4).flatMap { _ in Self.kinds.map { ShapeRecognizer.Known(id: UUID(), samples: [$0.1, $0.1, $0.1]) } }
        let t = Date()
        _ = ShapeRecognizer.recognize(Starter.loop(1), among: shapes)
        let ms = Date().timeIntervalSince(t) * 1000
        print("RECOGNISE 40 shapes: \(ms) ms (debug)")
        XCTAssertLessThan(ms, 400)
    }
}
