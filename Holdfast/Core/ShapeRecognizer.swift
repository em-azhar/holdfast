import Foundation

/// Compares a one-stroke drawing with the shapes the user taught.
/// Size and position never matter. Tilt matters a little, so "up" and "right" stay different.
enum ShapeRecognizer {
    struct Known {
        var id: UUID
        var samples: [[Pt]]
        var oneWay = false
    }

    struct Match: Equatable {
        var id: UUID
        var distance: Double
    }

    enum Result: Equatable {
        case match(Match)
        /// Two shapes fit about equally well, so nothing should run.
        case ambiguous
        case none
    }

    static let sampleCount = 48
    static let acceptDistance = 0.30
    static let clearMargin = 0.07
    static let closedGap = 0.24
    /// How far an extra drawing may be from the ones a shape already has.
    static let stretchDistance = 0.55
    private static let tilts = [-0.24, -0.12, 0, 0.12, 0.24]

    static func recognize(_ stroke: [Pt], among shapes: [Known]) -> Result { judge(rank(stroke, among: shapes)) }

    /// Every shape with its distance, nearest first.
    static func rank(_ stroke: [Pt], among shapes: [Known]) -> [Match] {
        shapes
            .map { Match(id: $0.id, distance: distance(stroke, toShape: $0.samples, eitherWay: !$0.oneWay)) }
            .sorted { $0.distance < $1.distance }
    }

    static func judge(_ ranked: [Match]) -> Result {
        guard let best = ranked.first, best.distance <= acceptDistance else { return .none }
        if ranked.count > 1, ranked[1].distance - best.distance < clearMargin { return .ambiguous }
        return .match(best)
    }

    static func distance(_ stroke: [Pt], toShape samples: [[Pt]], eitherWay: Bool = true) -> Double {
        samples.map { distance(stroke, $0, eitherWay: eitherWay) }.min() ?? .infinity
    }

    /// How far apart two shapes are, as taught. Small means they would be confused.
    static func separation(_ a: [[Pt]], _ b: [[Pt]], eitherWay: Bool = true) -> Double {
        a.map { distance($0, toShape: b, eitherWay: eitherWay) }.min() ?? .infinity
    }

    static func tooClose(_ a: [[Pt]], _ b: [[Pt]], eitherWay: Bool = true) -> Bool {
        separation(a, b, eitherWay: eitherWay) < acceptDistance * 0.75
    }

    /// Two loops only stay apart by direction when both of them insist on theirs.
    static func tooClose(_ a: Known, _ b: Known) -> Bool {
        tooClose(a.samples, b.samples, eitherWay: !(a.oneWay && b.oneWay))
    }

    /// May this drawing join the others? The first three have to agree. After that a shape can stretch a bit,
    /// because an extra drawing is there to teach it something new.
    static func fits(_ stroke: [Pt], with samples: [[Pt]], eitherWay: Bool = true) -> Bool {
        if samples.count < 3 { return consistent(samples + [stroke], eitherWay: eitherWay) }
        return distance(stroke, toShape: samples, eitherWay: eitherWay) <= stretchDistance
    }

    /// Do the drawings of one lesson agree with each other?
    static func consistent(_ samples: [[Pt]], eitherWay: Bool = true) -> Bool {
        for i in samples.indices {
            for j in samples.indices where j > i {
                if distance(samples[i], samples[j], eitherWay: eitherWay) > acceptDistance * 1.25 { return false }
            }
        }
        return true
    }

    static func distance(_ a: [Pt], _ b: [Pt], eitherWay: Bool = true) -> Double {
        let a = trimOverlap(clean(a)), b = trimOverlap(clean(b))
        guard a.count > 1, b.count > 1 else { return .infinity }
        if isClosed(a), isClosed(b) { return loopDistance(a, b, eitherWay: eitherWay) }
        let p = normalize(resample(a, count: sampleCount, loop: false))
        let q = normalize(resample(b, count: sampleCount, loop: false))
        return tilts.map { mean(rotate(p, by: $0), q, shift: 0, reversed: false) }.min() ?? .infinity
    }

    // MARK: Pieces

