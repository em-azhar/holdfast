import Foundation

/// A point in millimetres on the trackpad, origin at the bottom left.
struct Pt: Codable, Hashable {
    var x: Double
    var y: Double
    func distance(to o: Pt) -> Double { hypot(x - o.x, y - o.y) }
}

struct PadSize: Equatable {
    var width: Double
    var height: Double
    static let standard = PadSize(width: 124.8, height: 76.8)
}

/// One finger that is really touching. Position is in millimetres.
struct Contact: Equatable {
    var id: Int
    var at: Pt
}

enum Edge: String, Codable, CaseIterable, Hashable {
    case left, right, bottom
}

enum Zone: Equatable {
    case edge(Edge)
    case button(Int)
    case middle
    case off
}

/// Which parts of the pad are switched on, and how big they are.
struct ZoneMap: Equatable {
    var left = true
    var right = true
    var bottom = false
    var buttonWeights: [Double] = [1, 1, 1]
    var shapes = true
    var size = PadSize.standard
    var sideDepth = 15.0
    var topDepth = 17.0
    var bottomDepth = 13.0

    func zone(at p: Pt) -> Zone {
        if !buttonWeights.isEmpty, p.y >= size.height - topDepth { return .button(buttonIndex(x: p.x)) }
        if left, p.x <= sideDepth { return .edge(.left) }
        if right, p.x >= size.width - sideDepth { return .edge(.right) }
        if bottom, p.y <= bottomDepth { return .edge(.bottom) }
        return shapes ? .middle : .off
    }

    func buttonIndex(x: Double) -> Int {
        let total = buttonWeights.reduce(0, +)
        guard total > 0 else { return 0 }
        var edge = 0.0
        for (i, w) in buttonWeights.enumerated() {
            edge += w / total * size.width
            if x < edge { return i }
        }
        return buttonWeights.count - 1
    }
}

enum PadEvent: Equatable {
    case pointerLock(Bool)
    case sliderBegan(Edge)
    /// Movement in millimetres. Up and right are positive.
    case sliderMoved(Edge, Double, fine: Bool)
    case sliderEnded(Edge)
    case buttonHover(Int?)
    case buttonPressed(Int)
    case strokeBegan([Pt])
    case strokePoint(Pt)
    case strokeEnded([Pt])
    case strokeCancelled
}

/// Turns finger positions into pad events while the key is held.
/// Knows nothing about macOS, so it can be driven by made-up fingers in tests.
final class PadEngine {
    enum Phase: Equatable {
        case idle
        /// macOS has the trackpad until every finger is off it.
        case handsOff
        case pending(Zone)
        case slider(Edge)
        case button(Int?)
        case stroke
        /// The button already ran on a press; wait for the finger to lift.
        case spent
    }

    private struct Track {
        var start: Pt
        var last: Pt
        var since: Double
        var travel = 0.0
        var wasDownBeforeHold = false
        /// Stayed in one place for a while, like a resting thumb.
        var settled = false
    }

    // Distances in millimetres, times in seconds.
    static let sliderSlop = 1.5
    /// A thumb likes to rest along the bottom, and it drifts. It has to mean it before the bottom edge answers.
    static let settledSlop = 4.0
    static let strokeSlop = 3.0
    static let minStroke = 14.0
    static let fineDistance = 25.0
    static let fineFactor = 0.3
    static let clickGrace = 0.35

    var map = ZoneMap()
    var emit: (PadEvent) -> Void = { _ in }

    private(set) var held = false
    private(set) var phase: Phase = .idle
    private(set) var pointerLocked = false

    private var tracks: [Int: Track] = [:]
    private var primary: Int?
    private var path: [Pt] = []
    private var downBeforeHold: Set<Int> = []
    private var swallowClicksUntil = -1.0
    private var swallowedDown = false

    // MARK: Hold key

    func beginHold(touching: Set<Int>, time: Double) {
        guard !held else { return }
        held = true
        downBeforeHold = touching
        tracks = [:]
        primary = nil
        phase = .idle
    }

