import AppKit
import Combine
import Foundation
import SwiftUI

@MainActor
public final class NotchCoordinator: ObservableObject {
    public let settings: TnotchSettings
    public let systemMonitor: SystemMonitorService
    public let aiMonitor: AIUsageMonitor
    public let shelfStore: FileShelfStore
    public let mediaController: MediaController
    public let calendarService: CalendarService
    public let terminalService: TerminalSessionService
    public let utilities: UtilitiesManager

    @Published public var isExpanded = false
    @Published public var isPinned = false
    @Published public var isDragTargeted = false
    @Published public var isDemoMode = false
    @Published public var activeTab: NotchTab = .overview {
        didSet {
            if activeTab == .terminal && !isDemoMode {
                terminalService.startIfNeeded()
            }
        }
    }
    @Published public private(set) var displayInput: DisplayGeometryInput
    @Published public private(set) var metrics: NotchMetrics

    public var allowsKeyboardFocus: Bool {
        isExpanded && activeTab == .terminal
    }

    private var hoverOpenWorkItem: DispatchWorkItem?
    private var hoverCloseWorkItem: DispatchWorkItem?
    private var cancellables = Set<AnyCancellable>()
    private let lockDisplayToInjected: Bool

    public var onOpenSettings: (() -> Void)?
    public var onOpenOnboarding: (() -> Void)?
    public var onQuit: (() -> Void)?

    public init(
        settings: TnotchSettings? = nil,
        systemMonitor: SystemMonitorService? = nil,
        aiMonitor: AIUsageMonitor? = nil,
        shelfStore: FileShelfStore? = nil,
        mediaController: MediaController? = nil,
        calendarService: CalendarService? = nil,
        terminalService: TerminalSessionService? = nil,
        utilities: UtilitiesManager? = nil,
        displayInput: DisplayGeometryInput? = nil
    ) {
        self.lockDisplayToInjected = (displayInput != nil)
        let resolvedSettings = settings ?? TnotchSettings()
        self.settings = resolvedSettings
        self.systemMonitor = systemMonitor ?? SystemMonitorService()
        self.aiMonitor = aiMonitor ?? AIUsageMonitor()
        self.shelfStore = shelfStore ?? FileShelfStore()
        self.mediaController = mediaController ?? MediaController()
        self.calendarService = calendarService ?? CalendarService()
        self.terminalService = terminalService ?? TerminalSessionService()
        self.utilities = utilities ?? UtilitiesManager()

        let resolvedDisplay = displayInput
            ?? NotchGeometryCalculator.preferredScreen(selectedDisplayID: resolvedSettings.selectedDisplayID).map(DisplayGeometryInput.init(screen:))
            ?? DisplayGeometryInput(
                displayID: 1,
                localizedName: "Built-in Retina Display",
                screenFrame: CGRect(x: 0, y: 0, width: 1728, height: 1117),
                visibleFrame: CGRect(x: 0, y: 0, width: 1728, height: 1079),
                auxiliaryTopLeftArea: CGRect(x: 0, y: 1079, width: 760, height: 38),
                auxiliaryTopRightArea: CGRect(x: 968, y: 1079, width: 760, height: 38)
            )
        self.displayInput = resolvedDisplay
        self.metrics = NotchGeometryCalculator.calculate(
            for: resolvedDisplay,
            style: resolvedSettings.layoutStyle,
            externalTopMargin: resolvedSettings.externalIslandTopMargin
        )

        bindChanges()
    }

    public static func demo(
        isExpanded: Bool = true,
        tab: NotchTab = .overview,
        layoutStyle: NotchLayoutStyle = .standard,
        wingMode: NotchWingMode = .smart,
        hasNotch: Bool = true
    ) -> NotchCoordinator {
        let suiteName = "com.toolula.tnotch.demo.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        let settings = TnotchSettings(defaults: defaults)
        settings.layoutStyle = layoutStyle
        settings.wingMode = wingMode

        let display: DisplayGeometryInput
        if hasNotch {
            display = DisplayGeometryInput(
                displayID: 1,
                localizedName: "Built-in Liquid Retina XDR",
                screenFrame: CGRect(x: 0, y: 0, width: 1728, height: 1117),
                visibleFrame: CGRect(x: 0, y: 0, width: 1728, height: 1079),
                auxiliaryTopLeftArea: CGRect(x: 0, y: 1079, width: 764, height: 38),
                auxiliaryTopRightArea: CGRect(x: 964, y: 1079, width: 764, height: 38)
            )
        } else {
            display = DisplayGeometryInput(
                displayID: 2,
                localizedName: "Studio Display",
                screenFrame: CGRect(x: 0, y: 0, width: 2560, height: 1440),
                visibleFrame: CGRect(x: 0, y: 0, width: 2560, height: 1415),
                auxiliaryTopLeftArea: nil,
                auxiliaryTopRightArea: nil
            )
        }

        let coordinator = NotchCoordinator(
            settings: settings,
            systemMonitor: .demo(),
            aiMonitor: .demo(),
            shelfStore: .demo(),
            mediaController: .demo(),
            calendarService: .demo(),
            terminalService: .demo(),
            utilities: .demo(),
            displayInput: display
        )
        coordinator.isDemoMode = true
        coordinator.isExpanded = isExpanded
        coordinator.activeTab = tab
        coordinator.recomputeGeometry()
        return coordinator
    }

