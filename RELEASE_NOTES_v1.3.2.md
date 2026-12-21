# Tnotch v1.3.2

This patch release fixes copy and paste in Tnotch text fields:

- Fixed ⌘V / ⌘C / ⌘X / ⌘A / ⌘Z doing nothing in the Quick Terminal and other text fields. Tnotch runs as a menu-bar app without a main menu, so standard edit shortcuts were never routed; a hidden Edit menu and a notch-panel fallback now handle them.
- Added a **Paste** button to the terminal toolbar that inserts clipboard text into the command line without running it.

## Install

Download `Tnotch-v1.3.2-macos.zip`, extract it, and move `Tnotch.app` to Applications. Tnotch requires macOS 14 or later.
