import SwiftUI
import AppKit

@MainActor
final class HUDModel: ObservableObject {
    enum Live: Equatable {
        case nothing
        case slider(Edge, SliderSlot, SliderReading, fine: Bool)
        case button(Int, pressed: Bool)
        case ink([Pt])
        case matched(name: String, action: String, symbol: String, ink: [Pt])
        case unknown([Pt])
        case permission
    }

    @Published var live: Live = .nothing
    @Published var layout: Layout?
    @Published var padVisible = false
    @Published var shown = false
    @Published var size = PadSize.standard
    var mode = HUDMode.minimal { didSet { if mode == .off { hideNow() } } }
    var place = HUDPlace.bottom

    private var hide: DispatchWorkItem?
    private lazy var panel = HUDPanel(model: self)

    private func show(_ l: Live, evenWhenOff: Bool = false) {
        guard mode != .off || evenWhenOff else { return }
        hide?.cancel()
        if !shown { panel.appear(place: place) }
        live = l
        shown = true
    }

    func showPad(_ l: Layout) {
        guard mode == .pad else { return }
        layout = l
        padVisible = true
        show(live)
    }

    func slider(_ e: Edge, _ slot: SliderSlot, _ r: SliderReading, fine: Bool) { show(.slider(e, slot, r, fine: fine)) }

    func buttons(_ l: Layout, hovering i: Int) {
        layout = l
        show(.button(i, pressed: false))
    }

    func pressed(_ l: Layout, _ i: Int) {
        layout = l
        show(.button(i, pressed: true))
        fadeOut(after: 0.45)
    }

    func stroke(_ p: [Pt], size: PadSize) {
        self.size = size
        show(.ink(p))
    }

    func extend(_ p: Pt) {
        if case .ink(var pts) = live {
            pts.append(p)
            live = .ink(pts)
        }
    }

    private var ink: [Pt] { if case .ink(let p) = live { return p } else { return [] } }

    func recognized(_ s: PadShape) {
        show(.matched(name: s.name, action: s.action.title, symbol: s.action.symbol, ink: ink))
        fadeOut(after: 0.9)
    }

    func unknownShape() {
        show(.unknown(ink))
        fadeOut(after: 0.6)
    }

    /// Shown even with indicators off, otherwise nothing would explain why nothing happened.
    func needsPermission() {
        show(.permission, evenWhenOff: true)
        fadeOut(after: 2.2)
    }

    func holdEnded() {
        padVisible = false
        if hide == nil || hide!.isCancelled { fadeOut(after: 0.1) }
    }

    func fadeOut(after delay: Double) {
        hide?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.hide = nil
            self.live = .nothing
            if !self.padVisible { self.hideNow() }
        }
        hide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func hideNow() {
        padVisible = false
        guard shown else { return }
        shown = false
        panel.disappear()
    }
}

/// A see-through window above everything that never takes focus or clicks.
@MainActor
final class HUDPanel {
    static let canvas = CGSize(width: 520, height: 340)
    private let panel: NSPanel
    private var leaving: DispatchWorkItem?

    init(model: HUDModel) {
        panel = NSPanel(contentRect: CGRect(origin: .zero, size: Self.canvas),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let host = NSHostingView(rootView: HUDView(model: model).frame(width: Self.canvas.width, height: Self.canvas.height, alignment: .bottom))
        panel.contentView = host
    }

    func appear(place: HUDPlace) {
        leaving?.cancel()
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let screen else { return }
        let v = screen.visibleFrame
        var o: CGPoint
        switch place {
        case .bottom:
            o = CGPoint(x: screen.frame.midX - Self.canvas.width / 2, y: v.minY + 36)
        case .pointer:
            // Above the pointer, so the hand and the arrow never cover it.
            o = CGPoint(x: mouse.x - Self.canvas.width / 2, y: mouse.y + 26)
            if o.y + 220 > v.maxY { o.y = mouse.y - 250 }
        }
        o.x = min(max(o.x, v.minX - 60), v.maxX - Self.canvas.width + 60)
        o.y = max(o.y, v.minY + 8)
        panel.setFrameOrigin(o)
        panel.orderFrontRegardless()
    }

    func disappear() {
        leaving?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.panel.orderOut(nil) }
        leaving = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }
}

