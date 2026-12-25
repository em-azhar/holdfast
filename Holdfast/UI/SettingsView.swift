import SwiftUI
import ServiceManagement

enum SettingsTab: String, CaseIterable, Hashable {
    case layouts, feel, screen, app
    var title: String {
        switch self {
        case .layouts: return "Layouts"
        case .feel: return "Key and feel"
        case .screen: return "On screen"
        case .app: return "App"
        }
    }
    var symbol: String {
        switch self {
        case .layouts: return "rectangle.lefthalf.inset.filled"
        case .feel: return "hand.point.up.left.fill"
        case .screen: return "eye.fill"
        case .app: return "gearshape.fill"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var pad: PadController
    @ObservedObject var store: Store
    @ObservedObject var updates: UpdateChecker
    var openGuide: () -> Void
    @State var tab: SettingsTab = .layouts

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            VStack(spacing: 0) {
                if !pad.permitted, store.settings.enabled { banner }
                Group {
                    switch tab {
                    case .layouts: LayoutsView(pad: pad, store: store)
                    case .feel: page { FeelPage(settings: $store.settings) }
                    case .screen: page { ScreenPage(settings: $store.settings) }
                    case .app: page { AppPage(pad: pad, store: store, updates: updates, openGuide: openGuide) }
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 860, minHeight: 640)
        .background(Theme.ground)
        .tint(Theme.moss)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(SettingsTab.allCases, id: \.self) { t in
                Button { tab = t } label: {
                    HStack(spacing: 9) {
                        Image(systemName: t.symbol).frame(width: 18)
                        Text(t.title)
                        Spacer(minLength: 0)
                    }
                    .font(.bench(13, .medium))
                    .foregroundStyle(tab == t ? Theme.paper : Theme.text)
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(tab == t ? Theme.chosen : .clear, in: RoundedRectangle(cornerRadius: 7))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == t ? .isSelected : [])
            }
            Spacer()
            Toggle("Holdfast is \(store.settings.enabled ? "on" : "off")", isOn: $store.settings.enabled)
                .toggleStyle(.switch).controlSize(.small).font(.bench(12, .medium)).foregroundStyle(Theme.text)
                .padding(.horizontal, 6)
        }
        .padding(12)
        .frame(width: 176)
    }

    private var banner: some View {
        HStack(spacing: 10) {
            Image(systemName: "key.fill").foregroundStyle(Theme.accent)
            Text("Volume, brightness and opening things work now. Keys, clicks and playback need the macOS permission.")
                .font(.bench(12)).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Finish setup") { openGuide() }
        }
        .padding(.horizontal, 20).padding(.vertical, 10)
        .background(Theme.amber.opacity(0.14))
    }

    private func page<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        ScrollView {
            VStack(spacing: 14) { c() }.padding(20).frame(maxWidth: 620).frame(maxWidth: .infinity)
        }
    }
}

struct FeelPage: View {
    @Binding var settings: Settings
    var body: some View {
        Card {
            Row("Hold this", note: "Pick one key, or several to hold together.") {
                Text(settings.hold.label).font(.bench(14, .semibold)).foregroundStyle(Theme.accent)
            }
            ForEach(Modifier.allCases, id: \.self) { m in keyRow(m) }
        }
        Card {
            Row("Slider reach", note: "Further right covers more with less movement.") {
                Slider(value: $settings.speed, in: 0.5...2, step: 0.25).frame(width: 220)
                    .accessibilityLabel("Slider reach")
            }
            Row("Taps in the trackpad", note: "A small tap for each step of a slider.") {
                Picker("Haptics", selection: $settings.haptics) {
                    ForEach(HapticLevel.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }.labelsHidden().pickerStyle(.segmented).frame(width: 260)
            }
        }
    }

    private func keyRow(_ m: Modifier) -> some View {
        let on = settings.hold.keys[m] != nil
        return HStack {
            Toggle(isOn: Binding(get: { on }, set: { v in
                if v { settings.hold.keys[m] = m == .fn ? .either : .right }
                // At least one key has to stay, or the pad could never open.
                else if settings.hold.keys.count > 1 { settings.hold.keys[m] = nil }
            })) {
                Text(m == .fn ? "fn" : "\(m.symbol)  \(m.name)").font(.bench(13)).foregroundStyle(Theme.text)
            }.toggleStyle(.checkbox)
            Spacer()
            if on, m != .fn {
                Picker("Which \(m.name)", selection: Binding(get: { settings.hold.keys[m] ?? .either }, set: { settings.hold.keys[m] = $0 })) {
                    Text("Left").tag(Side.left)
                    Text("Right").tag(Side.right)
                    Text("Either").tag(Side.either)
                }.labelsHidden().pickerStyle(.segmented).frame(width: 200)
            }
        }.frame(height: 24)
    }
}

struct ScreenPage: View {
    @Binding var settings: Settings
    var body: some View {
        Card {
            Row("Show", note: note) {
                Picker("Show", selection: $settings.hud) {
                    Text("What I'm doing").tag(HUDMode.minimal)
                    Text("Whole pad").tag(HUDMode.pad)
                    Text("Nothing").tag(HUDMode.off)
                }.labelsHidden().pickerStyle(.segmented).frame(width: 320)
            }
            Row("Where") {
                Picker("Where", selection: $settings.place) {
                    Text("Bottom of the screen").tag(HUDPlace.bottom)
                    Text("Next to the pointer").tag(HUDPlace.pointer)
                }.labelsHidden().pickerStyle(.segmented).frame(width: 320).disabled(settings.hud == .off)
            }
        }
        if settings.hud != .off {
            VStack(spacing: 8) {
                preview.padding(.horizontal, 18).padding(.vertical, 14).background(settings.hud == .minimal ? HUDPlate(radius: 14) : nil)
                Text("How it looks").font(.bench(11)).foregroundStyle(Theme.quiet)
            }.padding(.top, 10)
        }
    }

