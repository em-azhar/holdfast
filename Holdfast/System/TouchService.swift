import Foundation
import IOKit
import AppKit

/// Reads raw finger positions from every connected trackpad.
///
/// macOS has no public call for this outside your own windows, so it uses MultitouchSupport,
/// loaded at run time. If Apple ever removes it, the app says so instead of crashing.
final class TouchService {
    static let shared = TouchService()

    struct Device {
        var ref: UnsafeRawPointer
        var id: UInt64
        var size: PadSize
    }

    private typealias Callback = @convention(c) (UnsafeMutableRawPointer?, UnsafeRawPointer?, Int32, Double, Int32) -> Int32
    private typealias CreateList = @convention(c) () -> Unmanaged<CFArray>?
    private typealias Register = @convention(c) (UnsafeRawPointer, Callback) -> Void
    private typealias Start = @convention(c) (UnsafeRawPointer, Int32) -> Int32
    private typealias Stop = @convention(c) (UnsafeRawPointer) -> Int32
    private typealias Dimensions = @convention(c) (UnsafeRawPointer, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32
    private typealias DeviceID = @convention(c) (UnsafeRawPointer, UnsafeMutablePointer<UInt64>) -> Int32

    static let library = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
    static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let library, let p = dlsym(library, name) else { return nil }
        return unsafeBitCast(p, to: type)
    }

    /// Called on the main thread. The device id tells pads apart when two are connected.
    var onFrame: (UInt64, [Contact], Double) -> Void = { _, _, _ in }
    var onDevicesChanged: () -> Void = {}

    private(set) var devices: [Device] = []
    /// Device lists stay alive on purpose: freeing one while its last frame is in flight crashes.
    private var keepAlive: [CFArray] = []
    private var running = false
    private var ports: IONotificationPortRef?
    private var iterators: [io_iterator_t] = []
    private var restart: DispatchWorkItem?

    private let lock = NSLock()
    private var wanted = false
    private var touching: [UInt64: Set<Int>] = [:]
    private var idsByRef: [UInt: Device] = [:]

    var available: Bool { Self.library != nil && Self.symbol("MTDeviceCreateList", as: CreateList.self) != nil }

    /// Frames are only sent on while someone needs them, so an idle app costs next to nothing.
    func setWanted(_ on: Bool) {
        lock.lock(); wanted = on; lock.unlock()
    }

    /// Fingers that are on a pad right now, by device.
    func currentTouches() -> [UInt64: Set<Int>] {
        lock.lock(); defer { lock.unlock() }
        return touching
    }

    func size(of id: UInt64) -> PadSize { devices.first { $0.id == id }?.size ?? .standard }

    func start() {
        guard !running else { return }
        running = true
        connect()
        watchHardware()
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(woke), name: NSWorkspace.didWakeNotification, object: nil)
        center.addObserver(self, selector: #selector(woke), name: NSWorkspace.screensDidWakeNotification, object: nil)
    }

    @objc private func woke() { reconnect(after: 1) }

    private func reconnect(after delay: Double) {
        restart?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.connect() }
        restart = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func connect() {
        let stop = Self.symbol("MTDeviceStop", as: Stop.self)
        devices.forEach { _ = stop?($0.ref) }
        devices = []
        lock.lock(); idsByRef = [:]; touching = [:]; lock.unlock()

        guard let create = Self.symbol("MTDeviceCreateList", as: CreateList.self),
              let register = Self.symbol("MTRegisterContactFrameCallback", as: Register.self),
              let begin = Self.symbol("MTDeviceStart", as: Start.self),
              let list = create()?.takeRetainedValue() else { return }
        keepAlive.append(list)

        for i in 0..<CFArrayGetCount(list) {
            guard let raw = CFArrayGetValueAtIndex(list, i) else { continue }
            var w: Int32 = 0, h: Int32 = 0
            _ = Self.symbol("MTDeviceGetSensorSurfaceDimensions", as: Dimensions.self)?(raw, &w, &h)
            let size = PadSize(width: Double(w) / 100, height: Double(h) / 100)
            // A Touch Bar or a mouse surface also shows up in this list. Those are not pads.
            guard size.width > 60, size.height > 40 else { continue }
            var id: UInt64 = 0
            _ = Self.symbol("MTDeviceGetDeviceID", as: DeviceID.self)?(raw, &id)
            let device = Device(ref: raw, id: id, size: size)
            devices.append(device)
            lock.lock(); idsByRef[UInt(bitPattern: raw)] = device; lock.unlock()
            register(raw, touchFrame)
            _ = begin(raw, 0)
        }
        onDevicesChanged()
    }

    // Layout of one finger record, 96 bytes: id at 16, state at 20, position at 32, long axis at 60.
    private static let stride = 96

    fileprivate func receive(_ ref: UnsafeMutableRawPointer?, _ data: UnsafeRawPointer?, _ count: Int32, _ time: Double) {
        guard let ref else { return }
        lock.lock()
        guard let device = idsByRef[UInt(bitPattern: ref)] else { lock.unlock(); return }
        var contacts: [Contact] = []
        if let data {
            for i in 0..<Int(count) {
                let f = data + i * Self.stride
                let state = f.load(fromByteOffset: 20, as: Int32.self)
                // 3 and 4 are touching. The rest are hovering, lifting or gone.
                guard state == 3 || state == 4 else { continue }
                // A palm or the side of a hand is much longer than a fingertip.
                guard f.load(fromByteOffset: 60, as: Float.self) < 22 else { continue }
                let x = Double(f.load(fromByteOffset: 32, as: Float.self))
                let y = Double(f.load(fromByteOffset: 36, as: Float.self))
                contacts.append(Contact(id: Int(f.load(fromByteOffset: 16, as: Int32.self)),
                                        at: Pt(x: x * device.size.width, y: y * device.size.height)))
            }
        }
        touching[device.id] = Set(contacts.map(\.id))
        let send = wanted
        lock.unlock()
        guard send else { return }
        let now = ProcessInfo.processInfo.systemUptime
        DispatchQueue.main.async { self.onFrame(device.id, contacts, now) }
    }

    // MARK: Trackpads coming and going

    private func watchHardware() {
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        ports = port
        CFRunLoopAddSource(CFRunLoopGetMain(), IONotificationPortGetRunLoopSource(port).takeUnretainedValue(), .commonModes)
        let me = Unmanaged.passUnretained(self).toOpaque()
        for kind in [kIOFirstMatchNotification, kIOTerminatedNotification] {
            var it: io_iterator_t = 0
            IOServiceAddMatchingNotification(port, kind, IOServiceMatching("AppleMultitouchDevice"), { ctx, it in
                TouchService.drain(it)
                guard let ctx else { return }
                Unmanaged<TouchService>.fromOpaque(ctx).takeUnretainedValue().reconnect(after: 0.6)
            }, me, &it)
            Self.drain(it)
            iterators.append(it)
        }
    }

    private static func drain(_ it: io_iterator_t) {
        while case let s = IOIteratorNext(it), s != 0 { IOObjectRelease(s) }
    }
}

private func touchFrame(_ device: UnsafeMutableRawPointer?, _ data: UnsafeRawPointer?, _ count: Int32,
                        _ time: Double, _ frame: Int32) -> Int32 {
    TouchService.shared.receive(device, data, count, time)
    return 0
}