// MARK: Views

struct HUDView: View {
    @ObservedObject var model: HUDModel
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        VStack(spacing: 10) {
            if model.padVisible, let layout = model.layout {
                if case .slider(_, _, .apps, _) = model.live { plate { LiveContent(model: model) } }
                WholePad(layout: layout, live: model.live, size: model.size)
            } else if model.live != .nothing {
                plate { LiveContent(model: model) }
            }
        }
        .padding(16)
        .opacity(model.shown ? 1 : 0)
        .scaleEffect(model.shown || calm ? 1 : 0.96, anchor: .bottom)
        .animation(calm ? nil : .easeOut(duration: 0.16), value: model.shown)
    }

    private func plate<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        c()
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(HUDPlate(radius: 14))
    }
}

struct HUDPlate: View {
    var radius: CGFloat
    var body: some View {
        RoundedRectangle(cornerRadius: radius)
            .fill(Theme.ink.opacity(0.94))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(Theme.paper.opacity(0.14)))
            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
    }
}

private struct LiveContent: View {
    @ObservedObject var model: HUDModel

    var body: some View {
        switch model.live {
        case .nothing: EmptyView()
        case .slider(let edge, let slot, let reading, let fine): SliderReadout(edge: edge, slot: slot, reading: reading, fine: fine)
        case .button(let i, let pressed):
            if let l = model.layout { KeycapRow(layout: l, active: i, pressed: pressed).frame(width: 400, height: 52) }
        case .ink(let p): Ink(points: p, size: model.size, color: Theme.paper)
        case .matched(let name, let action, let symbol, let p):
            VStack(spacing: 8) {
                Ink(points: p, size: model.size, color: Theme.amber)
                HStack(spacing: 8) {
                    Image(systemName: symbol).foregroundStyle(Theme.amber)
                    Text(action).foregroundStyle(Theme.paper)
                    Text(name).foregroundStyle(Theme.paper.opacity(0.55))
                }.font(.bench(13, .semibold))
            }
        case .unknown(let p):
            VStack(spacing: 8) {
                Ink(points: p, size: model.size, color: Theme.paper.opacity(0.35), dashed: true)
                Text("Not one I know").font(.bench(13, .medium)).foregroundStyle(Theme.paper.opacity(0.7))
            }
        case .permission:
            HStack(spacing: 10) {
                Image(systemName: "key.fill").foregroundStyle(Theme.amber)
                Text("This one needs the macOS permission. Finish setup from the menu bar.")
                    .foregroundStyle(Theme.paper)
            }.font(.bench(13, .medium))
        }
    }
}

struct Ink: View {
    var points: [Pt]
    var size: PadSize
    var color: Color
    var dashed = false
    var body: some View {
        InkPath(points: points, size: size)
            .stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round, dash: dashed ? [1, 8] : []))
            .frame(width: 190, height: 190 * size.height / size.width)
    }
}

/// Two small arrows. The one for the way you are going is lit.
struct WayMark: View {
    var going: Int
    var edge: Edge
    var body: some View {
        let flat = edge == .bottom
        let parts = [(flat ? "arrowtriangle.left.fill" : "arrowtriangle.up.fill", flat ? -1 : 1),
                     (flat ? "arrowtriangle.right.fill" : "arrowtriangle.down.fill", flat ? 1 : -1)]
        let stack = flat ? AnyLayout(HStackLayout(spacing: 5)) : AnyLayout(VStackLayout(spacing: 3))
        stack {
            ForEach(parts, id: \.0) { name, way in
                Image(systemName: name).font(.system(size: 10, weight: .bold))
                    .foregroundStyle(going == way ? Theme.amber : Theme.paper.opacity(0.25))
            }
        }
        .accessibilityHidden(true)
    }
}

struct SliderReadout: View {
    var edge: Edge = .right
    var slot: SliderSlot
    var reading: SliderReading
    var fine: Bool

