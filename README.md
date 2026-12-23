<p align="center"><img src="docs/logo.png" width="128" alt="HoldPad's icon"></p>

# HoldPad

Turns a Mac's trackpad into a control pad while you hold a key. Let go of the key and it is a normal trackpad again.

<p align="center"><img src="docs/pad.png" width="260" alt="The on-screen pad: a slider down each side, buttons along the top and a drawing area in the middle"></p>

Hold **right ⌘** and touch the trackpad with one finger:

| Where | What it does at first |
|---|---|
| Left edge, slide | Screen brightness |
| Right edge, slide | Volume |
| Top strip, tap | Previous, play/pause, next |
| Middle, draw ◯ | Mission Control |
| Middle, draw V | Show desktop |
| Middle, draw ^ | Windows of the current app |

Everything can be changed in Settings. They are in **System Settings ▸ HoldPad**, at the bottom of the sidebar; the menu bar icon and opening HoldPad again also lead there. The menu bar icon can be turned off under General.


- **Sizes** of every part, with a live preview
- **Actions** for the sliders, up to 8 buttons, and shapes you teach by drawing them three times
- **Layouts** for single apps, and templates to start from
- The **key** to hold (left, right or either ⌘, among others), the on-screen pad, haptic taps and opening at login

Two-finger scrolling and the other macOS gestures keep working. The built-in trackpad and a Magic Trackpad are both supported in the code; only the built-in one has been tried.

## Install

Requires an Apple silicon Mac with macOS 14 or later and the Xcode Command Line Tools (`xcode-select --install`).

```sh
./build.sh            # builds build/HoldPad.app and runs the self-tests
./build.sh install    # also copies it to ~/Applications, adds it to System Settings and opens it
```

`build.sh` signs with your "Apple Development" certificate if you have one, otherwise ad hoc. A certificate puts your name or email in the built app, so don't share an app built that way.

## Permission

Music, volume, brightness, Mission Control, locking and opening things are built to work without special permission. Actions that press keys for you (copy, paste, tabs, zoom, scroll, your own shortcuts) need **Accessibility**, called **System & App Protection Override** on macOS 27.3 and later. That permission is very broad, so leave it off unless you want those actions.

## Privacy

HoldPad has no server and never goes online. Touches are used as they happen and are not saved. Settings and taught shapes stay in `~/Library/Application Support/HoldPad`.

## How it works

| File | What it does |
|---|---|
| `Touch.swift` | Reads finger positions while the key is held |
| `Engine.swift` | Turns them into slider steps, button presses and shapes, and holds the pointer still |
| `Recognizer.swift` | Compares a drawn shape with the taught ones |
| `Model.swift` | Actions, layouts, sizes and saved settings |
| `System.swift` | Volume, brightness, media and the other actions |
| `HUD.swift`, `Settings.swift` | The on-screen pad and the settings window |
| `Pane/SettingsPane.swift` | HoldPad's page in System Settings |
| `Link.swift` | Messages between that page and the app |
| `SelfTest.swift` | Tests with made-up finger movements |

HoldPad uses private Apple frameworks (MultitouchSupport, DisplayServices, CoreBrightness, MediaRemote and login). They are not official interfaces, so a macOS update can break them, and the app can't go on the Mac App Store.

## License

MIT
