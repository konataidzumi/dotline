# DOTLINE

Minimalist idle game about a conveyor: black screen, dot grid, dot-matrix numbers, one red accent.
Native iOS app (SwiftUI), built in the cloud by GitHub Actions and installed with TrollStore.

## Install

Open in Safari on the iPhone:

```
apple-magnifier://install?url=https://github.com/konataidzumi/dotline/releases/download/latest/Dotline.ipa
```

or download [Dotline.ipa](https://github.com/konataidzumi/dotline/releases/download/latest/Dotline.ipa) and share it to TrollStore.
Every push to `main` rebuilds the IPA; installing over the old version keeps the progress.

## Game

- Dots travel along a serpentine belt, pass up to 8 stations (each ×2 when built, +0.5 per level) and are sold at the end.
- Upgrades per line: belt speed (throughput cap), flow (items per second), value.
- Up to 4 lines running in parallel; swipe the belt to switch.
- Red dots are worth more; tap them to cash in early. Taps and red dots charge TURBO.
- Prestige for chips: +10% income each, forever, and a chip shop with automation, offline upgrades and more.
- 30+ tasks, each +5% income. Offline earnings up to 8–24 h.

## Build locally (macOS)

```
brew install xcodegen
xcodegen generate
open Dotline.xcodeproj
```
