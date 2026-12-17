import Foundation

/// Safe JSON settings export/import model (explicitly omits Keychain API keys, tokens, and user secrets).
public struct TnotchSettingsBackup: Codable, Equatable, Sendable {
    public var schemaVersion: Int = 1
    public var exportedAt: Date = Date()
    public var interactionMode: String
    public var tabNavigationStyle: String?
    public var hoverSwitchesTabs: Bool?
    public var hoverOpenDelay: Double
    public var hoverCloseDelay: Double
    public var layoutStyle: String
    public var wingMode: String
    public var collapsedWingSize: String
    public var batteryDisplaySide: String?
    public var showBatteryWhenCollapsed: Bool?
    public var osdStyle: String
    public var externalIslandTopMargin: Double
    public var animationSpeed: Double
    public var enabledTabs: [String]
    public var defaultOpenTab: String?
    public var showCalendarInOverview: Bool
    public var calendarViewMode: String
    public var calendarExternalApp: String
    public var enableSystemHUDs: Bool
    public var enableBluetoothHUD: Bool
    public var enableSoundFeedback: Bool
    public var fullscreenHidePolicy: String
    public var enableFloatingMediaControls: Bool
    public var enableLyrics: Bool
    public var pinLyricsUnderNotch: Bool
    public var allowNetEaseLyricsFallback: Bool
    public var mediaSourcePreference: String
    public var enableLockScreenPlayer: Bool
    public var hideLockScreenOnScreensaver: Bool
    public var lockScreenStyle: String
    public var lockScreenDarkAppearance: Bool
    public var lockScreenColoredGauges: Bool
    public var weatherCity: String
    public var useFahrenheit: Bool
    public var appLanguage: String
    public var aiFiveHourTokenBudget: Int
    public var aiShowRemainingQuota: Bool
    public var shelfMoveOnDragOut: Bool
    public var saveClipboardAcrossRestarts: Bool
    public var useMaccyClipboard: Bool
    public var terminalAutoFocusOnRun: Bool
    public var enableLocalRPC: Bool
}

