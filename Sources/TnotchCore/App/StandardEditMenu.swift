import AppKit

/// Tnotch runs as an accessory (menu-bar-only) app, so it has no visible main menu.
/// AppKit routes ⌘X/⌘C/⌘V/⌘A/⌘Z to text fields through the main menu's Edit items,
/// so without one, copy/paste silently does nothing in every text field.
@MainActor
public enum StandardEditMenu {
    /// Installs a hidden main menu with a standard Edit menu so key equivalents work app-wide.
    public static func install() {
        let mainMenu = NSApp.mainMenu ?? NSMenu()

        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        let editItem = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)
        NSApp.mainMenu = mainMenu
    }

    /// Fallback for non-activating panels: forwards standard edit shortcuts to the first responder.
    /// Returns true when the event was handled.
    static func handle(_ event: NSEvent, in window: NSWindow) -> Bool {
        guard event.type == .keyDown else { return false }
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard let key = event.charactersIgnoringModifiers?.lowercased() else { return false }

        let action: Selector?
        switch (mods, key) {
        case ([.command], "x"): action = #selector(NSText.cut(_:))
        case ([.command], "c"): action = #selector(NSText.copy(_:))
        case ([.command], "v"): action = #selector(NSText.paste(_:))
        case ([.command], "a"): action = #selector(NSText.selectAll(_:))
        case ([.command], "z"): action = Selector(("undo:"))
        case ([.command, .shift], "z"): action = Selector(("redo:"))
        default: action = nil
        }
        guard let action else { return false }
        return NSApp.sendAction(action, to: nil, from: window)
    }
}
