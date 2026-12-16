import Foundation
import Combine

public enum NotchTab: String, CaseIterable, Codable, Identifiable, Sendable {
    case overview
    case system
    case aiUsage
    case shelf
    case media
    case calendar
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
        case .terminal: return "Terminal"
        case .timer: return "Timer"
        }
    }

    public var summaryDescription: String {
        switch self {
        case .overview: return "Unified bento dashboard of key cards"
        case .system: return "CPU, memory, network, disk, and power"
        case .aiUsage: return "Local Claude, Orca, Codex, and Gemini usage"
        case .shelf: return "Drag-and-drop temporary file staging tray"
        case .media: return "Apple Music & Spotify playback controls"
        case .calendar: return "Month grid and upcoming macOS Calendar events"
        case .terminal: return "Embedded interactive zsh shell"
        case .timer: return "Focus timer, Keep Awake, and Clean Screen"
        }
    }

    public var symbolName: String {
        switch self {
        case .overview: return "sparkles"
        case .system: return "cpu"
        case .aiUsage: return "brain.head.profile"
        case .shelf: return "tray.and.arrow.down.fill"
        case .media: return "music.note"
        case .calendar: return "calendar"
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
        case .smart: return "Adapts between music, timer, and live stats"
        case .telemetry: return "CPU, memory, and network rate in wings"
        case .aiFocus: return "Active AI provider tokens & 5h window"
        case .minimal: return "Quiet status dot unless media or timer runs"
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

    private enum Keys {
        static let interactionMode = "tnotch.interactionMode"
        static let hoverOpenDelay = "tnotch.hoverOpenDelay"
        static let hoverCloseDelay = "tnotch.hoverCloseDelay"
        static let layoutStyle = "tnotch.layoutStyle"
        static let wingMode = "tnotch.wingMode"
        static let externalIslandTopMargin = "tnotch.externalIslandTopMargin"
        static let animationSpeed = "tnotch.animationSpeed"
        static let selectedDisplayID = "tnotch.selectedDisplayID"
        static let showMenuBarExtra = "tnotch.showMenuBarExtra"
        static let hasCompletedOnboarding = "tnotch.hasCompletedOnboarding"
        static let aiFiveHourTokenBudget = "tnotch.aiFiveHourTokenBudget"
        static let enabledTabs = "tnotch.enabledTabs"
        static let defaultOpenTab = "tnotch.defaultOpenTab"
        static let showCalendarInOverview = "tnotch.showCalendarInOverview"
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