public enum SettingsPorter {
    @MainActor
    public static func exportData(from settings: TnotchSettings) throws -> Data {
        let backup = TnotchSettingsBackup(
            interactionMode: settings.interactionMode.rawValue,
            tabNavigationStyle: settings.tabNavigationStyle.rawValue,
            hoverSwitchesTabs: settings.hoverSwitchesTabs,
            hoverOpenDelay: settings.hoverOpenDelay,
            hoverCloseDelay: settings.hoverCloseDelay,
            layoutStyle: settings.layoutStyle.rawValue,
            wingMode: settings.wingMode.rawValue,
            collapsedWingSize: settings.collapsedWingSize.rawValue,
            batteryDisplaySide: settings.batteryDisplaySide.rawValue,
            showBatteryWhenCollapsed: settings.showBatteryWhenCollapsed,
            osdStyle: settings.osdStyle.rawValue,
            externalIslandTopMargin: settings.externalIslandTopMargin,
            animationSpeed: settings.animationSpeed,
            enabledTabs: settings.enabledTabs.map(\.rawValue),
            defaultOpenTab: settings.defaultOpenTab?.rawValue,
            showCalendarInOverview: settings.showCalendarInOverview,
            calendarViewMode: settings.calendarViewMode.rawValue,
            calendarExternalApp: settings.calendarExternalApp.rawValue,
            enableSystemHUDs: settings.enableSystemHUDs,
            enableBluetoothHUD: settings.enableBluetoothHUD,
            enableSoundFeedback: settings.enableSoundFeedback,
            fullscreenHidePolicy: settings.fullscreenHidePolicy.rawValue,
            enableFloatingMediaControls: settings.enableFloatingMediaControls,
            enableLyrics: settings.enableLyrics,
            pinLyricsUnderNotch: settings.pinLyricsUnderNotch,
            allowNetEaseLyricsFallback: settings.allowNetEaseLyricsFallback,
            mediaSourcePreference: settings.mediaSourcePreference.rawValue,
            enableLockScreenPlayer: settings.enableLockScreenPlayer,
            hideLockScreenOnScreensaver: settings.hideLockScreenOnScreensaver,
            lockScreenStyle: settings.lockScreenStyle.rawValue,
            lockScreenDarkAppearance: settings.lockScreenDarkAppearance,
            lockScreenColoredGauges: settings.lockScreenColoredGauges,
            weatherCity: settings.weatherCity,
            useFahrenheit: settings.useFahrenheit,
            appLanguage: settings.appLanguage.rawValue,
            aiFiveHourTokenBudget: settings.aiFiveHourTokenBudget,
            aiShowRemainingQuota: settings.aiShowRemainingQuota,
            shelfMoveOnDragOut: settings.shelfMoveOnDragOut,
            saveClipboardAcrossRestarts: settings.saveClipboardAcrossRestarts,
            useMaccyClipboard: settings.useMaccyClipboard,
            terminalAutoFocusOnRun: settings.terminalAutoFocusOnRun,
            enableLocalRPC: settings.enableLocalRPC
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(backup)
    }

    @MainActor
    public static func importData(_ data: Data, into settings: TnotchSettings) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let b = try decoder.decode(TnotchSettingsBackup.self, from: data)

        if let mode = NotchInteractionMode(rawValue: b.interactionMode) { settings.interactionMode = mode }
        if let style = b.tabNavigationStyle.flatMap(TabNavigationStyle.init(rawValue:)) { settings.tabNavigationStyle = style }
        if let hover = b.hoverSwitchesTabs { settings.hoverSwitchesTabs = hover }
        settings.hoverOpenDelay = max(0.05, min(0.6, b.hoverOpenDelay))
        settings.hoverCloseDelay = max(0.10, min(1.0, b.hoverCloseDelay))
        if let style = NotchLayoutStyle(rawValue: b.layoutStyle) { settings.layoutStyle = style }
        if let wing = NotchWingMode(rawValue: b.wingMode) { settings.wingMode = wing }
        if let size = NotchCollapsedWingSize(rawValue: b.collapsedWingSize) { settings.collapsedWingSize = size }
        if let side = b.batteryDisplaySide.flatMap(BatteryDisplaySide.init(rawValue:)) { settings.batteryDisplaySide = side }
        if let showBattery = b.showBatteryWhenCollapsed { settings.showBatteryWhenCollapsed = showBattery }
        if let osd = NotchOSDStyle(rawValue: b.osdStyle) { settings.osdStyle = osd }
        settings.externalIslandTopMargin = max(0, min(12, b.externalIslandTopMargin))
        settings.animationSpeed = max(0.6, min(2.0, b.animationSpeed))

        let parsedTabs = b.enabledTabs.compactMap(NotchTab.init(rawValue:))
        if !parsedTabs.isEmpty { settings.enabledTabs = parsedTabs }
        settings.defaultOpenTab = b.defaultOpenTab.flatMap(NotchTab.init(rawValue:))
        settings.showCalendarInOverview = b.showCalendarInOverview
        if let calMode = CalendarViewMode(rawValue: b.calendarViewMode) { settings.calendarViewMode = calMode }
        if let calApp = CalendarExternalApp(rawValue: b.calendarExternalApp) { settings.calendarExternalApp = calApp }

        settings.enableSystemHUDs = b.enableSystemHUDs
        settings.enableBluetoothHUD = b.enableBluetoothHUD
        settings.enableSoundFeedback = b.enableSoundFeedback
        if let fs = FullscreenHidePolicy(rawValue: b.fullscreenHidePolicy) { settings.fullscreenHidePolicy = fs }
        settings.enableFloatingMediaControls = b.enableFloatingMediaControls
        settings.enableLyrics = b.enableLyrics
        settings.pinLyricsUnderNotch = b.pinLyricsUnderNotch
        settings.allowNetEaseLyricsFallback = b.allowNetEaseLyricsFallback
        if let media = MediaSourcePreference(rawValue: b.mediaSourcePreference) { settings.mediaSourcePreference = media }
        settings.enableLockScreenPlayer = b.enableLockScreenPlayer
        settings.hideLockScreenOnScreensaver = b.hideLockScreenOnScreensaver
        if let lock = LockScreenStyle(rawValue: b.lockScreenStyle) { settings.lockScreenStyle = lock }
        settings.lockScreenDarkAppearance = b.lockScreenDarkAppearance
        settings.lockScreenColoredGauges = b.lockScreenColoredGauges
        settings.weatherCity = b.weatherCity
        settings.useFahrenheit = b.useFahrenheit
        if let lang = TnotchLanguage(rawValue: b.appLanguage) { settings.appLanguage = lang }
        settings.aiFiveHourTokenBudget = max(100_000, b.aiFiveHourTokenBudget)
        settings.aiShowRemainingQuota = b.aiShowRemainingQuota
        settings.shelfMoveOnDragOut = b.shelfMoveOnDragOut
        settings.saveClipboardAcrossRestarts = b.saveClipboardAcrossRestarts
        settings.useMaccyClipboard = b.useMaccyClipboard
        settings.terminalAutoFocusOnRun = b.terminalAutoFocusOnRun
        settings.enableLocalRPC = b.enableLocalRPC
    }
}
