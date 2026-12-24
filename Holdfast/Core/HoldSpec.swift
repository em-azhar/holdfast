import Foundation

enum Modifier: String, Codable, CaseIterable, Hashable {
    case command, option, control, shift, fn

    var symbol: String {
        switch self {
        case .command: return "⌘"
        case .option: return "⌥"
        case .control: return "⌃"
        case .shift: return "⇧"
        case .fn: return "fn"
        }
    }
    var name: String { self == .fn ? "fn" : rawValue.capitalized }
}

enum Side: String, Codable, CaseIterable, Hashable {
    case either, left, right
}

/// A real key on the keyboard, as opposed to "Command, whichever one".
struct PhysicalModifier: Hashable {
    var modifier: Modifier
    var side: Side

    /// Device-specific bits that macOS puts in the low half of the event flags.
    static let bits: [(UInt64, PhysicalModifier)] = [
        (0x0000_0001, .init(modifier: .control, side: .left)),
        (0x0000_2000, .init(modifier: .control, side: .right)),
        (0x0000_0002, .init(modifier: .shift, side: .left)),
        (0x0000_0004, .init(modifier: .shift, side: .right)),
        (0x0000_0008, .init(modifier: .command, side: .left)),
        (0x0000_0010, .init(modifier: .command, side: .right)),
        (0x0000_0020, .init(modifier: .option, side: .left)),
        (0x0000_0040, .init(modifier: .option, side: .right)),
        (0x0080_0000, .init(modifier: .fn, side: .either)),
    ]

    static func pressed(flags: UInt64) -> Set<PhysicalModifier> {
        Set(bits.filter { flags & $0.0 != 0 }.map(\.1))
    }
}

/// The key, or keys, that turn the pad on.
struct HoldSpec: Codable, Hashable {
    var keys: [Modifier: Side] = [.command: .right]

    static let standard = HoldSpec()

    /// Exactly these modifiers and no others.
    func matches(_ pressed: Set<PhysicalModifier>) -> Bool {
        guard !keys.isEmpty, !pressed.isEmpty else { return false }
        for (modifier, side) in keys {
            let down = pressed.filter { $0.modifier == modifier }
            if down.isEmpty { return false }
            if modifier != .fn, side != .either, down != [PhysicalModifier(modifier: modifier, side: side)] { return false }
        }
        return pressed.allSatisfy { keys[$0.modifier] != nil }
    }

    var label: String {
        Modifier.allCases.compactMap { m in
            guard let side = keys[m] else { return nil }
            if m == .fn || side == .either { return m.symbol }
            return "\(side.rawValue) \(m.symbol)"
        }.joined(separator: " + ")
    }
}
