<p align="center"><img src="docs/app-icon.png" width="180" alt="Holdfast icon"></p>
<h1 align="center">Holdfast</h1>
<p align="center">Hold a key and your Mac trackpad becomes a control pad. Let go and it is a normal trackpad again.</p>
<p align="center"><b><a href="https://github.com/em-azhar/holdfast/releases/latest/download/Holdfast.dmg">Download for Mac</a></b><br>Free. macOS 14 or newer, Apple silicon and Intel.</p>

| Slide the sides | Slide the bottom |
|:---:|:---:|
| ![Sliding the right edge changes the volume](docs/slide.png) | ![Sliding the bottom edge skips 15 seconds ahead](docs/skip.png) |
| **Tap the top row** | **Draw in the middle** |
| ![The play button lit up in the top row](docs/tap.png) | ![A loop drawn in the middle opens Mission Control](docs/draw.png) |

**Contents:** [Install](#install) · [Use it](#use-it) · [Make it yours](#make-it-yours) · [Shapes](#shapes) · [Skipping](#skipping-in-songs-and-videos) · [Templates](#templates) · [Permission and privacy](#the-permission-and-your-privacy) · [Updating](#updating) · [If something is off](#if-something-is-off) · [Uninstall](#uninstall) · [Build it](#build-it-yourself) · [How it works](#how-it-works) · [License](#license)

## Install

1. [Download Holdfast.dmg](https://github.com/em-azhar/holdfast/releases/latest/download/Holdfast.dmg) and open it.
2. Drag **Holdfast** onto **Applications**.
3. Open Holdfast from Applications. macOS will say it cannot check the app. Click **Done**.
4. Open **System Settings > Privacy & Security**, scroll down to **Security**, click **Open Anyway** next to the Holdfast message, and enter your Mac password.

You do steps 3 and 4 once for each version you download. macOS shows that warning because Holdfast is not notarized, which is Apple's malware check for apps from outside the App Store. It needs a paid developer account. If you would rather not skip the check, you can read the code here and [build it yourself](#build-it-yourself).

A setup guide then opens and walks you through [one more permission](#the-permission-and-your-privacy). After that, Holdfast lives in the menu bar.

## Use it

Keep **right ⌘** held down, then use one finger:

| Where | What it does at first |
|---|---|
| Right edge | Slide up and down for volume |
| Left edge | Slide up and down for screen brightness |
| Bottom edge | Slide left and right to skip in a song or video |
| Top row | Tap for previous, play or pause, next |
| Middle | Draw a loop for Mission Control, a roof (up, then down) to show the desktop, or a hook (down, then right) for the last app you used |

Good to know while you use it:

- **Finer control:** while sliding, drift your finger away from the edge. The slider then moves at about a third of the speed.
- **Small taps:** the trackpad taps back at each step of a slider and thumps once when you reach the end.
- **The pointer stays still** while you slide, tap or draw.
- **Clicking and scrolling still work.** A click in the middle is a normal click, and two fingers scroll as usual.
- **Shortcuts still work.** Press right ⌘ + C and it copies. The pad stays out of the way.
- **A resting thumb is ignored**, so you can leave it on the pad.

## Make it yours

Click the menu bar icon and open **Settings**.

<p align="center"><img src="docs/layouts.png" width="640" alt="The layout editor, with the trackpad on top and the list of shapes below it"></p>

### Edges

Each of the three edges can be switched off or do one of these:

| Slider | Notes |
|---|---|
| Volume, screen brightness, keyboard light | These work without the macOS permission |
| Scroll | Keeps gliding when you let go |
| Zoom | Also zooms the timeline in Premiere Pro and After Effects |
| Switch apps | Shows your open apps and opens the one you stop on |
| Switch tabs, switch desktops | |
| Undo and redo | Slide back through your changes |
| Skip in a song or video | [How skipping works](#skipping-in-songs-and-videos) |
| Two actions of mine | Any action for one way, another for the other way |

### Buttons and actions

The top row holds up to 8 buttons. A button, a shape or your own slider can do any of these:

- **Sound:** play or pause, next, previous, mute, volume
- **Screen:** brightness, sleep the display, lock the screen
- **Screenshots:** an area, the whole screen, or the capture tools
- **Mac:** Mission Control, this app's windows, show the desktop, Spotlight, desktops, last app
- **Editing:** copy, paste, cut, undo, redo, select all
- **Tabs and windows:** new, close, reopen, next, previous, back, forward, reload, minimise, full screen
- **Your own:** press any shortcut, type a text, open an app or folder, open a link, or run something from Apple's Shortcuts app

### A layout for each app

The **Everywhere** layout works in every app. Add a layout for one app and it takes over while that app is in front. This is the one for Safari:

<p align="center"><img src="docs/safari.png" width="440" alt="The Safari layout with back, forward, reload, new, close, reopen, tab overview and Reader"></p>

You can save a layout to a file, send it to someone, and add it on another Mac.

### Key and feel

- **Hold key:** ⌘, ⌥, ⌃, ⇧ or fn, left, right or either side, or several together
- **Slider reach:** how far a slider goes for the same movement
- **Taps in the trackpad:** off, light, medium or strong

### On screen

Choose what you see while the key is down: only what you are doing, the whole pad, or nothing. It can sit at the bottom of the screen or next to the pointer.

<p align="center"><img src="docs/small.png" width="700" alt="The small indicators for volume, skipping and undo"></p>

## Shapes

| Try them | Teach them |
|:---:|:---:|
| ![The practice screen says that a loop would open Mission Control](docs/practice.png) | ![A shape called Zed with four example drawings](docs/teach.png) |

- **Teach your own.** Draw a shape three times in one line, name it, and pick what it does. Holdfast warns you when it looks too much like another one.
- **Practice.** On the **Try them** screen nothing runs. You see which shape Holdfast recognised, or which one was closest.
- **Fix a miss.** If a drawing was not recognised, say what it was meant to be and it becomes one more example. Each shape holds up to 8.
- **Switch one off** without losing it.
- **Only this way round.** A loop normally counts in both directions. You can make it count in one, and use the other direction for something else.

Size and position do not matter. When a drawing fits two shapes about equally well, neither runs. Doing nothing is better than doing the wrong thing.

## Skipping in songs and videos

The app in front decides what the slider does:

| In front | What happens |
|---|---|
| Music, Spotify, TV, QuickTime Player | Moves 5 seconds per step. macOS asks once per app if Holdfast may control it. |
| VLC | Uses VLC's own 10 second jump |
| Browsers, IINA, mpv, Plex, Infuse, Movist Pro, Elmedia | Presses the left and right arrow keys, so the site or player decides how far it jumps |
| Anything else | Moves Spotify or Music if one of them is open. Otherwise it presses the arrow keys. |

## Templates

There are 54 to start from.

**General:** Music and light, Desktops, Web reading, Writing desk, Long read, Captures, On stage, Watching, Mac controls, Edges only

**For apps:**

| | |
|---|---|
| Browsers | Safari, Chrome, Firefox, Arc, Brave |
| Apple apps | Finder, Mail, Notes, Messages, Calendar, Reminders, Music, Photos, Preview, Pages, Numbers, Keynote |
| Office and notes | Word, Excel, PowerPoint, Notion |
| Code | Xcode, VS Code, Cursor, Codex, Terminal, iTerm, Ghostty |
| Chat and AI | Slack, Discord, Zoom, WhatsApp, Telegram, ChatGPT, Claude |
| Design, video and sound | Figma, Sketch, Photoshop, Premiere Pro, After Effects, Final Cut Pro, Logic Pro, Spotify, VLC |

They use each app's standard shortcuts. If you changed a shortcut in an app, change it in the layout too.

## The permission, and your privacy

Holdfast needs a powerful macOS permission to keep the pointer still while you use the pad, and to press keys for you. The name depends on your macOS version:

| macOS | Where it is in Privacy & Security |
|---|---|
| 14 to 26 | Accessibility |
| 27.0 to 27.2 | Device Control and Data Access |
| 27.3 and newer | System & App Protection Override |

On 27.3 and newer:

1. Click **+** and pick Holdfast.
2. Click the gray button, **Override System Protections**. The blue one, Choose Apps, only covers the apps you pick, and Holdfast has to work in all of them.
3. Click **OK** next to each warning, then **Allow**, and enter your Mac password.

An app with this permission could control your whole Mac, so the warning macOS shows is fair. This is what Holdfast does with it, and what it does not do:

- It only acts while you hold the key.
- Finger positions are used the moment they happen and are not saved.
- What you type is not recorded.
- No accounts, no ads, no tracking.
- Your layouts and shapes stay in one file on your Mac.
- The only thing it does online by itself is ask GitHub once a day whether there is a new version. GitHub then sees your internet address, like any website you open. You can switch this off in the setup guide or in Settings > App.

Without the permission, volume, brightness, keyboard light, switching apps and opening things still work.

## Updating

When there is a new version, the menu bar menu says so. Holdfast never downloads or installs anything by itself.

1. Quit Holdfast from the menu bar.
2. Download the new DMG, drag Holdfast onto Applications and choose **Replace**.
3. Open it, and click **Open Anyway** again as in [Install](#install).
4. If the pad does not respond, remove Holdfast from the permission list and add it again. macOS sees each version as a new app.

Your layouts and shapes stay.

## If something is off

| Problem | Try this |
|---|---|
| Nothing happens when I hold the key | Look in the menu bar menu. If it says **Finish setup**, the permission is missing. If it says **Turn on**, Holdfast is switched off. |
| Volume works, but buttons and shortcuts do not | That is the permission too. After an update, remove Holdfast from the list and add it again. |
| A shape gets missed | Open **Try them**, draw it, and add the miss as one more example. |
| A shape runs when I did not mean it | Switch it off, or make it one way only. |
| The bottom edge skips by accident | Switch it off under Settings > Layouts, or put something else there. |
| Skipping does nothing in Music, Spotify, TV or QuickTime | Allow Holdfast under **Privacy & Security > Automation**. |
| The trackpad is not found | Settings > App shows whether one was found. If you use a Magic Trackpad, connect it and it is picked up by itself. |

Anything else? Please [open an issue](https://github.com/em-azhar/holdfast/issues) and say which Mac and which macOS version you have.

**Good to know:** this is an early version, so expect rough edges. It has only been tried on a built-in MacBook trackpad so far. A Magic Trackpad should work too. It also reads the trackpad through a part of macOS that Apple does not document, so a macOS update could break it.

## Uninstall

1. If you use **Open at login**, switch it off in Settings > App.
2. Quit Holdfast from the menu bar and move it from Applications to the Trash.
3. Remove it from the permission list in Privacy & Security.
4. To delete your layouts too, remove the folder `~/Library/Application Support/Holdfast`.

## Build it yourself

You need Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`). No Apple account is needed.

```bash
git clone https://github.com/em-azhar/holdfast.git
cd holdfast
Tools/build.sh
open dist/Holdfast.app
```

| Script | What it does |
|---|---|
| `Tools/build.sh` | Makes the app in `dist/` |
| `Tools/test.sh` | Runs the tests and draws every screen to `renders/` |
| `Tools/package.sh` | Makes the DMG in `build/public/` |

macOS asks for the permission again after each build, unless you sign with your own certificate. [Config/Signing.xcconfig](Config/Signing.xcconfig) says how.

## How it works

Holdfast is written in Swift with SwiftUI and AppKit, and uses no outside libraries.

1. **The key.** An event tap watches for the hold key, and lets go as soon as you press another key, so normal shortcuts keep working.
2. **The fingers.** While the key is down, raw finger positions come from the trackpad in millimetres. That goes through MultitouchSupport, a private Apple framework.
3. **The decision.** `PadEngine` works out what one finger is doing: sliding, tapping, drawing or just resting. It knows nothing about the Mac around it, so the tests can drive it with made-up fingers.
4. **The shape.** `ShapeRecognizer` evens a line out to 48 points and measures how far it is from each example you drew. It needs a close match and a clear winner.
5. **The result.** Volume and brightness are set directly. Most other things are key presses sent to the app in front.

| Folder | What is in it |
|---|---|
| `Holdfast/Core` | Touch logic, shape recognition, layouts and templates |
| `Holdfast/System` | Trackpad input, hold key, volume, brightness, haptics, key presses, update check |
| `Holdfast/UI` | On-screen pad, settings, practice screen and setup guide |
| `HoldfastTests` | Tests |

## License

[0BSD](LICENSE). Use it, change it, share it or sell it. You do not have to credit anyone or ask first. It comes without any warranty.
