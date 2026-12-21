# Session Timer

A full-screen HH:MM:SS timer for macOS 15+, made to sit in its own Space and look clean on camera.

- Count up (default): time on the Mac this session. Pauses by itself while the screen is locked, the display is off or the Mac sleeps.
- Countdown: 1h / 2h / 4h / 6h presets or custom hours and minutes; plays one soft sound at 00:00:00.
- Menu bar item with the running time (can be turned off).
- Controls and today's total appear only when the mouse moves.

## Shortcuts
Space start/pause · Cmd+R reset · Cmd+1 count up · Cmd+2 countdown · Cmd+F full screen · Cmd+0 show timer

## Build
    xcodegen generate
    xcodebuild -project SessionTimer.xcodeproj -scheme SessionTimer -configuration Release -derivedDataPath build -allowProvisioningUpdates build
    ditto "build/Build/Products/Release/Session Timer.app" "/Applications/Session Timer.app"

The icon is drawn by `swift scripts/make_icon.swift out.png`.
