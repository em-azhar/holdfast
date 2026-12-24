import AppKit
import CoreAudio
import AudioToolbox

/// Something with a level from 0 to 1.
protocol LevelControl {
    func read() -> Double?
    func write(_ v: Double) -> Bool
}

// MARK: Volume

struct VolumeControl: LevelControl {
    private static func address(_ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private var output: AudioDeviceID? {
        var id = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var a = Self.address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal)
        let ok = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id)
        return ok == noErr && id != 0 ? id : nil
    }

    func read() -> Double? {
        guard let output else { return nil }
        var v = Float32(0), size = UInt32(MemoryLayout<Float32>.size)
        var a = Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput)
        guard AudioObjectHasProperty(output, &a),
              AudioObjectGetPropertyData(output, &a, 0, nil, &size, &v) == noErr else { return nil }
        return Double(v)
    }

    func write(_ v: Double) -> Bool {
        guard let output else { return false }
        var f = Float32(min(1, max(0, v)))
        var a = Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput)
        var canSet = DarwinBoolean(false)
        guard AudioObjectHasProperty(output, &a), AudioObjectIsPropertySettable(output, &a, &canSet) == noErr,
              canSet.boolValue else { return false }
        let ok = AudioObjectSetPropertyData(output, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &f) == noErr
        // Turning the sound up while muted should be heard, like the volume keys do.
        if ok, f > 0, muted == true { muted = false }
        return ok
    }

    var muted: Bool? {
        get {
            guard let output else { return nil }
            var m = UInt32(0), size = UInt32(MemoryLayout<UInt32>.size)
            var a = Self.address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)
            guard AudioObjectHasProperty(output, &a),
                  AudioObjectGetPropertyData(output, &a, 0, nil, &size, &m) == noErr else { return nil }
            return m != 0
        }
        nonmutating set {
            guard let output, let newValue else { return }
            var m: UInt32 = newValue ? 1 : 0
            var a = Self.address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)
            AudioObjectSetPropertyData(output, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &m)
        }
    }
}

// MARK: Screen

/// Brightness of the display the pointer is on, or the built-in one if that display has no control.
struct BrightnessControl: LevelControl {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias Can = @convention(c) (CGDirectDisplayID) -> Bool
    private static let library = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)

    private static func symbol<T>(_ n: String, as t: T.Type) -> T? {
        guard let library, let p = dlsym(library, n) else { return nil }
        return unsafeBitCast(p, to: t)
    }

    private var display: CGDirectDisplayID? {
        guard let can = Self.symbol("DisplayServicesCanChangeBrightness", as: Can.self) else { return nil }
        var under = CGDirectDisplayID(0), n = UInt32(0)
        let p = CGEvent(source: nil)?.location ?? .zero
        CGGetDisplaysWithPoint(p, 1, &under, &n)
        if n > 0, can(under) { return under }
        var all = [CGDirectDisplayID](repeating: 0, count: 16)
        CGGetActiveDisplayList(16, &all, &n)
        return all.prefix(Int(n)).first { CGDisplayIsBuiltin($0) != 0 && can($0) }
    }

    func read() -> Double? {
        guard let display, let get = Self.symbol("DisplayServicesGetBrightness", as: Get.self) else { return nil }
        var v: Float = 0
        return get(display, &v) == 0 ? Double(v) : nil
    }

    func write(_ v: Double) -> Bool {
        guard let display, let set = Self.symbol("DisplayServicesSetBrightness", as: Set.self) else { return false }
        return set(display, Float(min(1, max(0, v)))) == 0
    }
}

/// Light behind the keys. Private class, reached through the Objective-C runtime.
struct KeyboardLightControl: LevelControl {
    private static let client: NSObject? = {
        dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_NOW)
        return (NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type)?.init()
    }()

    private var keyboard: UInt64? {
        let s = NSSelectorFromString("copyKeyboardBacklightIDs")
        guard let c = Self.client, c.responds(to: s) else { return nil }
        let ids = c.perform(s)?.takeRetainedValue() as? [NSNumber]
        return ids?.first?.uint64Value
    }

    func read() -> Double? {
        let s = NSSelectorFromString("brightnessForKeyboard:")
        guard let c = Self.client, let keyboard, c.responds(to: s) else { return nil }
        typealias F = @convention(c) (NSObject, Selector, UInt64) -> Float
        return Double(unsafeBitCast(c.method(for: s), to: F.self)(c, s, keyboard))
    }

    func write(_ v: Double) -> Bool {
        let s = NSSelectorFromString("setBrightness:forKeyboard:")
        guard let c = Self.client, let keyboard, c.responds(to: s) else { return false }
        typealias F = @convention(c) (NSObject, Selector, Float, UInt64) -> Bool
        return unsafeBitCast(c.method(for: s), to: F.self)(c, s, Float(min(1, max(0, v))), keyboard)
    }
}

// MARK: Windows and lock

enum MacControl {
    private typealias Notify = @convention(c) (CFString, Int32) -> Void
    private static let dock: Notify? = {
        guard let p = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CoreDockSendNotification") else { return nil }
        return unsafeBitCast(p, to: Notify.self)
    }()

    static var canTalkToDock: Bool { dock != nil }

    static func missionControl() { send("com.apple.expose.awake") }
    static func appWindows() { send("com.apple.expose.front.awake") }
    static func showDesktop() { send("com.apple.showdesktop.awake") }

    private static func send(_ name: String) {
        if let dock { dock(name as CFString, 0) } else {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Mission Control.app"))
        }
    }

    static func lock() -> Bool {
        guard let lib = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_NOW),
              let p = dlsym(lib, "SACLockScreenImmediate") else { return false }
        typealias F = @convention(c) () -> Int32
        _ = unsafeBitCast(p, to: F.self)()
        return true
    }

    static func sleepDisplay() { run("/usr/bin/pmset", ["displaysleepnow"]) }

    static func run(_ tool: String, _ arguments: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = arguments
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
    }

    /// Runs a tool and hands back what it printed, away from the main thread.
    static func output(_ tool: String, _ arguments: [String]) async -> String {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async {
                let p = Process(), pipe = Pipe()
                p.executableURL = URL(fileURLWithPath: tool)
                p.arguments = arguments
                p.standardOutput = pipe
                p.standardError = FileHandle.nullDevice
                guard (try? p.run()) != nil else { return done.resume(returning: "") }
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                done.resume(returning: String(decoding: data, as: UTF8.self))
            }
        }
    }
}
