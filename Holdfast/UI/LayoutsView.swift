import SwiftUI
import AppKit
import UniformTypeIdentifiers

extension UTType {
    static let holdfastLayout = UTType(exportedAs: "com.personal.holdfast.layout", conformingTo: .json)
}

enum AppInfo {
    static func url(_ id: String) -> URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) }
    static func icon(_ id: String) -> NSImage? { url(id).map { NSWorkspace.shared.icon(forFile: $0.path) } }
    static func name(_ url: URL) -> String {
        FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}

struct LayoutsView: View {
    @ObservedObject var pad: PadController
    @ObservedObject var store: Store
    @State private var id: UUID?
    @State var part: PadPart? = .edge(.right)
    @State private var showTemplates = false
    @State private var teach: ShapeLesson?
    @State private var practising = false
    @State private var problem: String?

    private var index: Int { store.layouts.firstIndex { $0.id == id } ?? 0 }
    private var layout: Binding<Layout> {
        // Looked up by id each time, so a deleted layout can never be written to.
        Binding(get: { store.layouts[index] }, set: { store.layouts[index] = $0 })
    }

    var body: some View {
        VStack(spacing: 0) {
            strip
            Divider()
            ScrollView {
                VStack(spacing: 16) {
                    PadPicture(layout: layout.wrappedValue, shapes: store.shapes(for: layout.wrappedValue), size: pad.padSize,
                               selected: part) { part = $0 }
                        .frame(maxWidth: 560)
                    PartsSwitches(layout: layout)
                    inspector
                }
                .padding(20)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
        }
        .sheet(isPresented: $showTemplates) {
            TemplateSheet { t in
                add(t.layout.copy(bundleID: installed(t), name: t.name), template: t)
            }
        }
        .sheet(item: $teach) { lesson in
            TeachSheet(pad: pad, store: store, layoutID: layout.wrappedValue.id, lesson: lesson)
        }
        .sheet(isPresented: $practising) {
            PracticeSheet(pad: pad, store: store, layoutID: layout.wrappedValue.id)
        }
        .alert("That did not work", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK") { problem = nil }
        } message: { Text(problem ?? "") }
    }

    // MARK: Which layout

    private var strip: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.layouts) { l in chip(l) }
                }.padding(.vertical, 10).padding(.leading, 20)
            }
            Menu {
                Button("For an app…") { addForApp() }
                Button("From a template…") { showTemplates = true }
                Button("From a file…") { importFile() }
            } label: { Label("Add", systemImage: "plus") }
                .fixedSize()
            Menu {
                Button("Save as a file…") { exportFile() }
                Button("Copy the everywhere layout here") {
                    let l = layout.wrappedValue
                    var c = store.everywhere.copy(bundleID: l.bundleID, name: l.name)
                    c.id = l.id
                    layout.wrappedValue = c
                }.disabled(index == 0)
                Divider()
                Button("Remove this layout", role: .destructive) {
                    let gone = layout.wrappedValue.id
                    id = nil
                    store.remove(gone)
                }.disabled(index == 0)
            } label: { Image(systemName: "ellipsis.circle") }
                .menuIndicator(.hidden).fixedSize().padding(.trailing, 20)
                .accessibilityLabel("More")
        }
    }

    private func chip(_ l: Layout) -> some View {
        let on = l.id == layout.wrappedValue.id
        return Button {
            id = l.id
            part = nil
        } label: {
            HStack(spacing: 6) {
                if let b = l.bundleID, let img = AppInfo.icon(b) {
                    Image(nsImage: img).resizable().frame(width: 18, height: 18)
                } else {
                    Image(systemName: l.bundleID == nil ? "globe" : "app.dashed").font(.system(size: 12))
                }
                Text(l.name).font(.bench(12, .semibold)).lineLimit(1)
            }
            .padding(.horizontal, 11).padding(.vertical, 6)
            .foregroundStyle(on ? Theme.paper : Theme.text)
            .background(on ? Theme.chosen : Theme.card, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(on ? Theme.moss : Theme.line))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Editing the chosen part

    @ViewBuilder private var inspector: some View {
        switch part {
        case .edge(let e):
            if layout.wrappedValue[e].on { SliderInspector(edge: e, slot: slot(e)) } else { hint }
        case .button(let bid):
            if layout.wrappedValue.buttonsOn, layout.wrappedValue.buttons.contains(where: { $0.id == bid }) {
                ButtonInspector(layout: layout, id: bid) { part = $0.map { .button($0) } }
            } else { hint }
        case .middle:
            ShapesInspector(layout: layout, shared: store.everywhere, canTry: !store.shapes(for: layout.wrappedValue).isEmpty,
                            tryThem: { practising = true }, teach: { teach = $0 })
        case nil: hint
        }
    }

    private var hint: some View {
        Text("Click a part of the trackpad to change what it does.")
            .font(.bench(13)).foregroundStyle(Theme.quiet).padding(.vertical, 12)
    }

    private func slot(_ e: Edge) -> Binding<SliderSlot> {
        Binding(get: { layout.wrappedValue[e] }, set: { layout.wrappedValue[e] = $0 })
    }

    // MARK: Adding

    private func installed(_ t: Template) -> String? { t.apps.first { AppInfo.url($0) != nil } ?? t.apps.first }

    private func add(_ l: Layout, template: Template) {
        if template.apps.isEmpty {
            // A general template replaces the layout being edited but keeps its shapes.
            var c = l
            let old = layout.wrappedValue
            c.id = old.id; c.name = old.name; c.bundleID = old.bundleID
            c.shapes = old.shapes; c.shapesOn = old.shapesOn; c.alsoSharedShapes = old.alsoSharedShapes
            layout.wrappedValue = c
            part = nil
        } else {
            // Let the template sheet close first.
            DispatchQueue.main.async {
                if let old = store.layouts.first(where: { $0.bundleID != nil && $0.bundleID == l.bundleID }) {
                    let a = NSAlert()
                    a.messageText = "Replace the layout “\(old.name)”?"
                    a.informativeText = "This app already has a layout. The template takes its place, with its buttons, sliders and shapes."
                    a.addButton(withTitle: "Replace")
                    a.addButton(withTitle: "Cancel")
                    guard a.runModal() == .alertFirstButtonReturn else { return }
                }
                id = store.add(l)
                part = nil
            }
        }
    }

    private func addForApp() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.application]
        p.directoryURL = URL(fileURLWithPath: "/Applications")
        p.prompt = "Add"
        guard p.runModal() == .OK, let url = p.url, let bid = Bundle(url: url)?.bundleIdentifier else { return }
        if let old = store.layouts.first(where: { $0.bundleID == bid }) { id = old.id; return }
        let base = Templates.forBundle(bid)?.layout ?? {
            var l = store.everywhere
            l.shapes = []
            return l
        }()
        id = store.add(base.copy(bundleID: bid, name: AppInfo.name(url)))
        part = nil
    }

    private func exportFile() {
        let p = NSSavePanel()
        p.allowedContentTypes = [.holdfastLayout]
        p.nameFieldStringValue = layout.wrappedValue.name
        guard p.runModal() == .OK, let url = p.url else { return }
        do { try Store.export(layout.wrappedValue).write(to: url, options: .atomic) }
        catch { problem = error.localizedDescription }
    }

    private func importFile() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.holdfastLayout, .json]
        p.prompt = "Add"
        guard p.runModal() == .OK, let url = p.url else { return }
        do {
            let l = try Store.importLayout(Data(contentsOf: url))
            let a = NSAlert()
            if let old = store.layouts.first(where: { $0.bundleID == l.bundleID }) {
                a.messageText = "Replace the layout “\(old.name)”?"
                a.informativeText = "There is already a layout for this. The one from the file takes its place."
                a.addButton(withTitle: "Replace")
                a.addButton(withTitle: "Cancel")
                guard a.runModal() == .alertFirstButtonReturn else { return }
            }
            store.add(l)
            id = l.bundleID == nil ? store.everywhere.id : l.id
            part = nil
        } catch {
            problem = "That file is not a Holdfast layout."
        }
    }
}

