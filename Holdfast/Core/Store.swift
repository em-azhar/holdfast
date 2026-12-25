import Foundation
import Combine

/// Settings and layouts, saved to one JSON file.
@MainActor
final class Store: ObservableObject {
    @Published var settings: Settings
    @Published var layouts: [Layout]

    let url: URL
    private var saving: AnyCancellable?

    nonisolated static var defaultURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Holdfast/state.json")
    }

    init(url: URL = Store.defaultURL) {
        self.url = url
        var state = SavedState()
        if let data = try? Data(contentsOf: url) {
            if let saved = try? JSONDecoder().decode(SavedState.self, from: data) {
                state = saved
                state.upgrade()
            } else {
                // Never overwrite a file we could not read. Put it aside first.
                let backup = url.deletingPathExtension().appendingPathExtension("unreadable.json")
                try? FileManager.default.removeItem(at: backup)
                try? FileManager.default.moveItem(at: url, to: backup)
            }
        }
        if state.layouts.isEmpty { state.layouts = [Starter.everywhere] }
        state.layouts[0].bundleID = nil
        settings = state.settings
        layouts = state.layouts
        saving = $settings.combineLatest($layouts)
            .dropFirst()
            .debounce(for: .milliseconds(400), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.save() }
    }

    func save() {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? e.encode(SavedState(settings: settings, layouts: layouts)) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    var everywhere: Layout { layouts[0] }

    func layout(for bundleID: String?) -> Layout {
        guard let bundleID else { return everywhere }
        return layouts.dropFirst().first { $0.bundleID == bundleID } ?? everywhere
    }

    /// The shapes that count while this layout is in use.
    func shapes(for layout: Layout) -> [PadShape] {
        guard layout.shapesOn else { return [] }
        if layout.bundleID == nil || !layout.alsoSharedShapes || !everywhere.shapesOn { return layout.shapes.filter(\.on) }
        return (layout.shapes + everywhere.shapes).filter(\.on)
    }

    /// Adds one more drawing to a shape, wherever it lives. False when it is full or gone.
    @discardableResult
    func addSample(_ stroke: [Pt], to shape: UUID) -> Bool {
        for i in layouts.indices {
            guard let j = layouts[i].shapes.firstIndex(where: { $0.id == shape }) else { continue }
            guard layouts[i].shapes[j].samples.count < PadShape.maxSamples else { return false }
            layouts[i].shapes[j].samples.append(stroke)
            return true
        }
        return false
    }

    /// Adds the layout, or replaces the one the same app already has. Returns its id.
    @discardableResult
    func add(_ layout: Layout) -> UUID {
        if let id = layout.bundleID, let i = layouts.firstIndex(where: { $0.bundleID == id }) {
            layouts[i] = layout
        } else if layout.bundleID == nil {
            var l = layout
            l.name = "Everywhere"
            layouts[0] = l
        } else {
            layouts.append(layout)
        }
        return layout.id
    }

    func remove(_ id: UUID) {
        guard let i = layouts.firstIndex(where: { $0.id == id }), i > 0 else { return }
        layouts.remove(at: i)
    }

    static func export(_ layout: Layout) throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try e.encode(layout)
    }

    static func importLayout(_ data: Data) throws -> Layout {
        var l = try JSONDecoder().decode(Layout.self, from: data)
        l.buttons = Array(l.buttons.prefix(Layout.maxButtons))
        return l.copy(bundleID: l.bundleID, name: l.name)
    }
}
