import SwiftUI

/// A trackpad to draw on. The line comes from the real pad, or from dragging with the pointer.
struct DrawingBoard: View {
    var size: PadSize
    @ObservedObject var ink: LiveInk
    /// The last finished line and its colour.
    var last: [Pt] = []
    var lastColor: Color = Theme.paper.opacity(0.35)
    var hint: String?
    var done: ([Pt]) -> Void
    @State private var dragged: [Pt] = []

    private var live: [Pt] { dragged.isEmpty ? ink.points : dragged }

    var body: some View {
        GeometryReader { g in
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(Theme.ink)
                if live.isEmpty {
                    InkPath(points: last, size: size).stroke(lastColor, style: .init(lineWidth: 4, lineCap: .round, lineJoin: .round))
                }
                InkPath(points: live, size: size).stroke(Theme.amber, style: .init(lineWidth: 4, lineCap: .round, lineJoin: .round))
                if let hint, live.isEmpty, last.isEmpty {
                    Text(hint).font(.bench(12)).multilineTextAlignment(.center).foregroundStyle(Theme.paper.opacity(0.6))
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 2)
                .onChanged { v in
                    if dragged.isEmpty { dragged.append(mm(v.startLocation, g.size)) }
                    dragged.append(mm(v.location, g.size))
                }
                .onEnded { _ in
                    let d = dragged
                    dragged = []
                    done(d)
                })
        }
        .aspectRatio(size.width / size.height, contentMode: .fit)
        .accessibilityLabel("Drawing area")
    }

    private func mm(_ p: CGPoint, _ s: CGSize) -> Pt {
        Pt(x: p.x / s.width * size.width, y: (1 - p.y / s.height) * size.height)
    }
}