private struct PartsSwitches: View {
    @Binding var layout: Layout
    var body: some View {
        HStack(spacing: 18) {
            Toggle("Left edge", isOn: $layout.left.on)
            Toggle("Right edge", isOn: $layout.right.on)
            Toggle("Bottom edge", isOn: $layout.bottom.on)
            Toggle("Buttons", isOn: Binding(get: { layout.buttonsOn }, set: {
                layout.buttonsOn = $0
                if $0, layout.buttons.isEmpty { layout.buttons = [PadButton(.playPause)] }
            }))
            Toggle("Shapes", isOn: $layout.shapesOn)
        }
        .toggleStyle(.checkbox).font(.bench(12, .medium)).tint(Theme.moss)
    }
}

private struct SliderInspector: View {
    var edge: Edge
    @Binding var slot: SliderSlot
    var body: some View {
        Card {
            Row("\(edge.rawValue.capitalized) edge", note: edge == .bottom ? "Slide left and right." : "Slide up and down. Drift inward for finer control.") {
                Picker("Slider", selection: $slot.kind) {
                    ForEach(SliderKind.allCases, id: \.self) { Label($0.title, systemImage: $0.symbol).tag($0) }
                }.labelsHidden().fixedSize().frame(width: 230, alignment: .trailing)
            }
            if slot.kind == .custom {
                Row(edge == .bottom ? "Sliding right" : "Sliding up") { ActionPicker(action: $slot.up) }
                Row(edge == .bottom ? "Sliding left" : "Sliding down") { ActionPicker(action: $slot.down) }
            }
        }
    }
}

