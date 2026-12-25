import AppKit
import SwiftUI
import Combine

@main
enum Main {
    @MainActor static let delegate = AppDelegate()

    @MainActor static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

/// Two copies would both answer the hold key and both write the same file, for example right after an update.
/// The one that was just opened stays.
enum OtherCopies {
    static func close() {
        let me = NSRunningApplication.current
        guard let id = me.bundleIdentifier else { return }
        let older = NSRunningApplication.runningApplications(withBundleIdentifier: id).filter {
            $0.processIdentifier != me.processIdentifier && ($0.launchDate ?? .distantPast) < (me.launchDate ?? Date())
        }
        older.forEach { $0.terminate() }
        // It saves its settings on the way out, so wait for that before reading the file.
        let limit = Date().addingTimeInterval(3)
        while older.contains(where: { !$0.isTerminated }), Date() < limit {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    /// Unit tests load the app but must not touch the trackpad, the menu bar or the saved file.
    static let testing = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        || NSClassFromString("XCTestCase") != nil

    private var store: Store!
    private var pad: PadController!
    private var updates: UpdateChecker!
    private var daily: Timer?
    private var item: NSStatusItem?
    private var settings: NSWindow?
    private var guide: NSWindow?
    private var bag: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ note: Notification) {
        guard !Self.testing else { return }
        OtherCopies.close()
        store = Store()
        pad = PadController(store: store)
        updates = UpdateChecker()
        NSApp.mainMenu = Self.mainMenu()
        makeStatusItem()
        pad.start()
        if !store.settings.setupDone { showGuide() }
        // Looks every hour whether a day has passed, so it also works on a Mac that sleeps a lot.
        let t = Timer(timeInterval: 3600, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.lookForUpdate() } }
        t.tolerance = 600
        RunLoop.main.add(t, forMode: .common)
        daily = t
        lookForUpdate()
    }

    /// Not before the guide is finished, because that is where people can say no.
    private func lookForUpdate() {
        guard store.settings.checkUpdates, store.settings.setupDone else { return }
        Task { await updates.checkIfDue() }
    }

    func applicationWillTerminate(_ note: Notification) {
        guard !Self.testing else { return }
        // Never leave the pointer detached.
        CGAssociateMouseAndMouseCursorPosition(1)
        store.save()
    }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { store.settings.setupDone ? showSettings() : showGuide() }
        return true
    }

    // MARK: Menu bar

    private func makeStatusItem() {
        let i = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        i.button?.image = Self.glyph()
        i.button?.setAccessibilityLabel("Holdfast")
        let m = NSMenu()
        m.delegate = self
        i.menu = m
        item = i
        store.$settings.sink { [weak self] s in self?.item?.button?.appearsDisabled = !s.enabled }.store(in: &bag)
    }

    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        if case .newer(let v, _) = updates.state {
            add(m, "Version \(v) is out…", #selector(openUpdate))
            m.addItem(.separator())
        }
        if store.settings.enabled {
            let hint = m.addItem(withTitle: "Hold \(store.settings.hold.label)  ·  \(pad.current.name)", action: nil, keyEquivalent: "")
            hint.isEnabled = false
        }
        if store.settings.enabled, !pad.permitted { add(m, "Finish setup…", #selector(showGuide)) }
        add(m, store.settings.enabled ? "Turn off" : "Turn on", #selector(toggle))
        m.addItem(.separator())
        add(m, "Settings…", #selector(showSettings), ",")
        add(m, "Setup guide…", #selector(showGuide))
        m.addItem(.separator())
        m.addItem(withTitle: "Quit Holdfast", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    private func add(_ m: NSMenu, _ t: String, _ s: Selector, _ k: String = "") {
        m.addItem(withTitle: t, action: s, keyEquivalent: k).target = self
    }

    @objc private func openUpdate() {
        if case .newer(_, let page) = updates.state { NSWorkspace.shared.open(page) }
    }

    @objc private func toggle() { store.settings.enabled.toggle() }

    /// A pad with a finger on its edge.
    static func glyph() -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.setStroke()
            NSColor.black.setFill()
            let pad = NSBezierPath(roundedRect: NSRect(x: 1.75, y: 3.25, width: 14.5, height: 11.5), xRadius: 2.8, yRadius: 2.8)
            pad.lineWidth = 1.5
            pad.stroke()
            for y in [6.2, 8.4] { NSBezierPath(rect: NSRect(x: 11.2, y: y, width: 2.8, height: 1)).fill() }
            NSBezierPath(ovalIn: NSRect(x: 10.4, y: 9.9, width: 3.8, height: 3.8)).fill()
            return true
        }
        img.isTemplate = true
        return img
    }

    // MARK: Windows

    @objc func showSettings() {
        if settings == nil {
            settings = window("Holdfast", SettingsView(pad: pad, store: store, updates: updates, openGuide: { [weak self] in self?.showGuide() }),
                              size: NSSize(width: 900, height: 700), resizable: true)
        }
        present(settings)
    }

    @objc func showGuide() {
        if guide != nil { return present(guide) }
        guide = window("Set up Holdfast", SetupGuide(pad: pad, store: store, close: { [weak self] in self?.guide?.close() },
                                                     page: store.settings.setupDone && !pad.permitted ? 1 : 0),
                       size: NSSize(width: 600, height: 560), resizable: false)
        present(guide)
    }

    private func window<V: View>(_ title: String, _ v: V, size: NSSize, resizable: Bool) -> NSWindow {
        var style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable]
        if resizable { style.insert(.resizable) }
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: style, backing: .buffered, defer: false)
        w.title = title
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: v)
        w.setContentSize(size)
        w.delegate = self
        w.center()
        return w
    }

    private func present(_ w: NSWindow?) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        w?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ note: Notification) {
        guard let w = note.object as? NSWindow else { return }
        if w === guide { guide = nil }
        if w === settings { settings = nil }
        // The close button may be inside this view, so take it down after the click is finished.
        DispatchQueue.main.async { w.contentView = nil }
        if settings == nil, guide == nil { NSApp.setActivationPolicy(.accessory) }
    }

    /// Needed so copy, paste and close work in our own windows.
    private static func mainMenu() -> NSMenu {
        let main = NSMenu()
        func sub(_ t: String, _ items: [(String, Selector, String)]) {
            let i = main.addItem(withTitle: t, action: nil, keyEquivalent: ""), m = NSMenu(title: t)
            items.forEach { m.addItem(withTitle: $0.0, action: $0.1, keyEquivalent: $0.2) }
            i.submenu = m
        }
        sub("Holdfast", [("Hide Holdfast", #selector(NSApplication.hide(_:)), "h"), ("Quit Holdfast", #selector(NSApplication.terminate(_:)), "q")])
        sub("Edit", [("Undo", Selector(("undo:")), "z"), ("Redo", Selector(("redo:")), "Z"), ("Cut", #selector(NSText.cut(_:)), "x"),
                     ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste(_:)), "v"),
                     ("Select All", #selector(NSText.selectAll(_:)), "a")])
        sub("Window", [("Close", #selector(NSWindow.performClose(_:)), "w"), ("Minimise", #selector(NSWindow.performMiniaturize(_:)), "m")])
        return main
    }
}
