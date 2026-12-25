import Foundation

struct Template: Identifiable {
    var id: String
    var name: String
    var note: String
    /// Bundle identifiers this template is made for. Empty for general ones.
    var apps: [String] = []
    var layout: Layout

    init(_ name: String, _ note: String, apps: [String] = [], left: SliderKind?, right: SliderKind?,
         bottom: SliderKind? = nil, _ buttons: [PadButton]) {
        id = name
        self.name = name
        self.note = note
        self.apps = apps
        var l = Layout(name: name, bundleID: apps.first)
        l.left = SliderSlot(on: left != nil, kind: left ?? .brightness)
        l.right = SliderSlot(on: right != nil, kind: right ?? .volume)
        l.bottom = SliderSlot(on: bottom != nil, kind: bottom ?? .track)
        l.buttons = buttons
        l.buttonsOn = !buttons.isEmpty
        layout = l
    }
}

private func b(_ x: BuiltIn, _ name: String = "") -> PadButton { PadButton(.builtIn(x), name: name) }
private func k(_ name: String, _ key: String, _ mods: ModSet = .command) -> PadButton {
    PadButton(.keys(KeyCombo(key, mods)), name: name)
}
private func c(_ name: String, _ code: UInt16, _ mods: ModSet = []) -> PadButton {
    PadButton(.keys(KeyCombo(code: code, mods)), name: name)
}

enum Templates {
    static let general: [Template] = [
        Template("Music and light", "Brightness, volume and playback", left: .brightness, right: .volume, bottom: .track,
                 [b(.previousTrack), b(.playPause), b(.nextTrack)]),
        Template("Desktops", "Move between windows and spaces", left: .apps, right: .volume, bottom: .desktops,
                 [b(.missionControl), b(.appWindows), b(.showDesktop), b(.lastApp)]),
        Template("Web reading", "Tabs and pages for any browser", left: .tabs, right: .scroll,
                 [b(.back), b(.forward), b(.reload), b(.newTab), b(.closeTab)]),
        Template("Writing desk", "Fix, move and format text", left: .undoRedo, right: .scroll,
                 [b(.copy), b(.paste), b(.undo), k("Bold", "b"), k("Italic", "i")]),
        Template("Long read", "Scroll and zoom, nothing else", left: .zoom, right: .scroll,
                 [c("Up", KeyCode.pageUp), c("Down", KeyCode.pageDown)]),
        Template("Captures", "Every kind of screenshot", left: .brightness, right: .zoom,
                 [b(.shotArea), b(.shotScreen), b(.shotTools)]),
        Template("On stage", "Slides forward and back, big targets", left: .brightness, right: .volume,
                 [c("Back", KeyCode.left), c("Next", KeyCode.right)]),
        Template("Watching", "Play, skip and find your place", left: .brightness, right: .volume, bottom: .track,
                 [c("Back", KeyCode.left), c("Play", KeyCode.space), c("Ahead", KeyCode.right), k("Full", "f", [])]),
        Template("Mac controls", "Lights, lock and search", left: .keyboardLight, right: .brightness,
                 [b(.spotlight), b(.sleepDisplay), b(.lockScreen), b(.mute)]),
        Template("Edges only", "Two sliders and a plain trackpad", left: .brightness, right: .volume, []),
    ]