    @ViewBuilder private var preview: some View {
        let slot = SliderSlot(kind: .volume)
        if settings.hud == .pad {
            WholePad(layout: Starter.everywhere, live: .slider(.right, slot, .level(0.6), fine: false), size: .standard)
        } else {
            SliderReadout(slot: slot, reading: .level(0.6), fine: false)
        }
    }

    private var note: String {
        switch settings.hud {
        case .minimal: return "The slider, button or line in use, and nothing more."
        case .pad: return "Every part of the pad, for as long as you hold the key."
        case .off: return "Nothing on screen. You still feel the taps."
        }
    }
}

struct AppPage: View {
    @ObservedObject var pad: PadController
    @ObservedObject var store: Store
    @ObservedObject var updates: UpdateChecker
    var openGuide: () -> Void
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var loginProblem: String?

    var body: some View {
        Card {
            Row("Open at login", note: loginProblem) {
                Toggle("Open at login", isOn: Binding(get: { login }, set: setLogin)).labelsHidden().toggleStyle(.switch)
            }
            Row("macOS permission", note: pad.permitted ? "Given. Everything works." : "Needed for keys, clicks and playback.") {
                Button(pad.permitted ? "Show the guide" : "Finish setup") { openGuide() }
            }
            Row("Trackpad", note: pad.padFound ? "Found, \(Int(pad.padSize.width.rounded())) × \(Int(pad.padSize.height.rounded())) mm." : "None found. Connect one and it shows up here by itself.") {
                Image(systemName: pad.padFound ? "checkmark.circle.fill" : "questionmark.circle").foregroundStyle(pad.padFound ? Theme.moss : Theme.accent)
            }
        }
        Card {
            Row("Look for new versions", note: "Asks GitHub once a day. It only tells you, it never installs anything.") {
                Toggle("Look for new versions", isOn: $store.settings.checkUpdates).labelsHidden().toggleStyle(.switch)
            }
            Row("Holdfast \(updates.version)", note: updateNote) {
                if case .newer(_, let page) = updates.state {
                    Button("See what is new") { NSWorkspace.shared.open(page) }
                } else {
                    Button("Check now") { Task { await updates.check() } }.disabled(updates.state == .checking)
                }
            }
        }
        Card {
            Text("Private by design").font(.bench(13, .semibold)).foregroundStyle(Theme.text)
            Text("Finger positions are used the moment they happen and then forgotten. Your layouts and shapes are in one file on this Mac. The only thing Holdfast does online is look for new versions. GitHub then sees your internet address, like any website you open, and nothing about you or what you do.")
                .font(.bench(12)).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
            Button("Show that file") { store.save(); NSWorkspace.shared.activateFileViewerSelecting([store.url]) }
        }
    }

    private var updateNote: String {
        switch updates.state {
        case .idle: return "This is the version you have."
        case .checking: return "Checking…"
        case .current: return "You have the newest version."
        case .newer(let v, _): return "Version \(v) is out."
        case .failed: return "Could not reach GitHub. Try again later."
        }
    }

    private func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginProblem = nil
        } catch {
            loginProblem = "macOS said no: \(error.localizedDescription)"
        }
        login = SMAppService.mainApp.status == .enabled
    }
}
