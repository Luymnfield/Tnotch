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
    case tools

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
        case .tools: return "Tools"
        }
    }

    public var localizationKey: String {
        "tab.\(rawValue)"
    }

    public var summaryDescription: String {
        switch self {
        case .overview: return "Unified bento dashboard of key cards"
        case .system: return "CPU per-core, thermal, memory, network, disk, and power"
        case .aiUsage: return "Local logs & Cloud quotas (Copilot, OpenRouter, DeepSeek)"
        case .shelf: return "Drag-and-drop shelf with LocalSend, AirDrop & Convert"
        case .media: return "Multi-source music, AirPlay, synced lyrics & audio mixer"
        case .calendar: return "3-Day / Week / Month views, Events, Reminders & Notes"
        case .clipboard: return "Searchable clipboard with drag-out & Maccy handoff"
        case .terminal: return "Embedded interactive zsh shell with floating pop-out"
        case .timer: return "Focus timer, Clock sync, Keep Awake, Clean modes"
        case .tools: return "Screen AI Assistant, Color Picker, Webcam Mirror & Extensions"
        }
    }

    public var symbolName: String {
        switch self {
        case .overview: return "house.fill"
        case .system: return "cpu"
        case .aiUsage: return "sparkles"
        case .shelf: return "tray.and.arrow.down.fill"
        case .media: return "music.note"
        case .calendar: return "calendar"
        case .clipboard: return "doc.on.clipboard"
        case .terminal: return "terminal.fill"
        case .timer: return "timer"
        case .tools: return "square.grid.2x2.fill"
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

public enum BatteryDisplaySide: String, CaseIterable, Codable, Identifiable, Sendable {
    case left
    case right

    public var id: String { rawValue }
    public var title: String { self == .left ? "Left" : "Right" }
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

public enum TabNavigationStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case topBar
    case leadingRail

    public var id: String { rawValue }
    public var title: String { self == .topBar ? "Top Bar" : "Side Rail" }
}

public enum LockScreenStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case lock = "Lock Icon"
    case fingerprint = "Touch ID Pulse"
    case both = "Lock + Touch ID"

    public var id: String { rawValue }
}

@MainActor
public final class TnotchSettings: ObservableObject {
    private let defaults: UserDefaults

    @Published public var interactionMode: NotchInteractionMode {
        didSet { defaults.set(interactionMode.rawValue, forKey: Keys.interactionMode) }
    }
    @Published public var tabNavigationStyle: TabNavigationStyle {
        didSet { defaults.set(tabNavigationStyle.rawValue, forKey: Keys.tabNavigationStyle) }
    }
    @Published public var hoverSwitchesTabs: Bool {
        didSet { defaults.set(hoverSwitchesTabs, forKey: Keys.hoverSwitchesTabs) }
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
    @Published public var batteryDisplaySide: BatteryDisplaySide {
        didSet { defaults.set(batteryDisplaySide.rawValue, forKey: Keys.batteryDisplaySide) }
    }
    @Published public var showBatteryWhenCollapsed: Bool {
        didSet { defaults.set(showBatteryWhenCollapsed, forKey: Keys.showBatteryWhenCollapsed) }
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
    @Published public var osdStyle: NotchOSDStyle {
        didSet { defaults.set(osdStyle.rawValue, forKey: Keys.osdStyle) }
    }
    @Published public var enableSoundFeedback: Bool {
        didSet { defaults.set(enableSoundFeedback, forKey: Keys.enableSoundFeedback) }
    }
    @Published public var enablePrivacyIndicators: Bool {
        didSet { defaults.set(enablePrivacyIndicators, forKey: Keys.enablePrivacyIndicators) }
    }
    @Published public var enableDownloadActivity: Bool {
        didSet { defaults.set(enableDownloadActivity, forKey: Keys.enableDownloadActivity) }
    }
    @Published public var fullscreenHidePolicy: FullscreenHidePolicy {
        didSet { defaults.set(fullscreenHidePolicy.rawValue, forKey: Keys.fullscreenHidePolicy) }
    }
    @Published public var enableFloatingMediaControls: Bool {
        didSet { defaults.set(enableFloatingMediaControls, forKey: Keys.enableFloatingMediaControls) }
    }
    @Published public var calendarViewMode: CalendarViewMode {
        didSet { defaults.set(calendarViewMode.rawValue, forKey: Keys.calendarViewMode) }
    }
    @Published public var showCalendarDatePicker: Bool {
        didSet { defaults.set(showCalendarDatePicker, forKey: Keys.showCalendarDatePicker) }
    }
    @Published public var hideCalendarWhenMusicPlays: Bool {
        didSet { defaults.set(hideCalendarWhenMusicPlays, forKey: Keys.hideCalendarWhenMusicPlays) }
    }
    @Published public var calendarExternalApp: CalendarExternalApp {
        didSet { defaults.set(calendarExternalApp.rawValue, forKey: Keys.calendarExternalApp) }
    }
    @Published public var lockScreenDarkAppearance: Bool {
        didSet { defaults.set(lockScreenDarkAppearance, forKey: Keys.lockScreenDarkAppearance) }
    }
    @Published public var lockScreenColoredGauges: Bool {
        didSet { defaults.set(lockScreenColoredGauges, forKey: Keys.lockScreenColoredGauges) }
    }
    @Published public var appLanguage: TnotchLanguage {
        didSet { defaults.set(appLanguage.rawValue, forKey: Keys.appLanguage) }
    }
    @Published public var aiShowRemainingQuota: Bool {
        didSet { defaults.set(aiShowRemainingQuota, forKey: Keys.aiShowRemainingQuota) }
    }
    @Published public var enableCopilotQuota: Bool {
        didSet { defaults.set(enableCopilotQuota, forKey: Keys.enableCopilotQuota) }
    }
    @Published public var copilotEnterpriseHost: String {
        didSet { defaults.set(copilotEnterpriseHost, forKey: Keys.copilotEnterpriseHost) }
    }
    @Published public var enableOpenRouterQuota: Bool {
        didSet { defaults.set(enableOpenRouterQuota, forKey: Keys.enableOpenRouterQuota) }
    }
    @Published public var enableDeepSeekQuota: Bool {
        didSet { defaults.set(enableDeepSeekQuota, forKey: Keys.enableDeepSeekQuota) }
    }
    @Published public var newAPIAccounts: [NewAPIAccountConfig] {
        didSet {
            if let data = try? JSONEncoder().encode(newAPIAccounts) {
                defaults.set(data, forKey: Keys.newAPIAccounts)
            }
        }
    }
    @Published public var screenAssistantBaseURL: String {
        didSet { defaults.set(screenAssistantBaseURL, forKey: Keys.screenAssistantBaseURL) }
    }
    @Published public var screenAssistantModel: String {
        didSet { defaults.set(screenAssistantModel, forKey: Keys.screenAssistantModel) }
    }
    @Published public var shelfMoveOnDragOut: Bool {
        didSet { defaults.set(shelfMoveOnDragOut, forKey: Keys.shelfMoveOnDragOut) }
    }
    @Published public var saveClipboardAcrossRestarts: Bool {
        didSet { defaults.set(saveClipboardAcrossRestarts, forKey: Keys.saveClipboardAcrossRestarts) }
    }
    @Published public var useMaccyClipboard: Bool {
        didSet { defaults.set(useMaccyClipboard, forKey: Keys.useMaccyClipboard) }
    }
    @Published public var terminalAutoFocusOnRun: Bool {
        didSet { defaults.set(terminalAutoFocusOnRun, forKey: Keys.terminalAutoFocusOnRun) }
    }
    @Published public var hotkeyBindings: [TnotchHotkeyAction: HotkeyBinding] {
        didSet {
            let encodable = Dictionary(uniqueKeysWithValues: hotkeyBindings.map { ($0.key.rawValue, $0.value) })
            if let data = try? JSONEncoder().encode(encodable) {
                defaults.set(data, forKey: Keys.hotkeyBindings)
            }
        }
    }

    private enum Keys {
        static let interactionMode = "tnotch.interactionMode"
        static let tabNavigationStyle = "tnotch.tabNavigationStyle"
        static let hoverSwitchesTabs = "tnotch.hoverSwitchesTabs"
        static let hoverOpenDelay = "tnotch.hoverOpenDelay"
        static let hoverCloseDelay = "tnotch.hoverCloseDelay"
        static let layoutStyle = "tnotch.layoutStyle"
        static let wingMode = "tnotch.wingMode"
        static let collapsedWingSize = "tnotch.collapsedWingSize"
        static let batteryDisplaySide = "tnotch.batteryDisplaySide"
        static let showBatteryWhenCollapsed = "tnotch.showBatteryWhenCollapsed"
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
        static let osdStyle = "tnotch.osdStyle"
        static let enableSoundFeedback = "tnotch.enableSoundFeedback"
        static let enablePrivacyIndicators = "tnotch.enablePrivacyIndicators"
        static let enableDownloadActivity = "tnotch.enableDownloadActivity"
        static let fullscreenHidePolicy = "tnotch.fullscreenHidePolicy"
        static let enableFloatingMediaControls = "tnotch.enableFloatingMediaControls"
        static let calendarViewMode = "tnotch.calendarViewMode"
        static let showCalendarDatePicker = "tnotch.showCalendarDatePicker"
        static let hideCalendarWhenMusicPlays = "tnotch.hideCalendarWhenMusicPlays"
        static let calendarExternalApp = "tnotch.calendarExternalApp"
        static let lockScreenDarkAppearance = "tnotch.lockScreenDarkAppearance"
        static let lockScreenColoredGauges = "tnotch.lockScreenColoredGauges"
        static let appLanguage = "tnotch.appLanguage"
        static let aiShowRemainingQuota = "tnotch.aiShowRemainingQuota"
        static let enableCopilotQuota = "tnotch.enableCopilotQuota"
        static let copilotEnterpriseHost = "tnotch.copilotEnterpriseHost"
        static let enableOpenRouterQuota = "tnotch.enableOpenRouterQuota"
        static let enableDeepSeekQuota = "tnotch.enableDeepSeekQuota"
        static let newAPIAccounts = "tnotch.newAPIAccounts"
        static let screenAssistantBaseURL = "tnotch.screenAssistantBaseURL"
        static let screenAssistantModel = "tnotch.screenAssistantModel"
        static let shelfMoveOnDragOut = "tnotch.shelfMoveOnDragOut"
        static let saveClipboardAcrossRestarts = "tnotch.saveClipboardAcrossRestarts"
        static let useMaccyClipboard = "tnotch.useMaccyClipboard"
        static let terminalAutoFocusOnRun = "tnotch.terminalAutoFocusOnRun"
        static let hotkeyBindings = "tnotch.hotkeyBindings"
        static let migratedToolsTab = "tnotch.migratedToolsTab"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.interactionMode = defaults.string(forKey: Keys.interactionMode)
            .flatMap(NotchInteractionMode.init(rawValue:)) ?? .hoverAndClick
        self.tabNavigationStyle = defaults.string(forKey: Keys.tabNavigationStyle)
            .flatMap(TabNavigationStyle.init(rawValue:)) ?? .topBar
        self.hoverSwitchesTabs = defaults.bool(forKey: Keys.hoverSwitchesTabs)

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
        self.batteryDisplaySide = defaults.string(forKey: Keys.batteryDisplaySide)
            .flatMap(BatteryDisplaySide.init(rawValue:)) ?? .right
        self.showBatteryWhenCollapsed = defaults.object(forKey: Keys.showBatteryWhenCollapsed) as? Bool ?? true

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
            var parsed = storedRaw.compactMap(NotchTab.init(rawValue:))
            if !parsed.isEmpty && !defaults.bool(forKey: Keys.migratedToolsTab) {
                if !parsed.contains(.tools) { parsed.append(.tools) }
                defaults.set(true, forKey: Keys.migratedToolsTab)
            }
            self.enabledTabs = parsed.isEmpty ? NotchTab.allCases : parsed
        } else {
            defaults.set(true, forKey: Keys.migratedToolsTab)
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

        self.osdStyle = defaults.string(forKey: Keys.osdStyle)
            .flatMap(NotchOSDStyle.init(rawValue:)) ?? .notchWings
        self.enableSoundFeedback = defaults.object(forKey: Keys.enableSoundFeedback) as? Bool ?? true
        self.enablePrivacyIndicators = defaults.object(forKey: Keys.enablePrivacyIndicators) as? Bool ?? true
        self.enableDownloadActivity = defaults.object(forKey: Keys.enableDownloadActivity) as? Bool ?? true
        self.fullscreenHidePolicy = defaults.string(forKey: Keys.fullscreenHidePolicy)
            .flatMap(FullscreenHidePolicy.init(rawValue:)) ?? .never
        self.enableFloatingMediaControls = defaults.bool(forKey: Keys.enableFloatingMediaControls)
        self.calendarViewMode = defaults.string(forKey: Keys.calendarViewMode)
            .flatMap(CalendarViewMode.init(rawValue:)) ?? .month
        self.showCalendarDatePicker = defaults.object(forKey: Keys.showCalendarDatePicker) as? Bool ?? true
        self.hideCalendarWhenMusicPlays = defaults.bool(forKey: Keys.hideCalendarWhenMusicPlays)
        self.calendarExternalApp = defaults.string(forKey: Keys.calendarExternalApp)
            .flatMap(CalendarExternalApp.init(rawValue:)) ?? .appleCalendar
        self.lockScreenDarkAppearance = defaults.object(forKey: Keys.lockScreenDarkAppearance) as? Bool ?? true
        self.lockScreenColoredGauges = defaults.object(forKey: Keys.lockScreenColoredGauges) as? Bool ?? true
        self.appLanguage = defaults.string(forKey: Keys.appLanguage)
            .flatMap(TnotchLanguage.init(rawValue:)) ?? .system
        self.aiShowRemainingQuota = defaults.bool(forKey: Keys.aiShowRemainingQuota)
        self.enableCopilotQuota = defaults.bool(forKey: Keys.enableCopilotQuota)
        self.copilotEnterpriseHost = defaults.string(forKey: Keys.copilotEnterpriseHost) ?? "github.com"
        self.enableOpenRouterQuota = defaults.bool(forKey: Keys.enableOpenRouterQuota)
        self.enableDeepSeekQuota = defaults.bool(forKey: Keys.enableDeepSeekQuota)
        if let newApiData = defaults.data(forKey: Keys.newAPIAccounts),
           let decoded = try? JSONDecoder().decode([NewAPIAccountConfig].self, from: newApiData) {
            self.newAPIAccounts = decoded
        } else {
            self.newAPIAccounts = []
        }
        self.screenAssistantBaseURL = defaults.string(forKey: Keys.screenAssistantBaseURL) ?? "https://api.openai.com/v1"
        self.screenAssistantModel = defaults.string(forKey: Keys.screenAssistantModel) ?? "gpt-4o-mini"
        self.shelfMoveOnDragOut = defaults.bool(forKey: Keys.shelfMoveOnDragOut)
        self.saveClipboardAcrossRestarts = defaults.object(forKey: Keys.saveClipboardAcrossRestarts) as? Bool ?? true
        self.useMaccyClipboard = defaults.bool(forKey: Keys.useMaccyClipboard)
        self.terminalAutoFocusOnRun = defaults.bool(forKey: Keys.terminalAutoFocusOnRun)
        if let hkData = defaults.data(forKey: Keys.hotkeyBindings),
           let decoded = try? JSONDecoder().decode([String: HotkeyBinding].self, from: hkData) {
            var map = HotkeyBinding.defaultBindings()
            for (k, v) in decoded {
                if let action = TnotchHotkeyAction(rawValue: k) {
                    map[action] = v
                }
            }
            self.hotkeyBindings = map
        } else {
            self.hotkeyBindings = HotkeyBinding.defaultBindings()
        }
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
