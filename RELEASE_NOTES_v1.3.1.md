# Tnotch v1.3.1

This patch release includes the Spotify playback bug fixes merged to `main` in PR #2 alongside the existing native macOS notch utility features:

- Fixed Spotify AppleScript playback detection by removing the unsupported `starred of current track` query that caused AppleEvent `-10000`/`-10006` errors.
- Added Spotify album artwork fetching and caching via `artwork url of current track`.
- Preferred an actively playing player over a paused one in Automatic source selection.
- Added Automation permission denial (`-1743`) detection with window-title playback fallback, media-key controls, and an "Automation Settings" prompt in the expanded media panel.

## Install

Download `Tnotch-v1.3.1-macos.zip`, extract it, and move `Tnotch.app` to Applications. Tnotch requires macOS 14 or later.
