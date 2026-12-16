import Carbon
import Foundation

public enum TnotchHotkeyAction: String, CaseIterable, Codable, Identifiable, Sendable {
    case toggleNotch = "Toggle Notch"
    case clipboardAtPointer = "Clipboard at Pointer"
    case colorPicker = "Color Picker"
    case screenAssistant = "Screen Assistant"
    case terminalPopOut = "Terminal Floating Window"
    case cleanScreen = "Clean Screen"

    public var id: String { rawValue }
}

public struct HotkeyBinding: Codable, Equatable, Sendable {
    public var keyCode: UInt32
    public var modifiers: UInt32
    public var enabled: Bool

    public init(keyCode: UInt32, modifiers: UInt32, enabled: Bool = true) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.enabled = enabled
    }

    public var displayString: String {
        guard enabled else { return "Disabled" }
        var prefix = ""
        if modifiers & UInt32(controlKey) != 0 { prefix += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { prefix += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { prefix += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { prefix += "⌘" }
        return prefix + Self.keyLabel(for: keyCode)
    }

    public static func defaultBindings() -> [TnotchHotkeyAction: HotkeyBinding] {
        let cmdShift = UInt32(cmdKey | shiftKey)
        let optShift = UInt32(optionKey | shiftKey)
        return [
            .toggleNotch: HotkeyBinding(keyCode: UInt32(kVK_Space), modifiers: optShift, enabled: true),
            .clipboardAtPointer: HotkeyBinding(keyCode: UInt32(kVK_ANSI_V), modifiers: cmdShift, enabled: true),
            .colorPicker: HotkeyBinding(keyCode: UInt32(kVK_ANSI_C), modifiers: optShift, enabled: true),
            .screenAssistant: HotkeyBinding(keyCode: UInt32(kVK_ANSI_A), modifiers: optShift, enabled: true),
            .terminalPopOut: HotkeyBinding(keyCode: UInt32(kVK_ANSI_T), modifiers: optShift, enabled: true),
            .cleanScreen: HotkeyBinding(keyCode: UInt32(kVK_ANSI_K), modifiers: optShift, enabled: false)
        ]
    }

    private static func keyLabel(for keyCode: UInt32) -> String {
        switch Int(keyCode) {
        case kVK_Space: return "Space"
        case kVK_ANSI_A: return "A"
        case kVK_ANSI_C: return "C"
        case kVK_ANSI_K: return "K"
        case kVK_ANSI_T: return "T"
        case kVK_ANSI_V: return "V"
        case kVK_ANSI_N: return "N"
        case kVK_ANSI_P: return "P"
        default: return "Key(\(keyCode))"
        }
    }
}

/// Carbon global hotkey registrar (works without Accessibility permission prompts).
@MainActor
public final class GlobalHotkeyManager {
    private var hotKeyRefs: [UInt32: EventHotKeyRef] = [:]
    private var eventHandlerRef: EventHandlerRef?
    private var actionByID: [UInt32: TnotchHotkeyAction] = [:]
    private var onTrigger: ((TnotchHotkeyAction) -> Void)?

    private static weak var activeInstance: GlobalHotkeyManager?

    public init() {}

    public func register(bindings: [TnotchHotkeyAction: HotkeyBinding], handler: @escaping (TnotchHotkeyAction) -> Void) {
        unregisterAll()
        onTrigger = handler
        Self.activeInstance = self

        var eventSpec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var hkID = EventHotKeyID()
            let err = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hkID
            )
            if err == noErr {
                Task { @MainActor in
                    GlobalHotkeyManager.activeInstance?.handleEventID(hkID.id)
                }
            }
            return noErr
        }, 1, &eventSpec, nil, &eventHandlerRef)

        for (index, action) in TnotchHotkeyAction.allCases.enumerated() {
            guard let binding = bindings[action], binding.enabled else { continue }
            let numericID = UInt32(index + 1)
            actionByID[numericID] = action
            let hkID = EventHotKeyID(signature: OSType(0x544E5443), id: numericID) // 'TNTC'
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(
                binding.keyCode,
                binding.modifiers,
                hkID,
                GetApplicationEventTarget(),
                0,
                &ref
            )
            if status == noErr, let ref {
                hotKeyRefs[numericID] = ref
            }
        }
    }

    public func unregisterAll() {
        for (_, ref) in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        actionByID.removeAll()
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
    }

    private func handleEventID(_ id: UInt32) {
        guard let action = actionByID[id] else { return }
        onTrigger?(action)
    }
}
