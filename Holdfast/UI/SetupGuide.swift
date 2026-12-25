import SwiftUI
import AppKit

/// Which permission screen this version of macOS has. Apple renamed it twice.
enum PermissionScreen {
    case classic, deviceControl, override

    static var current: PermissionScreen {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        if v.majorVersion > 27 || (v.majorVersion == 27 && v.minorVersion >= 3) { return .override }
        return v.majorVersion == 27 ? .deviceControl : .classic
    }

    var name: String {
        switch self {
        case .classic: return "Accessibility"
        case .deviceControl: return "Device Control and Data Access"
        case .override: return "System & App Protection Override"
        }
    }

    var steps: [String] {
        switch self {
        case .classic, .deviceControl:
            return ["Click Open Settings below.", "Find Holdfast in the \(name) list and switch it on.",
                    "Come back here. This page notices by itself."]
        case .override:
            return ["Click Open Settings below. In Privacy & Security, open \(name), near the bottom.",
                    "Click + and pick Holdfast. The Show Holdfast button shows you where it is.",
                    "Click the gray button, Override System Protections. The blue one, Choose Apps, only covers the apps you pick, and Holdfast has to work in all of them.",
                    "Click OK next to each warning, then Allow, and enter your Mac password.",
                    "Come back here. This page notices by itself."]
        }
    }

    static func openSettings() {
        if current != .override {
            // Older systems list the app on their own after this call. 27.3 does not.
            _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        }
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(u)
        }
    }
}

struct SetupGuide: View {
    @ObservedObject var pad: PadController
    @ObservedObject var store: Store
    var close: () -> Void
    @State var page = 0

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch page {
                case 0: welcome
                case 1: permission
                default: tryIt
                }
            }
            .padding(28)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Divider()
            HStack {
                if page > 0 { Button("Back") { page -= 1 } }
                Spacer()
                if page == 1, !pad.permitted { Button("Skip for now") { page = 2 } }
                Button(page == 2 ? "Done" : "Continue") { page == 2 ? finish() : (page += 1) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(page == 1 && !pad.permitted)
            }.padding(16)
        }
        .frame(width: 600, height: 560)
        .background(Theme.ground)
        .tint(Theme.moss)
        .onAppear { pad.showFingers = true; pad.tried = [] }
        .onDisappear { pad.showFingers = false }
    }

    private func title(_ s: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s).font(.bench(24, .bold)).foregroundStyle(Theme.text)
            Text(sub).font(.bench(14)).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 20) {
            title("One key gives your trackpad a second job",
                  "Keep \(store.settings.hold.label) down and the pad has edges that slide, a row of buttons and room to draw. Release it and you have your normal trackpad.")
            PadPicture(layout: store.everywhere, shapes: store.everywhere.shapes, size: pad.padSize, selected: nil, fingers: pad.feed)
                .frame(maxWidth: 440).frame(maxWidth: .infinity)
            if pad.padFound {
                Text("Touch your trackpad now. The dots are your fingers.").font(.bench(12)).foregroundStyle(Theme.quiet)
                    .frame(maxWidth: .infinity)
            } else {
                Label("No trackpad found. Connect one and it appears here.", systemImage: "exclamationmark.triangle.fill")
                    .font(.bench(12)).foregroundStyle(Theme.accent).frame(maxWidth: .infinity)
            }
        }
    }

    private var permission: some View {
        VStack(alignment: .leading, spacing: 18) {
            title(pad.permitted ? "Permission given" : "One permission from macOS",
                  "Holdfast needs it to keep the pointer still while you use the pad, and to press keys for you.")
            if pad.permitted {
                Label("All set. Continue to try it out.", systemImage: "checkmark.circle.fill")
                    .font(.bench(15, .semibold)).foregroundStyle(Theme.moss)
            } else {
                Card {
                    ForEach(Array(PermissionScreen.current.steps.enumerated()), id: \.offset) { i, s in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(i + 1)").font(.bench(13, .bold)).foregroundStyle(Theme.accent).frame(width: 14)
                            Text(s).font(.bench(13)).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                HStack {
                    Button("Open Settings") { PermissionScreen.openSettings() }
                    Button("Show Holdfast") { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
                }
                Text("macOS shows a strong warning here, and it is a fair one: an app with this permission could control the whole Mac. Holdfast only uses it while you hold the key, and nothing you touch or type leaves your Mac.")
                    .font(.bench(12)).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var tryIt: some View {
        VStack(alignment: .leading, spacing: 18) {
            title("Hold \(store.settings.hold.label) and try these", "Keep the key down and use one finger.")
            PadPicture(layout: store.everywhere, shapes: store.everywhere.shapes, size: pad.padSize, selected: nil, fingers: pad.feed)
                .frame(maxWidth: 360).frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 10) {
                check(.slide, "Slide a finger up the right edge for the volume")
                check(.draw, "Draw a loop in the middle for Mission Control")
                check(.tap, "Tap the top middle to play or pause")
            }
            Toggle(isOn: $store.settings.checkUpdates) {
                Text("Tell me when there is a new version. Holdfast then asks GitHub once a day.").font(.bench(12)).foregroundStyle(Theme.text)
            }.toggleStyle(.checkbox)
            Text("Everything can be changed in Settings, from the menu bar icon.").font(.bench(12)).foregroundStyle(Theme.quiet)
        }
    }

    private func check(_ s: PadController.TryStep, _ text: String) -> some View {
        let ok = pad.tried.contains(s)
        return HStack(spacing: 10) {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle").foregroundStyle(ok ? Theme.moss : Theme.quiet)
            Text(text).font(.bench(14, .medium)).foregroundStyle(Theme.text)
        }
    }

    private func finish() {
        store.settings.setupDone = true
        store.save()
        close()
    }
}