private struct ButtonInspector: View {
    @Binding var layout: Layout
    var id: UUID
    var select: (UUID?) -> Void

    private var i: Int { layout.buttons.firstIndex { $0.id == id } ?? 0 }
    private var button: Binding<PadButton> {
        Binding(get: { layout.buttons.indices.contains(i) ? layout.buttons[i] : PadButton(.none) },
                set: { if layout.buttons.indices.contains(i) { layout.buttons[i] = $0 } })
    }

    var body: some View {
        Card {
            Row("Button \(i + 1)") { ActionPicker(action: button.action) }
            Row("Name", note: "Leave empty to use the action's own name.") {
                TextField(button.wrappedValue.action.short, text: button.name)
                    .textFieldStyle(.roundedBorder).frame(width: 230)
            }
            if layout.buttons.count <= 3, layout.buttons.count > 1 {
                Row("Width") {
                    Slider(value: button.weight, in: 0.5...3, step: 0.25).frame(width: 230).tint(Theme.moss)
                }
            }
            HStack {
                Button { move(-1) } label: { Image(systemName: "arrow.left") }.disabled(i == 0).help("Move left")
                    .accessibilityLabel("Move left")
                Button { move(1) } label: { Image(systemName: "arrow.right") }.disabled(i >= layout.buttons.count - 1).help("Move right")
                    .accessibilityLabel("Move right")
                Spacer()
                Button("Remove") {
                    layout.buttons.removeAll { $0.id == id }
                    if layout.buttons.isEmpty { layout.buttonsOn = false }
                    select(nil)
                }
                Button("Add a button") {
                    let new = PadButton(.none)
                    layout.buttons.insert(new, at: i + 1)
                    select(new.id)
                }.disabled(layout.buttons.count >= Layout.maxButtons)
            }
        }
    }

    private func move(_ by: Int) {
        let from = i, to = from + by
        guard layout.buttons.indices.contains(to) else { return }
        layout.buttons.swapAt(from, to)
    }
}

private struct ShapesInspector: View {
    @Binding var layout: Layout
    var shared: Layout
    var canTry: Bool
    var tryThem: () -> Void
    var teach: (ShapeLesson) -> Void

