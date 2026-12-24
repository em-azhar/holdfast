import SwiftUI
import AppKit

/// Choose what something does, and fill in whatever that needs.
struct ActionPicker: View {
    @Binding var action: Action

    var body: some View {
        VStack(alignment: .trailing, spacing: 8) {
            Menu {
                ForEach(BuiltIn.groups, id: \.0) { group in
                    Menu(group.0) {
                        ForEach(group.1, id: \.self) { b in
                            Button { action = .builtIn(b) } label: { Label(b.title, systemImage: b.symbol) }
                        }
                    }
                }
                Divider()
                Button("App…") { choose(apps: true) }
                Button("File or folder…") { choose(apps: false) }
                Button("Link…") { action = .link("") }
                Divider()
                Button("Keyboard shortcut…") { action = .keys(KeyCombo("k", .command)) }
                Button("Type text…") { action = .type("") }
                Button("Run a Shortcut…") { action = .shortcut(name: "") }
                Divider()
                Button("Nothing") { action = .none }
            } label: {
                Label(action.title, systemImage: action.symbol)
            }
            .fixedSize()
            .frame(width: 230, alignment: .trailing)

            detail
        }
    }

    @ViewBuilder private var detail: some View {
        switch action {
        case .keys(let k):
            ShortcutField(combo: k) { action = .keys($0) }
        case .link(let s):
            TextField("example.com", text: Binding(get: { s }, set: { action = .link($0) }))
                .textFieldStyle(.roundedBorder).frame(width: 230)
        case .type(let t):
            TextField("Text to type", text: Binding(get: { t }, set: { action = .type($0) }), axis: .vertical)
                .textFieldStyle(.roundedBorder).lineLimit(1...4).frame(width: 230)
        case .shortcut(let n):
            ShortcutsAppField(name: n) { action = .shortcut(name: $0) }
        default: EmptyView()
        }
    }

    private func choose(apps: Bool) {
        let p = NSOpenPanel()
        p.canChooseFiles = true
        p.canChooseDirectories = !apps
        p.allowsMultipleSelection = false
        if apps {
            p.allowedContentTypes = [.application]
            p.directoryURL = URL(fileURLWithPath: "/Applications")
        }
        p.prompt = "Choose"
        if p.runModal() == .OK, let url = p.url { action = .open(path: url.path) }
    }
}

/// Click, press the keys, done. Escape keeps the old one.
struct ShortcutField: View {
    var combo: KeyCombo
    var set: (KeyCombo) -> Void
    @State private var listening = false
    @State private var monitor: Any?

    var body: some View {
        Button { listening ? stop() : listen() } label: {
            Text(listening ? "Press the keys…" : combo.label)
                .font(.bench(13, .semibold)).frame(width: 206)
        }
        .tint(listening ? Theme.amber : nil)
        .onDisappear(perform: stop)
        .help("Click, then press the shortcut")
    }

    private func listen() {
        listening = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            if e.keyCode == KeyCode.escape, e.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
                stop()
                return nil
            }
            set(KeyCombo(event: e))
            stop()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        listening = false
    }
}

extension KeyCombo {
    init(event e: NSEvent) {
        var m: ModSet = []
        if e.modifierFlags.contains(.command) { m.insert(.command) }
        if e.modifierFlags.contains(.option) { m.insert(.option) }
        if e.modifierFlags.contains(.control) { m.insert(.control) }
        if e.modifierFlags.contains(.shift) { m.insert(.shift) }
        let base = e.characters(byApplyingModifiers: [])?.lowercased()
        if KeyCombo.names[e.keyCode] == nil, let base, base.count == 1, let u = base.unicodeScalars.first,
           u.value > 32, u.value < 0xF700 {
            self.init(base, m)
            code = e.keyCode
        } else {
            self.init(code: e.keyCode, m)
        }
    }
}

private struct ShortcutsAppField: View {
    var name: String
    var set: (String) -> Void
    @State private var names: [String] = []
    @State private var loaded = false

    var body: some View {
        Group {
            if loaded, names.isEmpty {
                Text("No shortcuts found in the Shortcuts app.").font(.bench(11)).foregroundStyle(Theme.quiet)
            } else {
                Picker("Shortcut", selection: Binding(get: { name }, set: set)) {
                    Text(loaded ? "Choose one" : "Loading…").tag("")
                    if !name.isEmpty, !names.contains(name) { Text(name).tag(name) }
                    ForEach(names, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden().frame(width: 230)
            }
        }
        .task {
            let out = await MacControl.output("/usr/bin/shortcuts", ["list"])
            names = out.split(separator: "\n").map(String.init).sorted { $0.localizedCompare($1) == .orderedAscending }
            loaded = true
        }
    }
}
