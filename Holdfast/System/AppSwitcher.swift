import AppKit

/// Remembers the order apps were used in.
@MainActor
final class AppSwitcher {
    static let shared = AppSwitcher()
    private var order: [pid_t] = []
    private(set) var front: NSRunningApplication?
    var onChange: () -> Void = {}

    func start() {
        front = NSWorkspace.shared.frontmostApplication
        if let front { order = [front.processIdentifier] }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                guard let self, let app else { return }
                self.order.removeAll { $0 == app.processIdentifier }
                self.order.insert(app.processIdentifier, at: 0)
                self.front = app
                self.onChange()
            }
        }
    }

    /// Regular apps, most recently used first.
    func recent() -> [NSRunningApplication] {
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && !$0.isTerminated }
        return apps.sorted { a, b in
            let i = order.firstIndex(of: a.processIdentifier) ?? .max, j = order.firstIndex(of: b.processIdentifier) ?? .max
            return i == j ? (a.localizedName ?? "") < (b.localizedName ?? "") : i < j
        }
    }

    func activate(_ app: NSRunningApplication) {
        guard let url = app.bundleURL else { app.activate(); return }
        // Opening it also brings back an app whose windows are all closed.
        let c = NSWorkspace.OpenConfiguration()
        c.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: c)
    }

    func last() {
        let r = recent()
        if r.count > 1 { activate(r[1]) }
    }
}
