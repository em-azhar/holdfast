import AppKit
import Combine

/// Joins it all: fingers and the hold key go in, actions and the indicator come out.
@MainActor
final class PadController: ObservableObject {
    let store: Store
    let engine = PadEngine()
    let hold = HoldMonitor()
    let hud: HUDModel
    let runner: ActionRunner
    private let pointer = PointerLock()
    private let touch = TouchService.shared
    private var slider: (edge: Edge, driver: SliderDriver)?
    private var activeDevice: UInt64 = 0
    private var bag: Set<AnyCancellable> = []
    private var health: Timer?
    private var awake: NSObjectProtocol?
    private var padReveal: DispatchWorkItem?
    private var lastScroll: ScrollSlider?

    @Published private(set) var current: Layout
    @Published private(set) var permitted = false
    @Published private(set) var padFound = true
    /// Live fingers and live ink. Not published from here, or every view would redraw with each frame.
    let feed = FingerFeed()
    let ink = LiveInk()
    @Published private(set) var padSize = PadSize.standard
    @Published private(set) var isHeld = false
    /// What has been tried so far, for the setup guide.
    @Published var tried: Set<TryStep> = []

    enum TryStep: Hashable { case slide, tap, draw }

    /// While a shape is being taught, drawings go here instead of running anything.
    var teaching: (([Pt]) -> Void)? { didSet { ink.points = []; refreshMap() } }
    var showFingers = false { didSet { if !showFingers { feed.show([]) }; updateWanted() } }

    init(store: Store, keys: KeySink = KeyPoster()) {
        self.store = store
        runner = ActionRunner(keys: keys)
        hud = HUDModel()
        current = store.everywhere
        engine.emit = { [weak self] e in MainActor.assumeIsolated { self?.handle(e) } }
    }

    func start() {
        // Keeps macOS from slowing the app down in the background. The Mac can still sleep.
        awake = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Answering the trackpad")
        AppSwitcher.shared.start()
        AppSwitcher.shared.onChange = { [weak self] in self?.pickLayout() }

        hold.onHold = { [weak self] on, clean in self?.holdChanged(on, clean: clean) }
        hold.shouldFreezePointer = { [weak self] in self?.engine.pointerLocked ?? false }
        hold.onMouseDown = { [weak self] in
            self?.engine.mouseDown(time: ProcessInfo.processInfo.systemUptime) ?? false
        }
        hold.onMouseUp = { [weak self] in self?.engine.mouseUp() ?? false }

        touch.onFrame = { [weak self] id, c, t in MainActor.assumeIsolated { self?.frame(id, c, t) } }
        touch.onDevicesChanged = { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.padFound = !self.touch.devices.isEmpty
                if let first = self.touch.devices.first { self.padSize = first.size }
                Haptics.shared.reset()
                self.refreshMap()
            }
        }
        touch.start()

        store.$settings.sink { [weak self] s in
            guard let self else { return }
            hold.spec = s.hold
            Haptics.shared.level = s.haptics
            if s.enabled { hold.start() } else { hold.stop() }
            hud.place = s.place
            hud.mode = s.hud
        }.store(in: &bag)
        store.$layouts.receive(on: RunLoop.main).sink { [weak self] _ in self?.pickLayout() }.store(in: &bag)

