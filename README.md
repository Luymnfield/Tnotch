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
- **Now Playing Media Controls**
  - Live track metadata, album art, 120Hz equalizer indicator, and Play/Pause/Previous/Next controls for Apple Music and Spotify when running.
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