    var body: some View {
        switch reading {
        case .level(let v):
            HStack(spacing: 16) {
                Text("\(Int((v * 100).rounded()))")
                    .font(.bench(34, .semibold)).monospacedDigit()
                    .foregroundStyle(Theme.paper)
                    .frame(width: 66, alignment: .trailing)
                VStack(alignment: .leading, spacing: 7) {
                    Ruler(level: v).frame(width: 224, height: 22)
                    HStack(spacing: 6) {
                        Image(systemName: slot.kind.symbol)
                        Text(slot.kind.title)
                        if fine { Text("fine").foregroundStyle(Theme.amber) }
                    }
                    .font(.bench(11, .medium))
                    .foregroundStyle(Theme.paper.opacity(0.65))
                }
            }
        case .steps(let n, let caption, let going):
            HStack(spacing: 14) {
                Image(systemName: slot.kind.symbol).font(.system(size: 20, weight: .medium)).foregroundStyle(Theme.amber)
                Text(caption).font(.bench(16, .semibold)).foregroundStyle(Theme.paper)
                if n != 0, slot.kind != .track, slot.kind != .custom {
                    Text(n > 0 ? "+\(n)" : "−\(-n)").font(.bench(16, .medium)).monospacedDigit()
                        .foregroundStyle(Theme.paper.opacity(0.6))
                }
                WayMark(going: going, edge: edge)
            }
        case .apps(let apps, let selected):
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    ForEach(Array(apps.enumerated()), id: \.element.id) { i, a in
                        Group {
                            if let img = a.image { Image(nsImage: img).resizable() } else { Color.clear }
                        }
                        .frame(width: 38, height: 38)
                        .opacity(i == selected ? 1 : 0.5)
                        .padding(3)
                        .overlay(alignment: .bottom) {
                            if i == selected { Capsule().fill(Theme.amber).frame(width: 22, height: 3).offset(y: 4) }
                        }
                    }
                }
                Text(apps.indices.contains(selected) ? apps[selected].name : "")
                    .font(.bench(13, .semibold)).foregroundStyle(Theme.paper)
            }
        }
    }
}

/// A ruler of ticks. Every fifth one is longer, and the ones up to the level are lit.
struct Ruler: View {
    var level: Double
    var vertical = false
    var body: some View {
        Canvas { ctx, size in
            let long = vertical ? size.height : size.width, short = vertical ? size.width : size.height
            // Fewer ticks when there is little room, always ending on a long one.
            let n = min(41, max(11, Int(long / 5.2) / 5 * 5 + 1))
            for i in 0..<n {
                let t = Double(i) / Double(n - 1)
                let lit = t <= level + 0.0001 && level > 0
                let tall = i % 5 == 0
                let len = short * (tall ? 1 : 0.55)
                let pos = 1 + t * (long - 2)
                let r = vertical
                    ? CGRect(x: 0, y: size.height - pos - 1, width: len, height: 2)
                    : CGRect(x: pos - 1, y: size.height - len, width: 2, height: len)
                ctx.fill(Path(roundedRect: r, cornerRadius: 1), with: .color(lit ? Theme.amber : Theme.paper.opacity(0.22)))
            }
        }
    }
}

struct KeycapRow: View {
    var layout: Layout
    var active: Int?
    var pressed: Bool

    var body: some View {
        GeometryReader { g in
            let weights = layout.weights
            let total = max(weights.reduce(0, +), 0.001)
            let gap: CGFloat = 5
            let room = g.size.width - gap * CGFloat(max(weights.count - 1, 0))
            HStack(spacing: gap) {
                ForEach(Array(layout.buttons.enumerated()), id: \.element.id) { i, b in
                    if weights.indices.contains(i) {
                        Keycap(button: b, active: i == active, pressed: pressed && i == active, tight: weights.count > 5)
                            .frame(width: room * weights[i] / total)
                    }
                }
            }
        }
    }
}

struct Keycap: View {
    var button: PadButton
    var active: Bool
    var pressed: Bool
    var tight = false

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: button.action.symbol).font(.system(size: 13, weight: .semibold))
            Text(button.label).font(.bench(tight ? 9 : 10, .medium)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(active ? Theme.ink : Theme.paper.opacity(0.75))
        .background(active ? Theme.amber : Theme.inkSoft, in: RoundedRectangle(cornerRadius: 7))
        .offset(y: active && !pressed ? -3 : 0)
        .animation(.easeOut(duration: 0.09), value: active)
        .animation(.easeOut(duration: 0.09), value: pressed)
    }
}