        let t = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.checkPermission() } }
        RunLoop.main.add(t, forMode: .common)
        health = t
        checkPermission()
        pickLayout()
    }

    private func checkPermission() {
        if store.settings.enabled { hold.checkHealth() }
        let ok = store.settings.enabled ? hold.hasTap : HoldMonitor.trusted
        if ok != permitted { permitted = ok }
    }

    private func pickLayout() {
        var id = AppSwitcher.shared.front?.bundleIdentifier
        if id == Bundle.main.bundleIdentifier { id = nil }
        let next = store.layout(for: id)
        if next != current { current = next }
        refreshMap()
    }

    private func refreshMap() {
        if teaching != nil {
            // While a shape is being taught the whole pad is for drawing.
            engine.map = ZoneMap(left: false, right: false, bottom: false, buttonWeights: [], shapes: true, size: padSize)
        } else {
            engine.map = current.zoneMap(size: padSize, hasShapes: !store.shapes(for: current).isEmpty)
        }
    }

    private func updateWanted() { touch.setWanted(isHeld || showFingers) }

    // MARK: Input

    private func holdChanged(_ on: Bool, clean: Bool) {
        let now = ProcessInfo.processInfo.systemUptime
        isHeld = on
        updateWanted()
        if on {
            lastScroll?.stopGlide()
            let touching = touch.currentTouches()
            if let busy = touching.first(where: { !$0.value.isEmpty }) { activeDevice = busy.key }
            engine.beginHold(touching: touching[activeDevice] ?? [], time: now)
            // A short wait, so a quick shortcut does not flash the pad on screen.
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.isHeld else { return }
                self.hud.showPad(self.current)
            }
            padReveal = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16, execute: work)
        } else {
            padReveal?.cancel()
            engine.endHold(clean: clean, time: now)
            hud.holdEnded()
        }
    }

    func frame(_ device: UInt64, _ contacts: [Contact], _ time: Double) {
        if showFingers { feed.show(contacts) }
        hold.catchMissedRelease()
        guard isHeld else { return }
        if device != activeDevice {
            // With two trackpads, the one being touched is the one that counts.
            guard engine.phase == .idle, !contacts.isEmpty else { return }
            activeDevice = device
            padSize = touch.size(of: device)
            refreshMap()
        }
        engine.process(contacts, time: time)
        if pointer.isOn { pointer.hold() }
    }

    // MARK: Output

    private func handle(_ e: PadEvent) {
        switch e {
        case .pointerLock(let on):
            pointer.set(on)

        case .sliderBegan(let edge):
            let slot = current[edge]
            guard permitted || !SliderFactory.needsPermission(slot) else { return hud.needsPermission() }
            let driver = SliderFactory.make(slot, runner: runner, speed: store.settings.speed)
            slider = (edge, driver)
            tried.insert(.slide)
            lastScroll = driver as? ScrollSlider
            hud.slider(edge, slot, driver.begin().reading, fine: false)

        case .sliderMoved(let edge, let mm, let fine):
            guard let slider, let f = slider.driver.move(mm) else { return }
            if f.bumped { Haptics.shared.play(.limit, device: activeDevice) }
            else if f.ticks > 0 { Haptics.shared.play(.tick, device: activeDevice) }
            hud.slider(edge, current[edge], f.reading, fine: fine)

        case .sliderEnded:
            guard slider != nil else { return }
            slider?.driver.end()
            slider = nil
            hud.fadeOut(after: 0.7)

        case .buttonHover(let i):
            if let i {
                Haptics.shared.play(.tick, device: activeDevice)
                hud.buttons(current, hovering: i)
            } else {
                hud.fadeOut(after: 0.05)
            }

        case .buttonPressed(let i):
            guard current.buttons.indices.contains(i) else { return }
            Haptics.shared.play(.confirm, device: activeDevice)
            hud.pressed(current, i)
            tried.insert(.tap)
            perform(current.buttons[i].action)

        // While teaching, the line shows on the board in the window instead of the indicator.
        case .strokeBegan(let path) where teaching != nil:
            ink.points = path
        case .strokePoint(let p) where teaching != nil:
            ink.points.append(p)
        case .strokeCancelled where teaching != nil:
            ink.points = []

        case .strokeBegan(let path):
            hud.stroke(path, size: engine.map.size)
        case .strokePoint(let p):
            hud.extend(p)
        case .strokeCancelled:
            hud.fadeOut(after: 0)
        case .strokeEnded(let path):
            strokeEnded(path)
        }
    }

    private func strokeEnded(_ path: [Pt]) {
        if let teaching {
            ink.points = []
            Haptics.shared.play(.confirm, device: activeDevice)
            return teaching(path)
        }
        let shapes = store.shapes(for: current)
        switch ShapeRecognizer.recognize(path, among: shapes.map(\.known)) {
        case .match(let m):
            guard let shape = shapes.first(where: { $0.id == m.id }) else { return }
            Haptics.shared.play(.confirm, device: activeDevice)
            hud.recognized(shape)
            tried.insert(.draw)
            perform(shape.action)
        case .ambiguous, .none:
            hud.unknownShape()
        }
    }

    private func perform(_ action: Action) {
        if !permitted, ActionRunner.needsPermission(action) {
            hud.needsPermission()
            return
        }
        runner.run(action)
    }
}
