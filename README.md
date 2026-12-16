# Tnotch

A standalone, 100% original native macOS Dynamic Island & notch utility built in Swift 5.9+ / SwiftUI / AppKit (Apache-2.0).

## Features

- **Exact Notch Geometry & Non-Activating `NSPanel`**
  - Aligns directly with the hardware notch using `NSScreen.auxiliaryTopLeftArea` and `NSScreen.auxiliaryTopRightArea`, with a centered floating Dynamic Island pill fallback on external / non-notched displays.
  - Pitch-black (`#000000`) continuous top-flush silhouette with outward concave top ears, anti-flicker hover debounce, click toggle, and instant file drag-over wake.
- **Configurable Collapsed Wings**
  - Standard and Minimalistic layouts with Smart Auto, System Telemetry, AI Usage, or Minimal wing modes.
  - Strictly respects the physical camera housing width so digits and icons never overlap the camera.
- **System Live Monitor**
  - Native `host_statistics64` CPU & Memory pressure/usage, `getifaddrs` network upload/download rates, `FileManager` disk capacity, and `IOKit` battery percentage & wattage with `.monospacedDigit()` typography and live sparklines.
- **AI Model Usage**
  - Reads local logs from Claude Code (`~/.claude/projects/**/*.jsonl`), Codex (`~/.codex/sessions/**/*.jsonl`), Orca / Antigravity (`transcript.jsonl`), and Gemini CLI to show today's tokens, 5-hour rolling window progress, and reset countdown.
- **File Drop Shelf**
  - Drag files onto the notch to stage them temporarily; drag back out to any app, reveal in Finder, copy path(s), or clear.
- **Now Playing Media, Synced Lyrics & Per-App Volume Mixer**
  - Supports Apple Music, Spotify, NetEase Cloud Music, QQ Music, TIDAL, YouTube Music, and Cider.
  - Word-by-word / line-by-line synced lyrics (embedded track lyrics, 50 MB local cache, LRCLIB, and NetEase Cloud Music fallback) with optional pinned line under the closed notch.
  - Per-app audio output mixer using CoreAudio process discovery.
- **System & Bluetooth HUDs**
  - Event-driven inline HUDs for Volume/Mute, Display Brightness, Wi-Fi / Personal Hotspot / Offline status, Charging wattage, Screen Recording live indicator, and Bluetooth / AirPods battery popups.
- **Clipboard History**
  - Searchable clipboard manager with `↑`/`↓` keyboard navigation, sensitive pasteboard filtering, and **Open at Pointer** floating popover.
- **File Drop Shelf & AirDrop**
  - Drag onto the notch to stage files, drag back out to any app, reveal in Finder, copy path(s), or send directly via **AirDrop**.
- **Lock Screen Player & Weather**
  - Optional Lock / Ambient screen player with large artwork, volume slider, synced lyrics column, Touch ID / Lock badge, and Open-Meteo temperature range gauge.
- **Focus Timer, Clock.app Sync, Keep Awake & Clean Modes**
  - Built-in countdown presets, automatic macOS **Clock.app** timer mirroring, native `IOPMAssertion` Keep Awake, Clean Screen wipe overlay, and Clean Keyboard Lock.
- **Local JSON-RPC Server & Update Checker**
  - Optional `127.0.0.1:49210` JSON-RPC 2.0 endpoint for external Live Activities and HUDs, plus in-app update checking.
- **Embedded Interactive Terminal**
  - Native PTY-backed `zsh` console inside the notch with ANSI color rendering, command history (`↑`/`↓`), quick command chips (`git status`, `pwd`, `^C`), copy, and clear.
- **Calendar & Schedule**
  - Compact month calendar grid with event markers and daily agenda powered by EventKit (`CalendarService`).
- **Customizable Notch Modules**
  - Enable, disable, reorder notch window tabs, and set your default open tab directly in **Settings › Modules**.
- **Focus Timer, Keep Awake & Clean Screen**
  - Built-in countdown timer presets (`5m`, `15m`, `25m`, `45m`) with collapsed-wing countdown, native `IOPMAssertion` Keep Awake, and Clean Screen wipe overlay.
- **Calm Native Settings & Welcome Guide**
  - System Settings-style sidebar preferences (`General`, `Appearance`, `Modules`, `About`) and a concise onboarding flow.

## Build & Run

```sh
# Run unit tests
swift test

# Build release app bundle (build/Tnotch.app)
./build_app.sh

# Launch Tnotch
open "build/Tnotch.app"

# Render offscreen @2x UI snapshots for visual inspection
swift run Tnotch --demo ./demo-output
```

## License

Apache-2.0. See [LICENSE](LICENSE).