    private static func loopDistance(_ a: [Pt], _ b: [Pt], eitherWay: Bool) -> Double {
        let p = normalize(resample(a, count: sampleCount, loop: true))
        let q = normalize(resample(b, count: sampleCount, loop: true))
        var best = Double.infinity
        for tilt in tilts {
            let r = rotate(p, by: tilt)
            for shift in 0..<sampleCount {
                best = min(best, mean(r, q, shift: shift, reversed: false))
                if eitherWay { best = min(best, mean(r, q, shift: shift, reversed: true)) }
            }
        }
        return best
    }

    private static func mean(_ a: [Pt], _ b: [Pt], shift: Int, reversed: Bool) -> Double {
        let n = a.count
        var sum = 0.0
        for i in 0..<n {
            let j = reversed ? (shift - i + n) % n : (i + shift) % n
            sum += a[i].distance(to: b[j])
        }
        return sum / Double(n)
    }

    static func clean(_ p: [Pt]) -> [Pt] {
        var out: [Pt] = []
        for q in p where out.last.map({ $0.distance(to: q) > 0.05 }) ?? true { out.append(q) }
        return out
    }

    static func length(_ p: [Pt]) -> Double {
        zip(p, p.dropFirst()).reduce(0) { $0 + $1.0.distance(to: $1.1) }
    }

    static func isClosed(_ p: [Pt]) -> Bool {
        guard let a = p.first, let b = p.last else { return false }
        let l = length(p)
        // A there-and-back line also ends where it began, but it has no width. Check the area.
        return l > 0 && a.distance(to: b) / l < closedGap && abs(area(p)) / (l * l) > 0.025
    }

    private static func area(_ p: [Pt]) -> Double {
        var s = 0.0
        for i in p.indices {
            let q = p[(i + 1) % p.count]
            s += p[i].x * q.y - q.x * p[i].y
        }
        return s / 2
    }

    /// People run past the start when closing a circle. Cut the extra tail off.
    static func trimOverlap(_ p: [Pt]) -> [Pt] {
        guard p.count > 8, let first = p.first else { return p }
        let total = length(p)
        guard total > 0 else { return p }
        var run = 0.0
        var best: (index: Int, d: Double)?
        for i in 1..<p.count {
            run += p[i].distance(to: p[i - 1])
            if run > total * 0.72 {
                let d = p[i].distance(to: first)
                if best == nil || d < best!.d { best = (i, d) }
            }
        }
        guard let best, best.d < total * 0.05, best.index < p.count - 1 else { return p }
        return Array(p[0...best.index])
    }

    static func resample(_ points: [Pt], count: Int, loop: Bool) -> [Pt] {
        let p = loop ? points + [points[0]] : points
        let total = length(p)
        guard total > 0 else { return Array(repeating: p[0], count: count) }
        let step = total / Double(loop ? count : count - 1)
        var out: [Pt] = []
        var segment = 1, walked = 0.0
        for i in 0..<count {
            let target = Double(i) * step
            while segment < p.count - 1, walked + p[segment].distance(to: p[segment - 1]) < target {
                walked += p[segment].distance(to: p[segment - 1])
                segment += 1
            }
            let a = p[segment - 1], b = p[segment]
            let d = a.distance(to: b)
            let t = d > 0 ? min(1, max(0, (target - walked) / d)) : 0
            out.append(Pt(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
        }
        return out
    }

    private static func normalize(_ p: [Pt]) -> [Pt] {
        let n = Double(p.count)
        let cx = p.reduce(0) { $0 + $1.x } / n, cy = p.reduce(0) { $0 + $1.y } / n
        let rms = (p.reduce(0) { $0 + pow($1.x - cx, 2) + pow($1.y - cy, 2) } / n).squareRoot()
        let s = rms > 0 ? 1 / rms : 1
        return p.map { Pt(x: ($0.x - cx) * s, y: ($0.y - cy) * s) }
    }

    private static func rotate(_ p: [Pt], by a: Double) -> [Pt] {
        let c = cos(a), s = sin(a)
        return p.map { Pt(x: $0.x * c - $0.y * s, y: $0.x * s + $0.y * c) }
    }
}
