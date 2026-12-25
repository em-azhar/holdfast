import XCTest
import SwiftUI
@testable import Holdfast

/// How much work the setup window does while a finger moves. Fingers are made up.
@MainActor
final class PerfTests: XCTestCase {
    static func cpu() -> Double {
        var u = rusage()
        getrusage(RUSAGE_SELF, &u)
        func s(_ t: timeval) -> Double { Double(t.tv_sec) + Double(t.tv_usec) / 1e6 }
        return s(u.ru_utime) + s(u.ru_stime)
    }

    func testSetupWindowWhileTouching() throws {
        let s = Store(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "/s.json"))
        let pad = PadController(store: s, keys: Recorder())
        for page in [0, 1] {
            let host = NSHostingView(rootView: SetupGuide(pad: pad, store: s, close: {}, page: page))
            let w = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 600, height: 560), styleMask: [.titled], backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.contentView = host
            w.orderFrontRegardless()
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            pad.showFingers = true
            let from = Self.cpu(), t0 = Date()
            var i = 0
            while Date().timeIntervalSince(t0) < 4 {
                let a = Double(i) / 30
                pad.frame(1, [Contact(id: 1, at: Pt(x: 60 + 30 * cos(a), y: 38 + 20 * sin(a)))], t0.timeIntervalSinceReferenceDate + Double(i) / 90)
                RunLoop.main.run(until: t0.addingTimeInterval(Double(i + 1) / 90))
                i += 1
            }
            let used = (Self.cpu() - from) / Date().timeIntervalSince(t0) * 100
            print(String(format: "SETUPCPU page %d: %.1f%% for %d frames", page, used, i))
            w.orderOut(nil)
            w.contentView = nil
        }
    }
}