/// The whole pad on screen, with whatever is happening drawn on it.
struct WholePad: View {
    var layout: Layout
    var live: HUDModel.Live
    var size: PadSize
    private let width: CGFloat = 330

    var body: some View {
        let height = width * size.height / size.width
        ZStack {
            HUDPlate(radius: 16)
            VStack(spacing: 8) {
                if !layout.weights.isEmpty {
                    KeycapRow(layout: layout, active: activeButton, pressed: isPressed).frame(height: 40)
                }
                HStack(spacing: 8) {
                    if layout.left.on { side(.left) }
                    middle.frame(maxWidth: .infinity, maxHeight: .infinity)
                    if layout.right.on { side(.right) }
                }
                if layout.bottom.on { bottomBar }
            }
            .padding(10)
            if let ink {
                InkPath(points: ink.0, size: size)
                    .stroke(ink.1, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            }
            // Above the line, on its own patch, so a big drawing never runs through the words.
            if let verdict {
                Text(verdict.0).font(.bench(13, .semibold)).foregroundStyle(verdict.1)
                    .padding(.horizontal, 10).padding(.vertical, 4).background(Theme.ink, in: Capsule())
                    .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, layout.bottom.on ? 31 : 10)
            }
        }
        .frame(width: width, height: height)
    }

    private var activeButton: Int? { if case .button(let i, _) = live { return i } else { return nil } }
    private var isPressed: Bool { if case .button(_, let p) = live { return p } else { return false } }
    private var ink: ([Pt], Color)? {
        switch live {
        case .ink(let p): return (p, Theme.paper)
        case .matched(_, _, _, let p): return (p, Theme.amber)
        case .unknown(let p): return (p, Theme.paper.opacity(0.3))
        default: return nil
        }
    }

    private var verdict: (String, Color)? {
        switch live {
        case .matched(_, let action, _, _): return (action, Theme.amber)
        case .unknown: return ("Not one I know", Theme.paper.opacity(0.6))
        default: return nil
        }
    }

    private func reading(_ e: Edge) -> SliderReading? {
        if case .slider(let edge, _, let r, _) = live, edge == e { return r }
        return nil
    }

    private func side(_ e: Edge) -> some View {
        VStack(spacing: 5) {
            Group {
                if case .level(let v)? = reading(e) { Ruler(level: v, vertical: true) }
                else { Ruler(level: 0, vertical: true).opacity(0.7) }
            }.frame(width: 14)
            Image(systemName: layout[e].kind.symbol).font(.system(size: 10, weight: .semibold))
                .foregroundStyle(reading(e) == nil ? Theme.paper.opacity(0.6) : Theme.amber)
                .frame(height: 13)
        }
        .frame(width: 26)
    }

    private var bottomBar: some View {
        HStack(spacing: 8) {
            Image(systemName: layout.bottom.kind.symbol).font(.system(size: 10, weight: .semibold))
                .foregroundStyle(reading(.bottom) == nil ? Theme.paper.opacity(0.6) : Theme.amber)
            Ruler(level: 0).frame(height: 10).opacity(0.7)
        }.frame(height: 13)
    }

    @ViewBuilder private var middle: some View {
        switch live {
        case .permission: caption("Needs the macOS permission", Theme.amber)
        case .slider(_, let slot, .level(let v), _): caption("\(slot.kind.title) \(Int((v * 100).rounded()))", Theme.paper)
        case .slider(let e, _, .steps(_, let c, let going), _):
            HStack(spacing: 9) {
                Text(c).font(.bench(13, .semibold)).foregroundStyle(Theme.paper)
                WayMark(going: going, edge: e)
            }.frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 4)
        default: Color.clear
        }
    }

    private func caption(_ s: String, _ c: Color) -> some View {
        Text(s).font(.bench(13, .semibold)).foregroundStyle(c).multilineTextAlignment(.center)
            .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 4)
    }
}
