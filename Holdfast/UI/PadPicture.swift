import SwiftUI

enum PadPart: Hashable {
    case edge(Edge)
    case button(UUID)
    case middle
}

/// The trackpad drawn to scale. Click a part to edit it.
struct PadPicture: View {
    var layout: Layout
    var shapes: [PadShape]
    var size: PadSize
    var selected: PadPart?
    var fingers: FingerFeed?
    var select: ((PadPart) -> Void)?

    var body: some View {
        GeometryReader { g in
            let s = g.size.width / size.width
            let map = layout.zoneMap(size: size, hasShapes: true)
            let top = layout.weights.isEmpty ? 0 : map.topDepth * s
            let below = g.size.height - top
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 14).fill(Theme.ink)

                if !layout.weights.isEmpty {
                    buttonRow(width: g.size.width - 12).frame(width: g.size.width - 12, height: top - 8).offset(x: 6, y: 6)
                }
                part(.middle) { middle }
                    .frame(width: g.size.width - (map.left ? map.sideDepth * s : 0) - (map.right ? map.sideDepth * s : 0) - 12,
                           height: below - (map.bottom ? map.bottomDepth * s : 0) - 12)
                    .offset(x: (map.left ? map.sideDepth * s : 0) + 6, y: top + 6)
                if map.left {
                    part(.edge(.left)) { sliderFace(layout.left, vertical: true) }
                        .frame(width: map.sideDepth * s - 6, height: below - 12).offset(x: 6, y: top + 6)
                }
                if map.right {
                    part(.edge(.right)) { sliderFace(layout.right, vertical: true) }
                        .frame(width: map.sideDepth * s - 6, height: below - 12)
                        .offset(x: g.size.width - map.sideDepth * s, y: top + 6)
                }
                if map.bottom {
                    let l = map.left ? map.sideDepth * s : 0, r = map.right ? map.sideDepth * s : 0
                    part(.edge(.bottom)) { sliderFace(layout.bottom, vertical: false) }
                        .frame(width: g.size.width - l - r - 12, height: map.bottomDepth * s - 6)
                        .offset(x: l + 6, y: g.size.height - map.bottomDepth * s)
                }
                if let fingers { FingerDots(feed: fingers, scale: s) }
            }
        }
        .aspectRatio(size.width / size.height, contentMode: .fit)
    }

    private func part<C: View>(_ p: PadPart, @ViewBuilder _ content: () -> C) -> some View {
        let on = selected == p
        return Button { select?(p) } label: {
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(on ? Theme.amber.opacity(0.18) : Theme.inkSoft, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(on ? Theme.amber : .clear, lineWidth: 2))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(select != nil)
    }

    private func buttonRow(width: CGFloat) -> some View {
        let weights = layout.weights, total = max(weights.reduce(0, +), 0.001)
        let gap: CGFloat = 5, room = width - gap * CGFloat(max(weights.count - 1, 0))
        return HStack(spacing: gap) {
            ForEach(Array(layout.buttons.enumerated()), id: \.element.id) { i, b in
                part(.button(b.id)) {
                    VStack(spacing: 3) {
                        Image(systemName: b.action.symbol).font(.system(size: 13, weight: .semibold))
                        Text(b.label).font(.bench(10, .medium)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(Theme.paper).padding(.horizontal, 3)
                }
                .frame(width: room * (weights.indices.contains(i) ? weights[i] : 1) / total)
                .accessibilityLabel("Button \(i + 1), \(b.action.title)")
            }
        }
    }

    @ViewBuilder private func sliderFace(_ s: SliderSlot, vertical: Bool) -> some View {
        if vertical {
            VStack(spacing: 8) {
                Ruler(level: 0.62, vertical: true).frame(width: 14)
                Image(systemName: s.kind.symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.paper).frame(height: 16)
            }.padding(.vertical, 10).accessibilityLabel(s.kind.title)
        } else {
            HStack(spacing: 10) {
                Image(systemName: s.kind.symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.paper)
                Ruler(level: 0.62).frame(height: 12)
            }.padding(.horizontal, 12).accessibilityLabel(s.kind.title)
        }
    }

    @ViewBuilder private var middle: some View {
        if !layout.shapesOn {
            Text("Shapes are off. The middle is plain trackpad.").font(.bench(11)).foregroundStyle(Theme.paper.opacity(0.6))
        } else if shapes.isEmpty {
            Text(layout.shapes.isEmpty ? "No shapes yet" : "Every shape is switched off").font(.bench(11)).foregroundStyle(Theme.paper.opacity(0.6))
        } else {
            HStack(spacing: 20) {
                ForEach(shapes.prefix(4)) { s in
                    VStack(spacing: 7) {
                        ShapeThumb(points: s.samples.first ?? [], color: Theme.paper, arrow: s.oneWay).frame(width: 44, height: 38)
                        Text(s.action.short).font(.bench(10, .medium)).foregroundStyle(Theme.paper.opacity(0.7)).lineLimit(1)
                    }
                }
                if shapes.count > 4 { Text("+\(shapes.count - 4)").font(.bench(12, .semibold)).foregroundStyle(Theme.paper.opacity(0.7)) }
            }.padding(8)
        }
    }
}

/// The only part of the setup window that changes while a finger moves. Each dot is a layer that slides along,
/// so nothing is painted again.
private struct FingerDots: NSViewRepresentable {
    @ObservedObject var feed: FingerFeed
    var scale: CGFloat

    func makeNSView(context: Context) -> DotsView { DotsView() }
    func updateNSView(_ v: DotsView, context: Context) { v.show(feed.contacts, scale: scale) }

    final class DotsView: NSView {
        private var dots: [Int: CALayer] = [:]
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            setAccessibilityElement(false)
        }
        required init?(coder: NSCoder) { nil }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        func show(_ contacts: [Contact], scale: CGFloat) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for (id, l) in dots where !contacts.contains(where: { $0.id == id }) {
                l.removeFromSuperlayer()
                dots[id] = nil
            }
            for c in contacts {
                let l = dots[c.id] ?? {
                    let l = CALayer()
                    l.bounds = CGRect(x: 0, y: 0, width: 22, height: 22)
                    l.cornerRadius = 11
                    l.backgroundColor = NSColor(Theme.amber).withAlphaComponent(0.85).cgColor
                    layer?.addSublayer(l)
                    dots[c.id] = l
                    return l
                }()
                // Trackpad and layer both count upwards from the bottom left.
                l.position = CGPoint(x: c.at.x * scale, y: c.at.y * scale)
            }
            CATransaction.commit()
        }
    }
}
