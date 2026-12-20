# Tnotch

A standalone, 100% original clean-room native macOS Dynamic Island & notch utility built in Swift 5.9+ / SwiftUI / AppKit (Apache-2.0).

Home page: [toolula.com](https://toolula.com/) · GitHub: [Luymnfield/Tnotch](https://github.com/Luymnfield/Tnotch)

## Features

- **Hardware-Matched Display P3 Black & Zero-Undershoot Animation**
  - Reads exact hardware notch dimensions from `NSScreen.auxiliaryTopLeftArea` and `auxiliaryTopRightArea`, with a centered floating pill fallback on non-notched / external displays.
  - Pure Display P3 `(0, 0, 0)` silhouette that blends invisibly into the MacBook hardware notch, with critically damped collapse physics and animated size clamping so collapsing never undershoots below the physical notch.
  - Configurable collapsed wing width (`Compact`, `Wide`, `Extra Wide`) showing live media, telemetry, battery, AI usage, weather, upcoming meetings, and privacy camera/mic dots.
- **System Live Monitor & Privacy / Downloads**
  - Native `host_processor_info` per-core CPU load bars, thermal/frequency readouts, memory pressure, `getifaddrs` network speed, `FileManager` disk capacity, and `IOKit` battery/wattage telemetry.
  - CoreMediaIO / CoreAudio camera & microphone privacy indicators and live browser download monitoring (Safari, Chrome, Firefox, Opera, FDM).
- **AI Usage, Cloud Quotas & Screen Assistant**
  - Parses local logs from Claude Code (`~/.claude`), Codex (`~/.codex`), Orca / Antigravity, and Gemini CLI with cache-aware USD cost estimation and subscription plan badge.
  - Optional Keychain-backed online quota cards for GitHub Copilot (including Enterprise), OpenRouter, DeepSeek, and New API.
  - Interactive **Screen Assistant** (area/screen capture + OpenAI-compatible Q&A).
- **Tools: Color Picker, Webcam Mirror, Extensions & Notes**
  - Native `NSColorSampler` screen color picker with HEX / RGB / HSL / SwiftUI copy history.
  - Live horizontal-mirrored Webcam preview, Apple Notes sync, and JSON-RPC (`127.0.0.1:49210`) / disk extension widget hosting.
- **File Drop Shelf, LocalSend, AirDrop & Converter**
  - Drag files onto the notch to stage them, marquee-select, hover `×` remove, convert images/audio/video/text non-destructively (`Convert To`), drag out as copy or move, and send via **AirDrop** or **LocalSend**.
- **Media Player, Synced Lyrics, AirPlay & Per-App Volume Mixer**
  - Supports Apple Music, Spotify, Cider, NetEase Cloud Music, QQ Music, TIDAL, YouTube Music, and Amazon Music.
  - Embedded track lyrics (`AVURLAsset`), 50 MB lyrics cache, LRCLIB & NetEase word/line-synced lyrics, CoreAudio per-app mixer, AirPlay output switching, floating mini media pill, and full-screen artwork backdrop.
- **Calendar, Reminders, Clipboard, Floating Terminal & Utilities**
  - 3-Day / Week / Month calendar views, EventKit Reminders check-off, double-click to Apple Calendar / Fantastical / Notion Calendar.
  - Searchable Clipboard history with drag-out, Open at Pointer, memory-only mode, and optional Maccy handoff.
  - Embedded PTY `zsh` console with floating pop-out window, Focus timer + macOS Clock.app mirroring, Keep Awake, Clean Screen, Clean Keyboard, System/Bluetooth/CapsLock/DND HUDs, Lock Screen player & weather, Carbon global shortcuts, 5-language localization, and secret-free JSON settings import/export.

## Install

1. Download `Tnotch-<version>-macos.zip` from [Releases](../../releases/latest).
2. Extract it in Finder and drag Tnotch.app into Applications.
3. Open Tnotch. It is ad-hoc signed rather than notarized with an Apple Developer ID, so macOS blocks it the first time.
4. Go to **System Settings › Privacy & Security**, scroll down and click **Open Anyway** next to Tnotch. On macOS 14 you can also Control-click Tnotch.app in Applications and choose **Open**.

If macOS says the app is "damaged", run this once in Terminal:

```
xattr -dr com.apple.quarantine "/Applications/Tnotch.app"
```

## Build & Run

```sh
# Run unit tests
swift test

# Build & ad-hoc sign release app bundle (build/Tnotch.app)
./build_app.sh

# Launch Tnotch
open "build/Tnotch.app"

# Render offscreen @2x UI snapshots for visual inspection
./build/Tnotch.app/Contents/MacOS/Tnotch --demo ./demo-output
```

## License

Apache-2.0. See [LICENSE](LICENSE).
