# Session Timer

A big full-screen HH:MM:SS timer for macOS. White monospaced digits on pure black, with nothing else on the face, so it looks clean on camera. It runs in its own full-screen Space: swipe to it to see how long you've been on the Mac.

![Session Timer](docs/screenshot.png)

## Features
- **Count up** (default): time on the Mac this session. Pauses by itself while the screen is locked, the display is off or the Mac is asleep, and picks up again after.
- **Countdown**: presets of 1h, 2h, 4h or 6h, or custom hours and minutes. It stops at 00:00:00 and plays one soft sound.
- **Menu bar item** with the running time, plus Show Timer / Start-Pause / Reset. It can be turned off.
- **Today's total** for each day. It shows, with the controls, only when you move the mouse.
- Keeps its state between launches. Updates once a second, with no animations; colon blink is optional and off by default.

## Shortcuts
| Key | Action |
| --- | --- |
| Space | Start / pause |
| Cmd+R | Reset |
| Cmd+1 / Cmd+2 | Count up / countdown |
| Cmd+F | Full screen on / off |
| Cmd+0 | Show the timer |

## Requirements
macOS 15 or later, Apple Silicon.

## Build
You need Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
scripts/build.sh              # clean Release build, installed to /Applications
scripts/build.sh --no-install # build only
```

To sign with your own team, change `DEVELOPMENT_TEAM` in `project.yml`.

The app icon is drawn by `swift scripts/make_icon.swift icon.png`.