    /// `clean` is a normal key release. Otherwise the hold was interrupted, for example by a shortcut.
    func endHold(clean: Bool, time: Double) {
        guard held else { return }
        switch phase {
        case .slider(let e):
            emit(.sliderEnded(e))
            swallowClicksUntil = time + Self.clickGrace
        case .stroke:
            // People often let go of the key a hair before the finger, so a real line still counts.
            finishStroke(evaluate: clean)
            swallowClicksUntil = time + Self.clickGrace
        case .button:
            emit(.buttonHover(nil))
        default: break
        }
        held = false
        tracks = [:]
        primary = nil
        phase = .idle
        updateLock()
    }

    // MARK: Fingers

    func process(_ contacts: [Contact], time: Double) {
        guard held else { return }
        updateTracks(contacts, time: time)

        if contacts.isEmpty {
            lift(time: time)
            primary = nil
            phase = .idle
            updateLock()
            return
        }
        if phase == .handsOff { return }

        if let p = primary, tracks[p] == nil {
            lift(time: time)
            primary = nil
            // Something else is still on the pad (usually a resting thumb): let a new finger start fresh.
            phase = .idle
        }

        // A thumb that was already parked can look like the working finger until the real one lands.
        if contacts.count > 1, let p = primary, case .pending = phase, isParked(p, time: time) {
            primary = nil
            phase = .idle
        }

        let working = contacts.filter { !isResting($0.id, among: contacts.count, time: time) }
        if working.count > 1 || (primary == nil && working.isEmpty) {
            if working.count > 1 { giveBack() }
            updateLock()
            return
        }
        guard let finger = working.first ?? contacts.first(where: { $0.id == primary }) else { return }

        if primary == nil {
            start(finger)
        } else if primary == finger.id {
            move(finger)
        }
        updateLock()
    }

    private func updateTracks(_ contacts: [Contact], time: Double) {
        let ids = Set(contacts.map(\.id))
        tracks = tracks.filter { ids.contains($0.key) }
        downBeforeHold.formIntersection(ids)
        for c in contacts {
            if var t = tracks[c.id] {
                t.travel = max(t.travel, c.at.distance(to: t.start))
                t.last = c.at
                if t.travel < 1, t.wasDownBeforeHold || time - t.since > 0.3 { t.settled = true }
                tracks[c.id] = t
            } else {
                tracks[c.id] = Track(start: c.at, last: c.at, since: time,
                                     wasDownBeforeHold: downBeforeHold.contains(c.id))
            }
        }
    }

    /// A thumb parked near the bottom of the pad must not count as a second finger.
    private func isResting(_ id: Int, among count: Int, time: Double) -> Bool {
        count > 1 && id != primary && isParked(id, time: time)
    }

    private func isParked(_ id: Int, time: Double) -> Bool {
        guard let t = tracks[id] else { return false }
        let parked = t.wasDownBeforeHold || time - t.since > 0.3
        // Once it has settled it may drift a little and is still a resting thumb.
        return parked && t.travel < (t.settled ? Self.settledSlop : 2.0) && t.start.y < map.size.height * 0.25
    }

    private func start(_ c: Contact) {
        primary = c.id
        path = [c.at]
        let zone = map.zone(at: c.at)
        switch zone {
        case .off:
            phase = .handsOff
        case .button(let i):
            if tracks[c.id]?.wasDownBeforeHold == true {
                // The finger was only parked there when the key went down. Not a button press.
                phase = .handsOff
            } else {
                phase = .button(i)
                emit(.buttonHover(i))
            }
        case .edge, .middle:
            phase = .pending(zone)
        }
    }