    var body: some View {
        Card {
            HStack {
                Text("Shapes").font(.bench(13, .semibold)).foregroundStyle(Theme.text)
                Spacer()
                Button("Try them…") { tryThem() }.disabled(!canTry)
                Button("Teach a shape…") { teach(ShapeLesson()) }.disabled(!layout.shapesOn)
            }
            if layout.shapes.isEmpty {
                Text("None of its own yet. Teach one by drawing it three times.").font(.bench(12)).foregroundStyle(Theme.quiet)
            }
            ForEach($layout.shapes) { $s in
                HStack(alignment: .top, spacing: 12) {
                    ShapeThumb(points: s.samples.first ?? [], arrow: s.oneWay).frame(width: 44, height: 34).opacity(s.on ? 1 : 0.35)
                    VStack(alignment: .leading, spacing: 3) {
                        TextField("Name", text: $s.name).textFieldStyle(.roundedBorder).frame(width: 110)
                        Text(about(s)).font(.bench(11)).foregroundStyle(Theme.quiet)
                    }
                    Spacer(minLength: 4)
                    ActionPicker(action: $s.action).disabled(!s.on)
                    Toggle("\(s.name) is on", isOn: $s.on).labelsHidden().toggleStyle(.switch).controlSize(.small).padding(.top, 3)
                        .help(s.on ? "Switch this shape off without losing it" : "Switch this shape back on")
                    Menu {
                        Button("Change the drawings…") { teach(ShapeLesson(shape: s)) }
                        if s.isClosed {
                            Toggle("Only this way round", isOn: $s.oneWay)
                                .disabled(!s.oneWay && !ShapeRecognizer.consistent(s.samples, eitherWay: false))
                        }
                        Divider()
                        Button("Remove", role: .destructive) { layout.shapes.removeAll { $0.id == s.id } }
                    } label: { Image(systemName: "ellipsis") }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().padding(.top, 4)
                        .accessibilityLabel("More for \(s.name)")
                }
            }
            if layout.bundleID != nil {
                Toggle("Also use the \(shared.shapes.count) shapes from Everywhere", isOn: $layout.alsoSharedShapes)
                    .toggleStyle(.checkbox).font(.bench(12))
            }
        }
    }

    private func about(_ s: PadShape) -> String {
        "\(s.samples.count) drawing\(s.samples.count == 1 ? "" : "s")" + (s.oneWay ? ", one way" : "")
    }
}

struct TemplateSheet: View {
    var pick: (Template) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private func found(_ t: [Template]) -> [Template] {
        search.isEmpty ? t : t.filter { ($0.name + $0.note).localizedCaseInsensitiveContains(search) }
    }
    private var mine: [Template] { found(Templates.forApps).filter { $0.apps.contains { AppInfo.url($0) != nil } } }
    private var others: [Template] { found(Templates.forApps).filter { !$0.apps.contains { AppInfo.url($0) != nil } } }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Templates").font(.bench(17, .semibold)).foregroundStyle(Theme.text)
                Spacer()
                TextField("Search", text: $search).textFieldStyle(.roundedBorder).frame(width: 180)
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(16)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    section("Apps on this Mac", "Each one is added as its own layout.", mine)
                    section("For anything", "Replaces the layout you are editing. Your shapes stay.", found(Templates.general))
                    section("Other apps", "Ready for when you install them.", others)
                    if mine.isEmpty, others.isEmpty, found(Templates.general).isEmpty {
                        Text("Nothing matches “\(search)”.").font(.bench(13)).foregroundStyle(Theme.quiet)
                    }
                }.padding(16)
            }
        }
        .frame(width: 640, height: 520)
        .background(Theme.ground)
    }

    @ViewBuilder private func section(_ title: String, _ note: String, _ items: [Template]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.bench(14, .semibold)).foregroundStyle(Theme.text)
                Text(note).font(.bench(11)).foregroundStyle(Theme.quiet)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 10)], spacing: 10) {
                    ForEach(items) { t in
                        Button { pick(t); dismiss() } label: { tile(t) }.buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func tile(_ t: Template) -> some View {
        HStack(spacing: 10) {
            if let id = t.apps.first(where: { AppInfo.url($0) != nil }), let img = AppInfo.icon(id) {
                Image(nsImage: img).resizable().frame(width: 28, height: 28)
            } else {
                Image(systemName: t.layout.right.kind.symbol).foregroundStyle(Theme.accent).frame(width: 28, height: 28)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(t.name).font(.bench(13, .semibold)).foregroundStyle(Theme.text)
                Text(t.note).font(.bench(11)).foregroundStyle(Theme.quiet).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(10).frame(maxWidth: .infinity, minHeight: 68, maxHeight: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
        .contentShape(Rectangle())
    }
}
