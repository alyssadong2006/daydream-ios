# Daydream for iPhone

Daydream is a personal iPhone app with a pastel, pixel-art interface. It combines birthdays, offline music, photo cleanup, a custom keyboard, widgets, theme packs, and local backups. Google Calendar sync and YouTube audio import require an internet connection; the app has no Daydream backend.

## Features

- **Birthdays:** reminders, optional Google Calendar sync, and birthday-only import/export.
- **Music:** import and play local audio, manage playlists, and try experimental YouTube audio import.
- **Photos:** review and mark photos/videos, then confirm deletion through Apple's Photos permission flow.
- **Keyboard:** custom appearance, offline emoji lookup, word suggestions, autocorrection, and basic Simplified Chinese Pinyin.
- **Widgets and themes:** Quick Launcher and music controls, with customizable colors and theme packs.
- **Backup:** export or restore app data and settings in a `.daydream` archive.

Some integrations and extension behavior still need physical-device verification; see the guide for details and current limitations.

## Documentation

- [Installation and user guide](docs/user-guide.md)
- [Keyboard capability audit](docs/keyboard-capabilities.md)
- [Third-party notices](docs/THIRD_PARTY_NOTICES.md)

## Build and test

On a Mac with Xcode and XcodeGen, generate the project and run the iOS simulator tests:

```sh
xcodegen generate
xcodebuild -project DaydreamHub.xcodeproj -scheme DaydreamHub \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  CODE_SIGNING_ALLOWED=NO test
```

See the [installation and user guide](docs/user-guide.md) for Windows/SideStore setup, device installation, and feature instructions.
