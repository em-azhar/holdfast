import SwiftUI

struct ShapeLesson: Identifiable {
    let id = UUID()
    /// Set when an existing shape is drawn again.
    var shape: PadShape?
}

/// Draw it three times, name it, pick what it does.
struct TeachSheet: View {
    @ObservedObject var pad: PadController
    @ObservedObject var store: Store
    var layoutID: UUID
    var lesson: ShapeLesson
    @Environment(\.dismiss) private var dismiss

    @State var samples: [[Pt]] = []
    @State private var drawing: [Pt] = []
    @State private var name = ""
    @State private var action: Action = .none
    @State private var note: String?

    private var size: PadSize { pad.padSize }
    private var done: Bool { samples.count >= 3 }
    private var layout: Layout? { store.layouts.first { $0.id == layoutID } }

    /// The existing shape this one would be mixed up with.
    private var lookalike: PadShape? {
        guard done, let layout else { return nil }
        return store.shapes(for: layout).filter { $0.id != lesson.shape?.id }
            .first { ShapeRecognizer.tooClose(samples, $0.samples) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(lesson.shape == nil ? "Teach a shape" : "Draw “\(lesson.shape!.name)” again")
                .font(.bench(17, .semibold)).foregroundStyle(Theme.text)
            Text("Hold \(store.settings.hold.label) and draw it on the trackpad with one finger, in one line. Do it three times.")
                .font(.bench(13)).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
            board
            HStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { i in slot(i) }
                Spacer()
                Button("Start over") { samples = []; note = nil }.disabled(samples.isEmpty)
            }
            if let note {
                Label(note, systemImage: "arrow.counterclockwise").font(.bench(12)).foregroundStyle(Theme.accent)
            }
            if let other = lookalike {
                Label("This looks a lot like “\(other.name)”. The app may not tell them apart, and then neither one runs.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.bench(12)).foregroundStyle(Theme.accent).fixedSize(horizontal: false, vertical: true)
            }
            if done {
                Row("Name") { TextField("My shape", text: $name).textFieldStyle(.roundedBorder).frame(width: 230) }
                Row("What it does") { ActionPicker(action: $action) }
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { save() }.keyboardShortcut(.defaultAction).disabled(!done)
            }
        }
        .padding(20)
        .frame(width: 480)
        .background(Theme.ground)
        .onAppear {
            if let s = lesson.shape { name = s.name; action = s.action }
            pad.teaching = { take($0) }
        }
        .onDisappear { pad.teaching = nil }
    }

    private var board: some View {
        GeometryReader { g in
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(Theme.ink)
                if let last = samples.last, drawing.isEmpty {
                    InkPath(points: last, size: size).stroke(Theme.paper.opacity(0.35), style: .init(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
                InkPath(points: drawing, size: size).stroke(Theme.amber, style: .init(lineWidth: 4, lineCap: .round, lineJoin: .round))
                if samples.isEmpty, drawing.isEmpty {
                    Text("Your line shows up here.\nYou can also drag here with the pointer.")
                        .font(.bench(12)).multilineTextAlignment(.center).foregroundStyle(Theme.paper.opacity(0.6))
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 2)
                .onChanged { v in
                    if drawing.isEmpty { drawing.append(mm(v.startLocation, g.size)) }
                    drawing.append(mm(v.location, g.size))
                }
                .onEnded { _ in
                    let d = drawing
                    drawing = []
                    take(d)
                })
        }
        .aspectRatio(size.width / size.height, contentMode: .fit)
        .accessibilityLabel("Drawing area")
    }

    private func mm(_ p: CGPoint, _ s: CGSize) -> Pt {
        Pt(x: p.x / s.width * size.width, y: (1 - p.y / s.height) * size.height)
    }

    private func slot(_ i: Int) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8).fill(Theme.card)
            RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line)
            if samples.indices.contains(i) { ShapeThumb(points: samples[i]).padding(6) }
            else { Text("\(i + 1)").font(.bench(14, .semibold)).foregroundStyle(Theme.quiet) }
        }.frame(width: 62, height: 46)
    }

    private func take(_ stroke: [Pt]) {
        guard !done else { return }
        guard ShapeRecognizer.length(stroke) >= PadEngine.minStroke else {
            note = "That was very short. Draw it a bit bigger."
            return
        }
        if ShapeRecognizer.consistent(samples + [stroke]) {
            samples.append(stroke)
            note = nil
        } else {
            note = "That one came out different from the others. Try it again."
        }
    }

    private func save() {
        guard let i = store.layouts.firstIndex(where: { $0.id == layoutID }) else { return dismiss() }
        let title = name.trimmingCharacters(in: .whitespaces).isEmpty ? "Shape \(store.layouts[i].shapes.count + 1)" : name
        if let old = lesson.shape, let j = store.layouts[i].shapes.firstIndex(where: { $0.id == old.id }) {
            store.layouts[i].shapes[j].samples = samples
            store.layouts[i].shapes[j].name = title
            store.layouts[i].shapes[j].action = action
        } else {
            store.layouts[i].shapes.append(PadShape(name: title, samples: samples, action: action))
        }
        dismiss()
    }
}