    public func startServices() {
        systemMonitor.start(interval: 2.0)
        aiMonitor.start(interval: 30.0, fiveHourBudget: settings.aiFiveHourTokenBudget)
        mediaController.start(interval: 2.0)
        calendarService.start(interval: 60.0)
    }

    public func stopServices() {
        systemMonitor.stop()
        aiMonitor.stop()
        calendarService.stop()
        terminalService.stopSession()
    }

    public func recomputeGeometry(using screen: NSScreen? = nil) {
        if let screen {
            displayInput = DisplayGeometryInput(screen: screen)
        } else if !lockDisplayToInjected,
                  let matched = NotchGeometryCalculator.preferredScreen(selectedDisplayID: settings.selectedDisplayID) {
            displayInput = DisplayGeometryInput(screen: matched)
        }

        let wingWidths = computeDesiredWingWidths()
        let expandedSize = CGSize(width: 696, height: 252)
        metrics = NotchGeometryCalculator.calculate(
            for: displayInput,
            style: settings.layoutStyle,
            leftWingContentWidth: wingWidths.left,
            rightWingContentWidth: wingWidths.right,
            externalTopMargin: settings.externalIslandTopMargin,
            expandedSize: expandedSize
        )
    }

    public func handlePointerHoverChanged(_ hovering: Bool) {
        guard settings.interactionMode == .hoverAndClick else { return }

        if hovering {
            hoverCloseWorkItem?.cancel()
            hoverCloseWorkItem = nil
            guard !isExpanded else { return }

            hoverOpenWorkItem?.cancel()
            let work = DispatchWorkItem { [weak self] in
                self?.expand()
            }
            hoverOpenWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + settings.hoverOpenDelay, execute: work)
        } else {
            hoverOpenWorkItem?.cancel()
            hoverOpenWorkItem = nil
            guard isExpanded, !isPinned, !isDragTargeted else { return }

            hoverCloseWorkItem?.cancel()
            let work = DispatchWorkItem { [weak self] in
                self?.collapse()
            }
            hoverCloseWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + settings.hoverCloseDelay, execute: work)
        }
    }

    public func handleDragEntered() {
        hoverCloseWorkItem?.cancel()
        hoverOpenWorkItem?.cancel()
        isDragTargeted = true
        activeTab = .shelf
        expand()
    }

    public func handleDragExited() {
        isDragTargeted = false
    }

    public func handleDrop(urls: [URL]) -> Bool {
        isDragTargeted = false
        let added = shelfStore.addFiles(urls)
        if added > 0 || !shelfStore.items.isEmpty {
            activeTab = .shelf
            expand()
            return true
        }
        return false
    }

    public func toggleExpanded() {
        hoverOpenWorkItem?.cancel()
        hoverCloseWorkItem?.cancel()
        if isExpanded {
            isPinned = false
            collapse()
        } else {
            expand()
        }
    }

    public func expand(tab: NotchTab? = nil) {
        if let tab, settings.isTabEnabled(tab) {
            activeTab = tab
        } else if !isExpanded,
                  let preferred = settings.defaultOpenTab,
                  settings.isTabEnabled(preferred) {
            activeTab = preferred
        } else if !settings.isTabEnabled(activeTab),
                  let first = settings.enabledTabs.first {
            activeTab = first
        }
        withAnimation(notchAnimation) {
            isExpanded = true
        }
    }

    public func collapse(force: Bool = false) {
        if isPinned && !force { return }
        if force { isPinned = false }
        withAnimation(notchAnimation) {
            isExpanded = false
        }
    }

    public var notchAnimation: Animation {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            return .easeOut(duration: 0.16)
        }
        let speed = max(0.6, settings.animationSpeed)
        return .interpolatingSpring(mass: 0.92, stiffness: 320 * speed * speed, damping: 27.5 * speed)
    }

    public var tabSwitchAnimation: Animation {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            return .easeOut(duration: 0.14)
        }
        let speed = max(0.6, settings.animationSpeed)
        return .spring(response: 0.28 / speed, dampingFraction: 0.84, blendDuration: 0.05)
    }

    private func computeDesiredWingWidths() -> (left: CGFloat, right: CGFloat) {
        if settings.layoutStyle == .minimalistic || settings.wingMode == .minimal {
            let left: CGFloat = mediaController.state.hasTrack ? 76 : 48
            let right: CGFloat = utilities.isTimerActive ? 74 : 48
            return (left, right)
        }
        switch settings.wingMode {
        case .smart:
            let left: CGFloat = mediaController.state.hasTrack ? 116 : 98
            let right: CGFloat = utilities.isTimerActive ? 104 : 112
            return (left, right)
        case .telemetry:
            return (116, 118)
        case .aiFocus:
            return (112, 116)
        case .minimal:
            return (54, 54)
        }
    }

    private func bindChanges() {
        settings.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.aiMonitor.updateBudget(self.settings.aiFiveHourTokenBudget)
                    if !self.settings.isTabEnabled(self.activeTab),
                       let first = self.settings.enabledTabs.first {
                        self.activeTab = first
                    }
                    self.recomputeGeometry()
                }
            }
            .store(in: &cancellables)

        mediaController.$state
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.recomputeGeometry()
            }
            .store(in: &cancellables)

        utilities.$isTimerActive
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.recomputeGeometry()
            }
            .store(in: &cancellables)
    }
}