    static let forApps: [Template] = [
        Template("Safari", "Tabs, tab overview and Reader", apps: ["com.apple.Safari"], left: .tabs, right: .scroll, bottom: .zoom,
                 [b(.back), b(.forward), b(.reload), b(.newTab), b(.closeTab), b(.reopenTab),
                  k("Overview", "\\", [.command, .shift]), k("Reader", "r", [.command, .shift])]),
        Template("Chrome", "Tabs, history and the address bar", apps: ["com.google.Chrome"], left: .tabs, right: .scroll, bottom: .zoom,
                 [b(.back), b(.forward), b(.reload), b(.newTab), b(.closeTab), b(.reopenTab), k("Address", "l")]),
        Template("Firefox", "Tabs and pages", apps: ["org.mozilla.firefox"], left: .tabs, right: .scroll, bottom: .zoom,
                 [b(.back), b(.forward), b(.reload), b(.newTab), b(.closeTab), b(.reopenTab)]),
        Template("Arc", "Tabs and the sidebar", apps: ["company.thebrowser.Browser"], left: .tabs, right: .scroll,
                 [b(.back), b(.forward), k("New", "t"), b(.closeTab), k("Sidebar", "s")]),
        Template("Finder", "Folders, views and quick look", apps: ["com.apple.finder"], left: .zoom, right: .scroll,
                 [b(.back), b(.forward), k("Folder", "n", [.command, .shift]), c("Look", KeyCode.space),
                  k("Info", "i"), k("Hidden", ".", [.command, .shift])]),
        Template("Mail", "Triage without the toolbar", apps: ["com.apple.mail"], left: .scroll, right: .volume,
                 [k("New", "n"), k("Reply", "r"), k("Forward", "f", [.command, .shift]),
                  k("Archive", "a", [.command, .control]), k("Check", "n", [.command, .shift])]),
        Template("Notes", "Lists, titles and search", apps: ["com.apple.Notes"], left: .undoRedo, right: .scroll,
                 [k("New", "n"), k("Checklist", "l", [.command, .shift]), k("Title", "t", [.command, .shift]),
                  k("Search", "f", [.command, .option])]),
        Template("Messages", "New chat and search", apps: ["com.apple.MobileSMS"], left: .scroll, right: .volume,
                 [k("New", "n"), k("Find", "f"), c("Next", KeyCode.tab, .control)]),
        Template("Calendar", "Move through days, weeks, months", apps: ["com.apple.iCal"], left: .zoom, right: .volume,
                 [c("Back", KeyCode.left, .command), k("Today", "t"), c("Ahead", KeyCode.right, .command),
                  k("Week", "2"), k("Month", "3"), k("New", "n")]),
        Template("Reminders", "Add and sort", apps: ["com.apple.reminders"], left: .undoRedo, right: .scroll,
                 [k("New", "n"), k("Flag", "f", [.command, .shift]), k("Info", "i")]),
        Template("Music", "Playback and place in the song", apps: ["com.apple.Music"], left: .track, right: .volume,
                 [b(.previousTrack), b(.playPause), b(.nextTrack)]),
        Template("Spotify", "Playback, shuffle and like", apps: ["com.spotify.client"], left: .track, right: .volume,
                 [b(.previousTrack), b(.playPause), b(.nextTrack), k("Shuffle", "s"), k("Search", "k")]),
        Template("Photos", "Browse, edit and favourite", apps: ["com.apple.Photos"], left: .zoom, right: .scroll,
                 [c("Back", KeyCode.left), c("Next", KeyCode.right), k("Heart", ".", []), k("Edit", "e", []), k("Turn", "r")]),
        Template("Preview", "Pages, zoom and markup", apps: ["com.apple.Preview"], left: .zoom, right: .scroll,
                 [c("Back", KeyCode.pageUp), c("Next", KeyCode.pageDown), k("Turn", "r"),
                  k("Markup", "a", [.command, .shift]), k("Fit", "9")]),
        Template("Pages", "Text styles and comments", apps: ["com.apple.iWork.Pages", "com.apple.Pages"], left: .undoRedo, right: .scroll,
                 [k("Bold", "b"), k("Italic", "i"), k("Underline", "u"), k("Comment", "k", [.command, .shift]), k("Find", "f")]),
        Template("Numbers", "Cells and formulas", apps: ["com.apple.iWork.Numbers", "com.apple.Numbers"], left: .undoRedo, right: .scroll,
                 [b(.copy), b(.paste), k("Bold", "b"), k("Find", "f")]),
        Template("Keynote", "Build and play slides", apps: ["com.apple.iWork.Keynote", "com.apple.Keynote"], left: .undoRedo, right: .zoom,
                 [k("Slide", "n", [.command, .shift]), k("Copy it", "d"), k("Play", "p", [.command, .option]), k("Group", "g", [.command, .option])]),
        Template("Word", "Styles, find and undo", apps: ["com.microsoft.Word"], left: .undoRedo, right: .scroll,
                 [k("Bold", "b"), k("Italic", "i"), k("Underline", "u"), k("Find", "f"), k("Save", "s")]),
        Template("Excel", "Sheets, sums and fills", apps: ["com.microsoft.Excel"], left: .undoRedo, right: .scroll,
                 [b(.copy), b(.paste), k("Sum", "t", [.command, .shift]), k("Fill", "d"),
                  c("Sheet ‹", KeyCode.left, .option), c("Sheet ›", KeyCode.right, .option)]),
        Template("PowerPoint", "Slides and grouping", apps: ["com.microsoft.Powerpoint"], left: .undoRedo, right: .zoom,
                 [k("Slide", "n", [.command, .shift]), k("Copy it", "d"), k("Group", "g", [.command, .option]),
                  c("Play", KeyCode.returnKey, [.command, .shift])]),
        Template("Xcode", "Run, stop and jump", apps: ["com.apple.dt.Xcode"], left: .undoRedo, right: .scroll,
                 [k("Run", "r"), k("Stop", "."), k("Build", "b"), k("Test", "u"), k("Open", "o", [.command, .shift]),
                  k("Clean", "k", [.command, .shift])]),
        Template("VS Code", "Palette, terminal and files", apps: ["com.microsoft.VSCode"], left: .tabs, right: .scroll,
                 [k("Palette", "p", [.command, .shift]), k("File", "p"), k("Terminal", "`", .control),
                  k("Sidebar", "b"), k("Find", "f", [.command, .shift]), k("Save", "s")]),
        Template("Cursor", "Chat, inline edit and files", apps: ["com.todesktop.230313mzl4w4u92"], left: .tabs, right: .scroll,
                 [k("Chat", "l"), k("Edit", "k"), k("File", "p"), k("Terminal", "`", .control), k("Save", "s")]),
        Template("Terminal", "Tabs, clear and stop", apps: ["com.apple.Terminal"], left: .tabs, right: .scroll, bottom: .zoom,
                 [k("New", "t"), k("Clear", "k"), k("Stop", "c", .control), c("Last", KeyCode.up)]),
        Template("Claude", "New chat and send", apps: ["com.anthropic.claudefordesktop"], left: .scroll, right: .volume,
                 [k("New", "n"), b(.copy), b(.paste), c("Send", KeyCode.returnKey)]),
        Template("ChatGPT", "New chat and send", apps: ["com.openai.chat", "com.openai.codex"], left: .scroll, right: .volume,
                 [k("New", "n"), b(.copy), b(.paste), c("Send", KeyCode.returnKey)]),
        // Codex lives inside the ChatGPT app, so both templates are for the same one.
        Template("Codex", "Chats, terminal and review", apps: ["com.openai.codex"], left: .tabs, right: .scroll,
                 [k("New", "n"), k("Terminal", "`", .control), k("Panel", "j"), k("Review", "g", [.control, .shift]),
                  k("Files", "p"), k("Waiting", "a", [.command, .option])]),
        Template("Slack", "Jump, threads and unread", apps: ["com.tinyspeck.slackmacgap"], left: .scroll, right: .volume,
                 [k("Jump", "k"), k("Unread", "a", [.command, .shift]), k("Threads", "t", [.command, .shift]), k("Back", "[")]),
        Template("Brave", "Tabs, history and the address bar", apps: ["com.brave.Browser"], left: .tabs, right: .scroll, bottom: .zoom,
                 [b(.back), b(.forward), b(.reload), b(.newTab), b(.closeTab), b(.reopenTab), k("Address", "l")]),
        Template("iTerm", "Tabs, splits and clear", apps: ["com.googlecode.iterm2"], left: .tabs, right: .scroll, bottom: .zoom,
                 [k("New", "t"), k("Split", "d"), k("Clear", "k"), k("Stop", "c", .control), c("Last", KeyCode.up)]),
        Template("Ghostty", "Tabs, splits and clear", apps: ["com.mitchellh.ghostty"], left: .tabs, right: .scroll, bottom: .zoom,
                 [k("New", "t"), k("Split", "d"), k("Clear", "k"), k("Stop", "c", .control), c("Last", KeyCode.up)]),
        Template("WhatsApp", "New chat and search", apps: ["net.whatsapp.WhatsApp"], left: .scroll, right: .volume,
                 [k("New", "n"), k("Find", "f"), b(.shotArea)]),
        Template("Telegram", "Search and chats", apps: ["ru.keepcoder.Telegram"], left: .scroll, right: .volume,
                 [k("Find", "f"), k("Jump", "k"), b(.shotArea)]),
        Template("VLC", "Play, skip and full screen", apps: ["org.videolan.vlc"], left: .brightness, right: .volume,
                 [c("Back", KeyCode.left, [.command, .option]), c("Play", KeyCode.space),
                  c("Ahead", KeyCode.right, [.command, .option]), k("Full", "f")]),
        Template("Sketch", "Tools and zoom", apps: ["com.bohemiancoding.sketch3"], left: .undoRedo, right: .zoom,
                 [k("Artboard", "a", []), k("Box", "r", []), k("Text", "t", []), k("Pen", "v", []), k("Group", "g"), k("Copy it", "d")]),
        Template("Discord", "Mute, deafen and jump", apps: ["com.hnc.Discord"], left: .scroll, right: .volume,
                 [k("Mute", "m", [.command, .shift]), k("Deafen", "d", [.command, .shift]), k("Jump", "k")]),
        Template("Zoom", "Mute, camera and share", apps: ["us.zoom.xos"], left: .brightness, right: .volume,
                 [k("Mute", "a", [.command, .shift]), k("Camera", "v", [.command, .shift]), k("Share", "s", [.command, .shift]),
                  k("Chat", "h", [.command, .shift])]),
        Template("Notion", "Pages, search and to-dos", apps: ["notion.id"], left: .undoRedo, right: .scroll,
                 [k("New", "n"), k("Search", "p"), b(.back), b(.forward), k("Sidebar", "\\")]),
        Template("Figma", "Tools and zoom", apps: ["com.figma.Desktop"], left: .undoRedo, right: .zoom,
                 [k("Move", "v", []), k("Frame", "f", []), k("Pen", "p", []), k("Text", "t", []), k("Group", "g"), k("Copy it", "d")]),
        Template("Photoshop", "Brush, layers and zoom", apps: ["com.adobe.Photoshop"], left: .undoRedo, right: .zoom,
                 [k("Brush", "b", []), k("Eraser", "e", []), k("Move", "v", []), k("Layer", "n", [.command, .shift]), k("Deselect", "d")]),
        Template("Final Cut Pro", "Cut, play and zoom the timeline", apps: ["com.apple.FinalCut"], left: .undoRedo, right: .zoom,
                 [k("Back", "j", []), c("Play", KeyCode.space), k("Ahead", "l", []), k("Blade", "b"), k("Select", "a", []), k("Fit", "z", .shift)]),
        Template("Premiere Pro", "Cut, mark and zoom the timeline",
                 apps: ["com.adobe.PremierePro.26", "com.adobe.PremierePro.27", "com.adobe.PremierePro.25", "com.adobe.PremierePro.24",
                        "com.adobe.PremierePro.23", "com.adobe.PremierePro"], left: .undoRedo, right: .zoom,
                 [c("Play", KeyCode.space), k("Cut", "k"), k("Marker", "m", []), k("Pick", "v", []), k("Razor", "c", []), k("Save", "s")]),
        Template("After Effects", "Layers, keyframes and time", apps: ["com.adobe.AfterEffects"], left: .undoRedo, right: .zoom,
                 [c("Play", KeyCode.space), k("Keys", "u", []), k("Split", "d", [.command, .shift]), k("Copy it", "d"),
                  k("Pick", "v", []), k("Start", "b", []), k("End", "n", [])]),
        Template("Logic Pro", "Transport and mixer", apps: ["com.apple.logic10"], left: .undoRedo, right: .volume,
                 [c("Play", KeyCode.space), k("Record", "r", []), k("Loop", "c", []), k("Mixer", "x", []), k("Metronome", "k", [])]),
    ]

    static var all: [Template] { general + forApps }
    static func forBundle(_ id: String) -> Template? {
        if let t = forApps.first(where: { $0.apps.contains(id) }) { return t }
        // Adobe puts the version in the name, so next year's Premiere is still Premiere.
        return id.hasPrefix("com.adobe.PremierePro.") ? forApps.first { $0.name == "Premiere Pro" } : nil
    }
}
