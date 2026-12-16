import Combine
import Foundation

public enum NotchTab: String, CaseIterable, Codable, Identifiable, Sendable {
    case overview
    case system
    case aiUsage
    case shelf
    case media
    case calendar
    case clipboard
    case terminal
    case timer

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .overview: return "Home"
        case .system: return "System"
        case .aiUsage: return "AI Usage"
        case .shelf: return "Shelf"
        case .media: return "Media"
        case .calendar: return "Calendar"
        case .clipboard: return "Clipboard"
        case .terminal: return "Terminal"
        case .timer: return "Timer"
        }
    }

    public var summaryDescription: String {
        switch self {
        case .overview: return "Unified bento dashboard of key cards"
        case .system: return "CPU, memory, network, disk, and power"
        case .aiUsage: return "Local Claude, Orca, Codex, and Gemini usage"
        case .shelf: return "Drag-and-drop file shelf with AirDrop"
        case .media: return "Multi-source music, synced lyrics, and audio mixer"
        case .calendar: return "Month grid and upcoming macOS Calendar events"
        case .clipboard: return "Searchable clipboard history with keyboard nav"
        case .terminal: return "Embedded interactive zsh shell"
        case .timer: return "Focus timer, Clock sync, Keep Awake, Clean modes"
        }
    }

    public var symbolName: String {
        switch self {
        case .overview: return "house.fill"
        case .system: return "cpu"
        case .aiUsage: return "brain.head.profile"
        case .shelf: return "tray.and.arrow.down.fill"
        case .media: return "music.note"
        case .calendar: return "calendar"
        case .clipboard: return "doc.on.clipboard"
        case .terminal: return "terminal.fill"
        case .timer: return "timer"
        }
    }
}

public enum NotchWingMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case smart
    case telemetry
    case aiFocus
    case minimal

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .smart: return "Smart Auto"
        case .telemetry: return "System Telemetry"
        case .aiFocus: return "AI Usage"
        case .minimal: return "Minimal"
        }
    }

    public var subtitle: String {
        switch self {
        case .smart: return "Adapts between music, timer, battery, weather, and live stats"
        case .telemetry: return "CPU, memory, battery, network rates, and free disk in wings"
        case .aiFocus: return "Active AI provider, today total, 5h window, and reset countdown"
        case .minimal: return "Quiet status dot unless media or timer runs"
        }
    }
}

public enum NotchCollapsedWingSize: String, CaseIterable, Codable, Identifiable, Sendable {
    case compact
    case balanced
    case extended

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .compact: return "Compact"
        case .balanced: return "Wide"
        case .extended: return "Extra Wide"
        }
    }

    public var extraPerWing: CGFloat {
        switch self {
        case .compact: return 0
        case .balanced: return 46
        case .extended: return 82
        }
    }
}

public enum NotchInteractionMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case hoverAndClick
    case clickOnly

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .hoverAndClick: return "Hover + Click"
        case .clickOnly: return "Click Only"
        }
    }
}

public enum LockScreenStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case lock = "Lock Icon"
    case fingerprint = "Touch ID Pulse"

    public var id: String { rawValue }
}

@MainActor
public final class TnotchSettings: ObservableObject {
    private let defaults: UserDefaults

