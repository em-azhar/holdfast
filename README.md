<p align="center"><img src="docs/app-icon.png" width="180" alt="Holdfast icon"></p>
<h1 align="center">Holdfast</h1>
<p align="center">Hold a key and your Mac trackpad becomes a control pad. Let go and it is a normal trackpad again.</p>
<p align="center"><b><a href="https://github.com/em-azhar/holdfast/releases/latest/download/Holdfast.dmg">Download for Mac</a></b><br>Free. macOS 14 or newer, Apple silicon and Intel.</p>

| Slide an edge | Tap the top row | Draw in the middle |
|:---:|:---:|:---:|
| ![Volume slider on the right edge](docs/slide.png) | ![Play button lit up](docs/tap.png) | ![A loop drawn in the middle](docs/draw.png) |

## Install

1. [Download Holdfast.dmg](https://github.com/em-azhar/holdfast/releases/latest/download/Holdfast.dmg) and open it.
2. Drag **Holdfast** onto **Applications**.
3. Open Holdfast from Applications. macOS will say it cannot check the app. Click **Done**.
4. Open **System Settings > Privacy & Security**, scroll down to **Security**, click **Open Anyway** next to the Holdfast message, and enter your Mac password.

You do steps 3 and 4 once. macOS shows that warning because Holdfast is not notarized, which is Apple's malware check for apps from outside the App Store. It needs a paid developer account. If you would rather not skip the check, you can read the code here and [build it yourself](#build-it-yourself).

A setup guide then opens and walks you through one more permission.

## Use it

Keep **right ⌘** held down, then use one finger:

- **Right edge:** slide for volume
- **Left edge:** slide for screen brightness
- **Top row:** tap for previous, play/pause, next
- **Middle:** draw a loop for Mission Control, a roof (up then down) to show the desktop, or a hook (down then right) for the last app

While sliding, drift your finger inward for finer control.

## Make it yours

![The layout editor](docs/layouts.png)

Click the menu bar icon and open Settings.

- Put something else on any edge: scroll, zoom, tabs, desktops, undo and redo, position in a song, and more
- Up to 8 buttons in the top row: media, screenshots, windows, your own shortcuts, typed text, apps, links, or anything from the Shortcuts app
- Teach it your own shapes by drawing each one three times
- Give each app its own layout, or start from one of 51 templates
- Change the hold key, slider reach, haptic strength and what shows on screen
- Save a layout to a file and share it

## The permission, and your privacy

Holdfast asks for a powerful macOS permission. It needs it to keep the pointer still while you use the pad, and to press keys for you. The name depends on your macOS version:

| macOS | Where it is in Privacy & Security |
|---|---|
| 14 to 26 | Accessibility |
| 27.0 to 27.2 | Device Control and Data Access |
| 27.3 and newer | System & App Protection Override |

An app with this permission could control your whole Mac, so the warning macOS shows is fair. Holdfast only acts while you hold the key. It has no accounts and no tracking, and never goes online by itself. Finger positions are used the moment they happen and are not saved. Your layouts stay in one file on your Mac.

Volume, brightness and opening apps work without the permission.

## Good to know

- This is a first version. Expect rough edges, and please [open an issue](https://github.com/em-azhar/holdfast/issues) if something feels off.
- After you update Holdfast, macOS may ask for the permission again. If the pad stops responding, remove Holdfast from the list and add it back.
- It reads the trackpad through a part of macOS that Apple does not document, so a macOS update could break it.
- The setup window uses more CPU than it should while you touch the trackpad. It stops when you close the window.

## Build it yourself

You need Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
git clone https://github.com/em-azhar/holdfast.git
cd holdfast
Tools/build.sh
open dist/Holdfast.app
```

`Tools/test.sh` runs the tests and `Tools/package.sh` makes the DMG. No Apple account is needed. To sign with your own certificate, see [Config/Signing.xcconfig](Config/Signing.xcconfig).

| Folder | What is in it |
|---|---|
| `Holdfast/Core` | Touch logic, shape recognition, layouts and templates |
| `Holdfast/System` | Trackpad input, hold key, volume, brightness, haptics, key presses |
| `Holdfast/UI` | On-screen pad, settings and setup guide |
| `HoldfastTests` | Tests |
