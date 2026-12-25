import SwiftUI

struct ShapeLesson: Identifiable {
    let id = UUID()
    /// Set when the drawings of an existing shape are changed.
    var shape: PadShape?
}

/// Draw it three times, name it, pick what it does. Come back any time to add or remove single drawings.
struct TeachSheet: View {
    @ObservedObject var pad: PadController
    @ObservedObject var store: Store
    var layoutID: UUID
    var lesson: ShapeLesson
    @Environment(\.dismiss) private var dismiss

    @State var samples: [[Pt]] = []
    @State private var needed = 3
    @State private var name = ""
    @State private var action: Action = .none
    @State private var oneWay = false
    @State private var note: String?

    private var done: Bool { samples.count >= needed }
    private var full: Bool { samples.count >= PadShape.maxSamples }
    private var layout: Layout? { store.layouts.first { $0.id == layoutID } }
    private var draft: PadShape { PadShape(name: name, samples: samples, action: action, oneWay: oneWay) }
    /// Three drawings of a loop may go round different ways. Then it cannot insist on one of them.
    private var mixedWays: Bool { !ShapeRecognizer.consistent(samples, eitherWay: false) && ShapeRecognizer.consistent(samples) }

    /// The existing shape this one would be mixed up with.
    private var lookalike: PadShape? {
        guard done, let layout else { return nil }
        return store.shapes(for: layout).filter { $0.id != lesson.shape?.id }
            .first { ShapeRecognizer.tooClose(draft.known, $0.known) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(lesson.shape.map { "Drawings of “\($0.name)”" } ?? "Teach a shape")
                .font(.bench(17, .semibold)).foregroundStyle(Theme.text)
            Text(lesson.shape == nil
                 ? "Hold \(store.settings.hold.label) and draw it on the trackpad with one finger, in one line. Do it three times."
                 : "Does it get missed? Hold \(store.settings.hold.label) and draw it the way your hand likes to. Each drawing here helps.")
                .font(.bench(13)).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
            DrawingBoard(size: pad.padSize, ink: pad.ink, last: samples.last ?? [],
                         hint: "Your line shows up here.\nYou can also drag here with the pointer.", done: take)
            HStack(spacing: 6) {
                ForEach(0..<PadShape.maxSamples, id: \.self) { slot($0) }
            }
            HStack {
                Text(count).font(.bench(12)).foregroundStyle(Theme.quiet)
                Spacer()
                Button("Start over") { samples = []; needed = 3; note = nil }.disabled(samples.isEmpty)
            }
            if let note {
                Label(note, systemImage: "arrow.counterclockwise").font(.bench(12)).foregroundStyle(Theme.accent)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let other = lookalike {
                Label("This looks a lot like “\(other.name)”. The app may not tell them apart, and then neither one runs.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.bench(12)).foregroundStyle(Theme.accent).fixedSize(horizontal: false, vertical: true)
            }
            if done {
                Row("Name") { TextField("My shape", text: $name).textFieldStyle(.roundedBorder).frame(width: 230) }
                Row("What it does") { ActionPicker(action: $action) }
                if draft.isClosed {
                    Row("Only this way round", note: mixedWays ? "You drew it both ways, so both count."
                        : "Drawn the other way it then does nothing, or it can be a shape of its own.") {
                        Toggle("Only this way round", isOn: $oneWay).labelsHidden().toggleStyle(.switch).controlSize(.small)
                            .disabled(mixedWays)
                    }
                }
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
            if let s = lesson.shape {
                name = s.name; action = s.action; oneWay = s.oneWay
                samples = s.samples
                // The shapes that come with the app start with two drawings. That is enough to keep.
                needed = min(3, max(1, s.samples.count))
            }
            pad.teaching = { take($0) }
        }
        .onDisappear { pad.teaching = nil }
    }

    private var count: String {
        if !done { return "\(samples.count) of \(needed)" }
        return full ? "That is as many as fit. Remove one to draw another." : "Draw more if you like, up to \(PadShape.maxSamples)."
    }

    private func slot(_ i: Int) -> some View {
        let filled = samples.indices.contains(i)
        return ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 7).fill(filled ? Theme.card : .clear)
            RoundedRectangle(cornerRadius: 7)
                .strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1, dash: filled || i < needed ? [] : [3, 3]))
            if filled {
                ShapeThumb(points: samples[i], width: 2, arrow: oneWay && !mixedWays).padding(4)
                Button { samples.remove(at: i); note = nil } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(Theme.quiet, Theme.ground)
                }
                .buttonStyle(.plain).offset(x: 5, y: -5)
                .accessibilityLabel("Remove drawing \(i + 1)")
            } else if i < needed {
                Text("\(i + 1)").font(.bench(13, .semibold)).foregroundStyle(Theme.quiet)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.frame(width: 49, height: 38)
    }

    private func take(_ stroke: [Pt]) {
        guard !full else { return }
        guard ShapeRecognizer.length(stroke) >= PadEngine.minStroke else {
            note = "That was very short. Draw it a bit bigger."
            return
        }
        if ShapeRecognizer.fits(stroke, with: samples, eitherWay: !oneWay) {
            samples.append(stroke)
            note = nil
        } else if oneWay, ShapeRecognizer.fits(stroke, with: samples) {
            note = "That one went the other way round."
        } else {
            note = "That one came out different from the others. Try it again."
        }
    }

    private func save() {
        guard let i = store.layouts.firstIndex(where: { $0.id == layoutID }) else { return dismiss() }
        let title = name.trimmingCharacters(in: .whitespaces).isEmpty ? "Shape \(store.layouts[i].shapes.count + 1)" : name
        let way = oneWay && draft.isClosed && !mixedWays
        if let old = lesson.shape, let j = store.layouts[i].shapes.firstIndex(where: { $0.id == old.id }) {
            store.layouts[i].shapes[j].samples = samples
            store.layouts[i].shapes[j].name = title
            store.layouts[i].shapes[j].action = action
            store.layouts[i].shapes[j].oneWay = way
        } else {
            store.layouts[i].shapes.append(PadShape(name: title, samples: samples, action: action, oneWay: way))
        }
        dismiss()
    }
}
