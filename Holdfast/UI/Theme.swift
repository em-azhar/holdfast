import SwiftUI

/// Workbench colours: green ink, paper, and one amber mark.
enum Theme {
    static let ink = Color(red: 0.071, green: 0.141, blue: 0.118)
    static let inkSoft = Color(red: 0.118, green: 0.208, blue: 0.176)
    static let moss = Color(red: 0.325, green: 0.502, blue: 0.420)
    static let paper = Color(red: 0.957, green: 0.929, blue: 0.859)
    static let amber = Color(red: 0.961, green: 0.647, blue: 0.212)

    // Windows follow light and dark mode.
    static let ground = adaptive(light: (0.965, 0.949, 0.910), dark: (0.075, 0.118, 0.102))
    static let card = adaptive(light: (0.992, 0.984, 0.961), dark: (0.110, 0.169, 0.145))
    static let chosen = adaptive(light: (0.071, 0.141, 0.118), dark: (0.247, 0.400, 0.333))
    static let line = adaptive(light: (0.835, 0.804, 0.725), dark: (0.208, 0.290, 0.255))
    static let text = adaptive(light: (0.090, 0.169, 0.141), dark: (0.941, 0.918, 0.855))
    static let quiet = adaptive(light: (0.353, 0.416, 0.380), dark: (0.647, 0.706, 0.667))
    /// Amber that is still readable as text on paper.
    static let accent = adaptive(light: (0.663, 0.376, 0.031), dark: (0.961, 0.647, 0.212))

    private static func adaptive(light l: (Double, Double, Double), dark d: (Double, Double, Double)) -> Color {
        Color(nsColor: NSColor(name: nil) { a in
            let c = a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? d : l
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 1)
        })
    }
}

extension Font {
    static func bench(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line))
    }
}

/// A row with a label on the left and a control on the right.
struct Row<Control: View>: View {
    var title: String
    var note: String?
    @ViewBuilder var control: Control

    init(_ title: String, note: String? = nil, @ViewBuilder control: () -> Control) {
        self.title = title
        self.note = note
        self.control = control()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.bench(13, .medium)).foregroundStyle(Theme.text)
                if let note {
                    Text(note).font(.bench(11)).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control
        }
    }
}

/// Draws a stroke given in trackpad millimetres.
struct InkPath: Shape {
    var points: [Pt]
    var size: PadSize
    func path(in r: CGRect) -> Path {
        var p = Path()
        guard let first = points.first else { return p }
        func at(_ q: Pt) -> CGPoint {
            CGPoint(x: r.minX + q.x / size.width * r.width, y: r.maxY - q.y / size.height * r.height)
        }
        p.move(to: at(first))
        points.dropFirst().forEach { p.addLine(to: at($0)) }
        return p
    }
}

/// A shape fitted into whatever room there is, with a dot where it starts.
struct ShapeThumb: View {
    var points: [Pt]
    var color: Color = Theme.accent
    var width: CGFloat = 2.5
    /// Shows which way round, for shapes that insist on it.
    var arrow = false

    var body: some View {
        Canvas { ctx, size in
            guard points.count > 1 else { return }
            let xs = points.map(\.x), ys = points.map(\.y)
            let w = xs.max()! - xs.min()!, h = ys.max()! - ys.min()!
            let room = CGSize(width: size.width - width * 4, height: size.height - width * 4)
            let s = min(room.width / max(w, 0.001), room.height / max(h, 0.001))
            let ox = (size.width - w * s) / 2, oy = (size.height - h * s) / 2
            func at(_ p: Pt) -> CGPoint {
                CGPoint(x: ox + (p.x - xs.min()!) * s, y: size.height - oy - (p.y - ys.min()!) * s)
            }
            var path = Path()
            path.move(to: at(points[0]))
            points.dropFirst().forEach { path.addLine(to: at($0)) }
            ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            let dot = at(points[0])
            ctx.fill(Path(ellipseIn: CGRect(x: dot.x - width * 1.5, y: dot.y - width * 1.5, width: width * 3, height: width * 3)),
                     with: .color(color))
            if arrow, points.count > 6 {
                // A solid arrowhead sitting on the line, halfway along.
                let i = points.count / 2, a = at(points[i - 1]), b = at(points[i + 1]), c = at(points[i])
                let turn = atan2(b.y - a.y, b.x - a.x), long = max(width * 2.2, 5)
                func corner(_ angle: Double, _ r: CGFloat) -> CGPoint {
                    CGPoint(x: c.x + cos(turn + angle) * r, y: c.y + sin(turn + angle) * r)
                }
                var head = Path()
                head.move(to: corner(0, long))
                head.addLine(to: corner(2.2, long))
                head.addLine(to: corner(-2.2, long))
                head.closeSubpath()
                ctx.fill(head, with: .color(color))
            }
        }
        .accessibilityHidden(true)
    }
}
