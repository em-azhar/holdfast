import SwiftUI

/// Draw and see what would have happened. Nothing runs here.
struct PracticeSheet: View {
    @ObservedObject var pad: PadController
    @ObservedObject var store: Store
    var layoutID: UUID
    @Environment(\.dismiss) private var dismiss

    enum Verdict: Equatable {
        case waiting
        case hit(UUID)
        case between(UUID, UUID)
        case miss(nearest: UUID?)
        case tooShort
        case added(UUID)
        case refused(String)
    }

    @State var verdict: Verdict = .waiting
    @State var last: [Pt] = []
    @State var hits: [UUID: Int] = [:]

    private var layout: Layout? { store.layouts.first { $0.id == layoutID } }
    private var shapes: [PadShape] { layout.map { store.shapes(for: $0) } ?? [] }
    private func shape(_ id: UUID) -> PadShape? { shapes.first { $0.id == id } }
    private func name(_ id: UUID) -> String { shape(id)?.name ?? "that shape" }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Try your shapes").font(.bench(17, .semibold)).foregroundStyle(Theme.text)
            Text("Hold \(store.settings.hold.label) and draw. Nothing runs here. You only see what would have.")
                .font(.bench(13)).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
            DrawingBoard(size: pad.padSize, ink: pad.ink, last: last, lastColor: lineColor,
                         hint: "Draw any of the shapes below.", done: take)
            answer.frame(minHeight: 44)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    ForEach(shapes) { tile($0) }
                }
            }.frame(height: shapes.count > 4 ? 168 : 82)
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 480)
        .background(Theme.ground)
        .onAppear { pad.teaching = { take($0) } }
        .onDisappear { pad.teaching = nil }
    }

    private var lineColor: Color {
        if case .hit = verdict { return Theme.amber }
        return Theme.paper.opacity(0.35)
    }

    // MARK: The answer

    private var answer: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(good ? Theme.moss : Theme.accent)
                .opacity(verdict == .waiting ? 0 : 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(headline).font(.bench(14, .semibold)).foregroundStyle(Theme.text)
                if let detail { Text(detail).font(.bench(12)).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            if canFix {
                Menu("It was meant to be…") {
                    ForEach(shapes) { s in
                        Button(s.name) { teach(s) }.disabled(s.samples.count >= PadShape.maxSamples)
                    }
                }.fixedSize()
            }
        }
    }

    private var good: Bool {
        switch verdict {
        case .hit, .added: return true
        default: return false
        }
    }

    private var symbol: String {
        switch verdict {
        case .hit, .added: return "checkmark.circle.fill"
        case .between: return "questionmark.circle.fill"
        default: return "xmark.circle.fill"
        }
    }

    private var headline: String {
        switch verdict {
        case .waiting: return ""
        case .hit(let id): return name(id)
        case .between(let a, let b): return "\(name(a)) or \(name(b))?"
        case .miss: return "Not one I know"
        case .tooShort: return "Too short"
        case .added(let id): return "Added to \(name(id))"
        case .refused: return "Not added"
        }
    }

    private var detail: String? {
        switch verdict {
        case .waiting: return nil
        case .hit(let id): return "Would run: \(shape(id)?.action.title ?? "")"
        case .between: return "It fits both, so nothing would run."
        case .miss(let id): return id.map { "Closest to \(name($0)), but not close enough." } ?? "Nothing would run."
        case .tooShort: return "Draw it a bit bigger."
        case .added: return "Draw it again to check."
        case .refused(let why): return why
        }
    }

    private var canFix: Bool {
        switch verdict {
        case .hit, .between, .miss: return !shapes.isEmpty
        default: return false
        }
    }

    private func tile(_ s: PadShape) -> some View {
        let n = hits[s.id] ?? 0
        return VStack(spacing: 5) {
            ShapeThumb(points: s.samples.first ?? [], arrow: s.oneWay).frame(width: 40, height: 30)
            HStack(spacing: 4) {
                if n > 0 { Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.moss) }
                Text(n > 1 ? "\(s.name) ×\(n)" : s.name).font(.bench(11, .medium)).foregroundStyle(Theme.text).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 9)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(verdict == .hit(s.id) ? Theme.moss : Theme.line,
                                                                lineWidth: verdict == .hit(s.id) ? 2 : 1))
    }

    // MARK: Judging

    static func judge(_ stroke: [Pt], among shapes: [PadShape]) -> Verdict {
        guard ShapeRecognizer.length(stroke) >= PadEngine.minStroke else { return .tooShort }
        let ranked = ShapeRecognizer.rank(stroke, among: shapes.map(\.known))
        switch ShapeRecognizer.judge(ranked) {
        case .match(let m): return .hit(m.id)
        case .ambiguous: return .between(ranked[0].id, ranked[1].id)
        case .none:
            let near = ranked.first.flatMap { $0.distance < 0.8 ? $0.id : nil }
            return .miss(nearest: near)
        }
    }

    /// Another shape that already owns this drawing. Adding it anywhere else would leave both unsure.
    static func owner(of stroke: [Pt], besides id: UUID, among shapes: [PadShape]) -> PadShape? {
        ShapeRecognizer.rank(stroke, among: shapes.filter { $0.id != id }.map(\.known)).first
            .flatMap { m in m.distance <= ShapeRecognizer.acceptDistance ? shapes.first { $0.id == m.id } : nil }
    }

    private func take(_ stroke: [Pt]) {
        last = stroke
        verdict = Self.judge(stroke, among: shapes)
        if case .hit(let id) = verdict { hits[id, default: 0] += 1 }
    }

    private func teach(_ s: PadShape) {
        if let other = Self.owner(of: last, besides: s.id, among: shapes) {
            verdict = .refused("This drawing is already \(other.name). With it in both, neither would run.")
        } else if store.addSample(last, to: s.id) {
            verdict = .added(s.id)
        }
    }
}