    private func move(_ c: Contact) {
        let previous = path.last ?? c.at
        guard let first = path.first else { return }
        if c.at != previous { path.append(c.at) }
        let dx = c.at.x - first.x, dy = c.at.y - first.y

        switch phase {
        case .pending(.middle):
            if hypot(dx, dy) >= Self.strokeSlop { beginStroke() }

        case .pending(.edge(let e)):
            let along = abs(e == .bottom ? dx : dy), across = abs(e == .bottom ? dy : dx)
            let slop = e == .bottom && tracks[c.id]?.settled == true ? Self.settledSlop : Self.sliderSlop
            if along >= slop, along >= across {
                phase = .slider(e)
                emit(.sliderBegan(e))
            } else if across >= 4 {
                // Heading into the middle: this is the start of a shape, not a slide.
                if map.shapes { beginStroke() } else { giveBack() }
            }

        case .slider(let e):
            let delta = e == .bottom ? c.at.x - previous.x : c.at.y - previous.y
            guard delta != 0 else { return }
            let fine = inward(c.at, from: e) > Self.fineDistance
            emit(.sliderMoved(e, fine ? delta * Self.fineFactor : delta, fine: fine))

        case .button(let current):
            let rowBottom = map.size.height - map.topDepth
            if c.at.y < rowBottom - 3 {
                emit(.buttonHover(nil))
                if map.shapes { beginStroke() } else { phase = .button(nil) }
            } else {
                let now = map.buttonIndex(x: c.at.x)
                if now != current {
                    phase = .button(now)
                    emit(.buttonHover(now))
                }
            }

        case .stroke:
            if c.at.distance(to: previous) > 0 { emit(.strokePoint(c.at)) }

        default: break
        }
    }

    private func inward(_ p: Pt, from e: Edge) -> Double {
        switch e {
        case .left: return p.x - map.sideDepth
        case .right: return map.size.width - map.sideDepth - p.x
        case .bottom: return p.y - map.bottomDepth
        }
    }

    private func beginStroke() {
        phase = .stroke
        emit(.strokeBegan(path))
    }

    private func finishStroke(evaluate: Bool) {
        let length = zip(path, path.dropFirst()).reduce(0) { $0 + $1.0.distance(to: $1.1) }
        emit(evaluate && length >= Self.minStroke ? .strokeEnded(path) : .strokeCancelled)
    }

    private func lift(time: Double) {
        switch phase {
        case .slider(let e):
            emit(.sliderEnded(e))
            swallowClicksUntil = time + Self.clickGrace
        case .button(let i):
            emit(.buttonHover(nil))
            if let i {
                emit(.buttonPressed(i))
                swallowClicksUntil = time + Self.clickGrace
            }
        case .stroke:
            finishStroke(evaluate: true)
            swallowClicksUntil = time + Self.clickGrace
        case .spent:
            swallowClicksUntil = time + Self.clickGrace
        default: break
        }
    }

    /// Stop whatever we were doing and let macOS have the trackpad until all fingers are off.
    private func giveBack() {
        switch phase {
        case .slider(let e): emit(.sliderEnded(e))
        case .button: emit(.buttonHover(nil))
        case .stroke: emit(.strokeCancelled)
        default: break
        }
        phase = .handsOff
        updateLock()
    }

    private func updateLock() {
        let lock: Bool
        switch phase {
        case .idle, .handsOff: lock = false
        default: lock = held
        }
        if lock != pointerLocked {
            pointerLocked = lock
            emit(.pointerLock(lock))
        }
    }

    // MARK: Clicks

    /// Returns true when the click belongs to the pad and must not reach the Mac.
    func mouseDown(time: Double) -> Bool {
        swallowedDown = decideMouseDown(time: time)
        return swallowedDown
    }

    func mouseUp() -> Bool {
        defer { swallowedDown = false }
        return swallowedDown
    }

    private func decideMouseDown(time: Double) -> Bool {
        guard held else { return time < swallowClicksUntil }
        switch phase {
        case .button(let i):
            if let i {
                phase = .spent
                emit(.buttonHover(nil))
                emit(.buttonPressed(i))
            }
            return true
        case .slider, .stroke, .spent:
            return true
        case .pending:
            // A press without moving is an ordinary click, and may turn into an ordinary drag.
            giveBack()
            return false
        case .idle:
            return time < swallowClicksUntil
        case .handsOff:
            return false
        }
    }
}