    @Published public var interactionMode: NotchInteractionMode {
        didSet { defaults.set(interactionMode.rawValue, forKey: Keys.interactionMode) }
    }
    @Published public var hoverOpenDelay: Double {
        didSet { defaults.set(hoverOpenDelay, forKey: Keys.hoverOpenDelay) }
    }
    @Published public var hoverCloseDelay: Double {
        didSet { defaults.set(hoverCloseDelay, forKey: Keys.hoverCloseDelay) }
    }
    @Published public var layoutStyle: NotchLayoutStyle {
        didSet { defaults.set(layoutStyle.rawValue, forKey: Keys.layoutStyle) }
    }
    @Published public var wingMode: NotchWingMode {
        didSet { defaults.set(wingMode.rawValue, forKey: Keys.wingMode) }
    }
    @Published public var collapsedWingSize: NotchCollapsedWingSize {
        didSet { defaults.set(collapsedWingSize.rawValue, forKey: Keys.collapsedWingSize) }
    }
    @Published public var externalIslandTopMargin: Double {
        didSet { defaults.set(externalIslandTopMargin, forKey: Keys.externalIslandTopMargin) }
    }
    @Published public var animationSpeed: Double {
        didSet { defaults.set(animationSpeed, forKey: Keys.animationSpeed) }
    }
    @Published public var selectedDisplayID: UInt32? {
        didSet {
            if let id = selectedDisplayID {
                defaults.set(Int(id), forKey: Keys.selectedDisplayID)
            } else {
                defaults.removeObject(forKey: Keys.selectedDisplayID)
            }
        }
    }
    @Published public var showMenuBarExtra: Bool {
        didSet { defaults.set(showMenuBarExtra, forKey: Keys.showMenuBarExtra) }
    }
    @Published public var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding) }
    }
    @Published public var aiFiveHourTokenBudget: Int {
        didSet { defaults.set(aiFiveHourTokenBudget, forKey: Keys.aiFiveHourTokenBudget) }
    }
    @Published public var enabledTabs: [NotchTab] {
        didSet { defaults.set(enabledTabs.map(\.rawValue), forKey: Keys.enabledTabs) }
    }
    @Published public var defaultOpenTab: NotchTab? {
        didSet {
            if let tab = defaultOpenTab {
                defaults.set(tab.rawValue, forKey: Keys.defaultOpenTab)
            } else {
                defaults.removeObject(forKey: Keys.defaultOpenTab)
            }
        }
    }
    @Published public var showCalendarInOverview: Bool {
        didSet { defaults.set(showCalendarInOverview, forKey: Keys.showCalendarInOverview) }
    }
    @Published public var enableSystemHUDs: Bool {
        didSet { defaults.set(enableSystemHUDs, forKey: Keys.enableSystemHUDs) }
    }
    @Published public var enableBluetoothHUD: Bool {
        didSet { defaults.set(enableBluetoothHUD, forKey: Keys.enableBluetoothHUD) }
    }
    @Published public var enableLyrics: Bool {
        didSet { defaults.set(enableLyrics, forKey: Keys.enableLyrics) }
    }
    @Published public var pinLyricsUnderNotch: Bool {
        didSet { defaults.set(pinLyricsUnderNotch, forKey: Keys.pinLyricsUnderNotch) }
    }
    @Published public var allowNetEaseLyricsFallback: Bool {
        didSet { defaults.set(allowNetEaseLyricsFallback, forKey: Keys.allowNetEaseLyricsFallback) }
    }
    @Published public var mediaSourcePreference: MediaSourcePreference {
        didSet { defaults.set(mediaSourcePreference.rawValue, forKey: Keys.mediaSourcePreference) }
    }
    @Published public var ciderAPIToken: String {
        didSet { defaults.set(ciderAPIToken, forKey: Keys.ciderAPIToken) }
    }
    @Published public var enableLockScreenPlayer: Bool {
        didSet { defaults.set(enableLockScreenPlayer, forKey: Keys.enableLockScreenPlayer) }
    }
    @Published public var hideLockScreenOnScreensaver: Bool {
        didSet { defaults.set(hideLockScreenOnScreensaver, forKey: Keys.hideLockScreenOnScreensaver) }
    }
    @Published public var lockScreenStyle: LockScreenStyle {
        didSet { defaults.set(lockScreenStyle.rawValue, forKey: Keys.lockScreenStyle) }
    }
    @Published public var weatherCity: String {
        didSet { defaults.set(weatherCity, forKey: Keys.weatherCity) }
    }
    @Published public var useFahrenheit: Bool {
        didSet { defaults.set(useFahrenheit, forKey: Keys.useFahrenheit) }
    }
    @Published public var enableLocalRPC: Bool {
        didSet { defaults.set(enableLocalRPC, forKey: Keys.enableLocalRPC) }
    }

    private enum Keys {
        static let interactionMode = "tnotch.interactionMode"
        static let hoverOpenDelay = "tnotch.hoverOpenDelay"
        static let hoverCloseDelay = "tnotch.hoverCloseDelay"
        static let layoutStyle = "tnotch.layoutStyle"
        static let wingMode = "tnotch.wingMode"
        static let collapsedWingSize = "tnotch.collapsedWingSize"
        static let externalIslandTopMargin = "tnotch.externalIslandTopMargin"
        static let animationSpeed = "tnotch.animationSpeed"
        static let selectedDisplayID = "tnotch.selectedDisplayID"
        static let showMenuBarExtra = "tnotch.showMenuBarExtra"
        static let hasCompletedOnboarding = "tnotch.hasCompletedOnboarding"
        static let aiFiveHourTokenBudget = "tnotch.aiFiveHourTokenBudget"
        static let enabledTabs = "tnotch.enabledTabs"
        static let defaultOpenTab = "tnotch.defaultOpenTab"
        static let showCalendarInOverview = "tnotch.showCalendarInOverview"
        static let enableSystemHUDs = "tnotch.enableSystemHUDs"
        static let enableBluetoothHUD = "tnotch.enableBluetoothHUD"
        static let enableLyrics = "tnotch.enableLyrics"
        static let pinLyricsUnderNotch = "tnotch.pinLyricsUnderNotch"
        static let allowNetEaseLyricsFallback = "tnotch.allowNetEaseLyricsFallback"
        static let mediaSourcePreference = "tnotch.mediaSourcePreference"
        static let ciderAPIToken = "tnotch.ciderAPIToken"
        static let enableLockScreenPlayer = "tnotch.enableLockScreenPlayer"
        static let hideLockScreenOnScreensaver = "tnotch.hideLockScreenOnScreensaver"
        static let lockScreenStyle = "tnotch.lockScreenStyle"
        static let weatherCity = "tnotch.weatherCity"
        static let useFahrenheit = "tnotch.useFahrenheit"
        static let enableLocalRPC = "tnotch.enableLocalRPC"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.interactionMode = defaults.string(forKey: Keys.interactionMode)
            .flatMap(NotchInteractionMode.init(rawValue:)) ?? .hoverAndClick

        let openDelay = defaults.object(forKey: Keys.hoverOpenDelay) as? Double ?? 0.14
        self.hoverOpenDelay = max(0.05, min(0.6, openDelay))

        let closeDelay = defaults.object(forKey: Keys.hoverCloseDelay) as? Double ?? 0.28
        self.hoverCloseDelay = max(0.10, min(1.0, closeDelay))

        self.layoutStyle = defaults.string(forKey: Keys.layoutStyle)
            .flatMap(NotchLayoutStyle.init(rawValue:)) ?? .standard

        self.wingMode = defaults.string(forKey: Keys.wingMode)
            .flatMap(NotchWingMode.init(rawValue:)) ?? .smart

        self.collapsedWingSize = defaults.string(forKey: Keys.collapsedWingSize)
            .flatMap(NotchCollapsedWingSize.init(rawValue:)) ?? .balanced

        let margin = defaults.object(forKey: Keys.externalIslandTopMargin) as? Double ?? 6.0
        self.externalIslandTopMargin = max(0, min(12, margin))

        let speed = defaults.object(forKey: Keys.animationSpeed) as? Double ?? 1.0
        self.animationSpeed = max(0.6, min(2.0, speed))

        if let storedDisplay = defaults.object(forKey: Keys.selectedDisplayID) as? Int, storedDisplay > 0 {
            self.selectedDisplayID = UInt32(storedDisplay)
        } else {
            self.selectedDisplayID = nil
        }

        self.showMenuBarExtra = defaults.object(forKey: Keys.showMenuBarExtra) as? Bool ?? true
        self.hasCompletedOnboarding = defaults.bool(forKey: Keys.hasCompletedOnboarding)

        let budget = defaults.object(forKey: Keys.aiFiveHourTokenBudget) as? Int ?? 5_000_000
        self.aiFiveHourTokenBudget = max(100_000, budget)

        if let storedRaw = defaults.stringArray(forKey: Keys.enabledTabs) {
            let parsed = storedRaw.compactMap(NotchTab.init(rawValue:))
            self.enabledTabs = parsed.isEmpty ? NotchTab.allCases : parsed
        } else {
            self.enabledTabs = NotchTab.allCases
        }

        self.defaultOpenTab = defaults.string(forKey: Keys.defaultOpenTab).flatMap(NotchTab.init(rawValue:))
        self.showCalendarInOverview = defaults.object(forKey: Keys.showCalendarInOverview) as? Bool ?? true
        self.enableSystemHUDs = defaults.object(forKey: Keys.enableSystemHUDs) as? Bool ?? true
        self.enableBluetoothHUD = defaults.object(forKey: Keys.enableBluetoothHUD) as? Bool ?? true
        self.enableLyrics = defaults.object(forKey: Keys.enableLyrics) as? Bool ?? true
        self.pinLyricsUnderNotch = defaults.bool(forKey: Keys.pinLyricsUnderNotch)
        self.allowNetEaseLyricsFallback = defaults.object(forKey: Keys.allowNetEaseLyricsFallback) as? Bool ?? true
        self.mediaSourcePreference = defaults.string(forKey: Keys.mediaSourcePreference)
            .flatMap(MediaSourcePreference.init(rawValue:)) ?? .auto
        self.ciderAPIToken = defaults.string(forKey: Keys.ciderAPIToken) ?? ""
        self.enableLockScreenPlayer = defaults.bool(forKey: Keys.enableLockScreenPlayer)
        self.hideLockScreenOnScreensaver = defaults.bool(forKey: Keys.hideLockScreenOnScreensaver)
        self.lockScreenStyle = defaults.string(forKey: Keys.lockScreenStyle)
            .flatMap(LockScreenStyle.init(rawValue:)) ?? .lock
        self.weatherCity = defaults.string(forKey: Keys.weatherCity) ?? "Cupertino"
        self.useFahrenheit = defaults.bool(forKey: Keys.useFahrenheit)
        self.enableLocalRPC = defaults.bool(forKey: Keys.enableLocalRPC)
    }

    public func isTabEnabled(_ tab: NotchTab) -> Bool {
        enabledTabs.contains(tab)
    }

    public func setTab(_ tab: NotchTab, enabled: Bool) {
        if enabled {
            if !enabledTabs.contains(tab) {
                enabledTabs.append(tab)
            }
        } else {
            guard enabledTabs.count > 1 else { return }
            enabledTabs.removeAll { $0 == tab }
            if defaultOpenTab == tab {
                defaultOpenTab = nil
            }
        }
    }

    public func moveTab(_ tab: NotchTab, offset: Int) {
        guard let index = enabledTabs.firstIndex(of: tab) else { return }
        let target = index + offset
        guard target >= 0, target < enabledTabs.count else { return }
        enabledTabs.swapAt(index, target)
    }

    public func resetModulesToDefault() {
        enabledTabs = NotchTab.allCases
        defaultOpenTab = nil
        showCalendarInOverview = true
    }
}
