import AppKit

/// Light taps in the trackpad. Uses the actuator directly because the public
/// haptics call only works for the app in front.
final class Haptics {
    static let shared = Haptics()

    private typealias Create = @convention(c) (UInt64) -> Unmanaged<CFTypeRef>?
    private typealias Open = @convention(c) (CFTypeRef) -> Int32
    private typealias Actuate = @convention(c) (CFTypeRef, Int32, UInt32, Float, Float) -> Int32

    var level = HapticLevel.light
    private var actuators: [UInt64: CFTypeRef] = [:]
    private var lastTick = 0.0

    enum Kind { case tick, confirm, limit }

    func reset() { actuators = [:] }

    func play(_ kind: Kind, device: UInt64) {
        guard level != .off else { return }
        let now = ProcessInfo.processInfo.systemUptime
        // Faster than this the taps smear into a buzz.
        if kind == .tick, now - lastTick < 0.028 { return }
        lastTick = now
        let base: Int32
        switch level {
        case .off: return
        case .light: base = 3
        case .medium: base = 4
        case .strong: base = 6
        }
        let pattern = kind == .tick ? base : (base == 3 ? 4 : 6)
        if !actuate(pattern, device: device) {
            NSHapticFeedbackManager.defaultPerformer.perform(kind == .tick ? .alignment : .levelChange, performanceTime: .now)
        }
    }

    @discardableResult
    func actuate(_ pattern: Int32, device: UInt64) -> Bool {
        guard let run = TouchService.symbol("MTActuatorActuate", as: Actuate.self) else { return false }
        if actuators[device] == nil {
            guard let make = TouchService.symbol("MTActuatorCreateFromDeviceID", as: Create.self),
                  let open = TouchService.symbol("MTActuatorOpen", as: Open.self),
                  let a = make(device)?.takeRetainedValue(), open(a) == 0 else { return false }
            actuators[device] = a
        }
        guard let a = actuators[device] else { return false }
        if run(a, pattern, 0, 0, 0) != 0 {
            actuators[device] = nil
            return false
        }
        return true
    }
}
