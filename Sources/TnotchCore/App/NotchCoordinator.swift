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
    public let clipboardManager: ClipboardManager
    public let terminalService: TerminalSessionService
    public let utilities: UtilitiesManager
    public let hudService: SystemHUDService
    public let bluetoothMonitor: BluetoothDeviceMonitor
    public let audioMixer: AudioMixerService
    public let weatherService: WeatherService
    public let lockScreenManager: LockScreenManager
    public let rpcServer: TnotchRPCServer
    public let updateService: UpdateService
    public let privacyMonitor: PrivacyMonitorService
    public let downloadMonitor: DownloadMonitorService
    public let fullscreenMonitor: FullscreenMonitorService
    public let cloudAIQuota: CloudAIQuotaService
    public let colorPicker: ColorPickerService
    public let webcamMirror: WebcamMirrorService
    public let screenAssistant: ScreenAssistantService
    public let localSend: LocalSendService
    public let extensionHost: ExtensionHostService
    public let terminalPopOut: TerminalPopOutController
    public let floatingMedia: FloatingMediaWindowController
    public let fullScreenArtwork: FullScreenArtworkController
    public let hotkeyManager: GlobalHotkeyManager

    @Published public var isExpanded = false
    @Published public var isPinned = false
    @Published public var isDragTargeted = false
    @Published public var isDemoMode = false
    @Published public var activeTab: NotchTab = .overview {
        didSet {
            if activeTab == .terminal && !isDemoMode {
                terminalService.startIfNeeded()
            }
            if activeTab == .media && !isDemoMode {
                audioMixer.refreshActiveAudioApps()
                mediaController.refreshAirPlayRoutes()
            }
            refreshActiveTabData()
        }
    }
    @Published public private(set) var displayInput: DisplayGeometryInput
    @Published public private(set) var metrics: NotchMetrics

    public var allowsKeyboardFocus: Bool {
        isExpanded && (activeTab == .terminal || activeTab == .clipboard || activeTab == .tools)
    }

    public var shouldHideForFullscreen: Bool {
        guard !isExpanded else { return false }
        switch settings.fullscreenHidePolicy {
        case .never: return false
        case .alwaysInFullscreen: return fullscreenMonitor.isFullscreenAppActive
        case .fullscreenMediaOnly: return fullscreenMonitor.isFullscreenAppActive && mediaController.state.isPlaying
        }
    }

    private var hoverOpenWorkItem: DispatchWorkItem?
    private var hoverCloseWorkItem: DispatchWorkItem?
    private var cancellables = Set<AnyCancellable>()
    private let lockDisplayToInjected: Bool

    public var onOpenSettings: (() -> Void)?
    public var onOpenOnboarding: (() -> Void)?
    public var onOpenClipboardAtPointer: (() -> Void)?
    public var onQuit: (() -> Void)?

    public init(
        settings: TnotchSettings? = nil,
        systemMonitor: SystemMonitorService? = nil,
        aiMonitor: AIUsageMonitor? = nil,
        shelfStore: FileShelfStore? = nil,
        mediaController: MediaController? = nil,
        calendarService: CalendarService? = nil,
        clipboardManager: ClipboardManager? = nil,
        terminalService: TerminalSessionService? = nil,
        utilities: UtilitiesManager? = nil,
        hudService: SystemHUDService? = nil,
        bluetoothMonitor: BluetoothDeviceMonitor? = nil,
        audioMixer: AudioMixerService? = nil,
        weatherService: WeatherService? = nil,
        privacyMonitor: PrivacyMonitorService? = nil,
        downloadMonitor: DownloadMonitorService? = nil,
        fullscreenMonitor: FullscreenMonitorService? = nil,
        cloudAIQuota: CloudAIQuotaService? = nil,
        colorPicker: ColorPickerService? = nil,
        webcamMirror: WebcamMirrorService? = nil,
        screenAssistant: ScreenAssistantService? = nil,
        localSend: LocalSendService? = nil,
        extensionHost: ExtensionHostService? = nil,
        displayInput: DisplayGeometryInput? = nil
    ) {
        self.lockDisplayToInjected = (displayInput != nil)
        let resolvedSettings = settings ?? TnotchSettings()
        let resolvedHUD = hudService ?? SystemHUDService()

        self.settings = resolvedSettings
        self.systemMonitor = systemMonitor ?? SystemMonitorService()
        self.aiMonitor = aiMonitor ?? AIUsageMonitor()
        self.shelfStore = shelfStore ?? FileShelfStore()
        self.mediaController = mediaController ?? MediaController()
        self.calendarService = calendarService ?? CalendarService()
        self.clipboardManager = clipboardManager ?? ClipboardManager()
        self.terminalService = terminalService ?? TerminalSessionService()
        self.utilities = utilities ?? UtilitiesManager()
        self.hudService = resolvedHUD
        self.bluetoothMonitor = bluetoothMonitor ?? BluetoothDeviceMonitor(hudService: resolvedHUD)
        self.audioMixer = audioMixer ?? AudioMixerService()
        self.weatherService = weatherService ?? WeatherService()
        self.lockScreenManager = LockScreenManager()
        self.rpcServer = TnotchRPCServer()
        self.updateService = UpdateService()
        self.privacyMonitor = privacyMonitor ?? PrivacyMonitorService()
        self.downloadMonitor = downloadMonitor ?? DownloadMonitorService()
        self.fullscreenMonitor = fullscreenMonitor ?? FullscreenMonitorService()
        self.cloudAIQuota = cloudAIQuota ?? CloudAIQuotaService()
        self.colorPicker = colorPicker ?? ColorPickerService()
        self.webcamMirror = webcamMirror ?? WebcamMirrorService()
        self.screenAssistant = screenAssistant ?? ScreenAssistantService()
        self.localSend = localSend ?? LocalSendService()
        self.extensionHost = extensionHost ?? ExtensionHostService()
        self.terminalPopOut = TerminalPopOutController()
        self.floatingMedia = FloatingMediaWindowController()
        self.fullScreenArtwork = FullScreenArtworkController()
        self.hotkeyManager = GlobalHotkeyManager()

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

        self.lockScreenManager.attach(coordinator: self)
        self.rpcServer.attach(coordinator: self)
        syncMediaAndServicePreferences()
        recomputeGeometry()
        bindChanges()
    }

    public static func demo(
        isExpanded: Bool = true,
        tab: NotchTab = .overview,
        layoutStyle: NotchLayoutStyle = .standard,
        wingMode: NotchWingMode = .smart,
        hasNotch: Bool = true,
        hudKind: NotchHUDKind? = nil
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

        let resolvedHUD = SystemHUDService.demo(hud: hudKind)
        let coordinator = NotchCoordinator(
            settings: settings,
            systemMonitor: .demo(),
            aiMonitor: .demo(),
            shelfStore: .demo(),
            mediaController: .demo(),
            calendarService: .demo(),
            clipboardManager: .demo(),
            terminalService: .demo(),
            utilities: .demo(),
            hudService: resolvedHUD,
            bluetoothMonitor: .demo(hudService: resolvedHUD),
            audioMixer: .demo(),
            weatherService: .demo(),
            privacyMonitor: .demo(),
            downloadMonitor: .demo(),
            fullscreenMonitor: FullscreenMonitorService(isDemo: true),
            cloudAIQuota: .demo(),
            colorPicker: .demo(),
            webcamMirror: .demo(),
            screenAssistant: .demo(),
            localSend: .demo(),
            extensionHost: .demo(),
            displayInput: display
        )
        coordinator.isDemoMode = true
        coordinator.isExpanded = isExpanded
        coordinator.activeTab = tab
        coordinator.mediaController.refreshAirPlayRoutes()
        coordinator.recomputeGeometry()
        return coordinator
    }

    public func startServices() {
        SoundFeedbackService.shared.isEnabled = settings.enableSoundFeedback
        clipboardManager.persistHistoryAcrossRestarts = settings.saveClipboardAcrossRestarts

        // These are background defaults. Views request an immediate refresh when opened,
        // while idle sampling stays sparse to avoid constant disk and hardware polling.
        systemMonitor.start(interval: 8.0)
        aiMonitor.start(
            interval: 900.0,
            fiveHourBudget: settings.aiFiveHourTokenBudget,
            scanIfStaleOnStart: false
        )
        mediaController.start(interval: 6.0)
        calendarService.start(interval: 300.0)
        clipboardManager.start(interval: 1.5)
        utilities.startClockMirroring(interval: 5.0)
        weatherService.start(city: settings.weatherCity)
        localSend.startDiscovery()
        if settings.enableSystemHUDs {
            hudService.start(pollInterval: 2.5)
        }
        if settings.enableBluetoothHUD {
            bluetoothMonitor.start(interval: 15.0)
        }
        if settings.enablePrivacyIndicators {
            privacyMonitor.start(interval: 5.0)
        }
        if settings.enableDownloadActivity {
            downloadMonitor.start()
        }
        if settings.fullscreenHidePolicy != .never {
            fullscreenMonitor.start(interval: 5.0)
        }
        if settings.enableLocalRPC {
            rpcServer.start()
        }
        refreshCloudAIQuotas()
        registerGlobalHotkeys()
    }

    public func stopServices() {
        systemMonitor.stop()
        aiMonitor.stop()
        mediaController.stop()
        calendarService.stop()
        clipboardManager.stop()
        utilities.stopClockMirroring()
        weatherService.stop()
        hudService.stop()
        bluetoothMonitor.stop()
        privacyMonitor.stop()
        downloadMonitor.stop()
        fullscreenMonitor.stop()
        localSend.stopDiscovery()
        rpcServer.stop()
        terminalService.stopSession()
        webcamMirror.stopPreview()
        hotkeyManager.unregisterAll()
        floatingMedia.hide()
        terminalPopOut.dockBack()
        fullScreenArtwork.close()
        lockScreenManager.stopObserving()
    }

    public func refreshCloudAIQuotas() {
        cloudAIQuota.refresh(
            enableCopilot: settings.enableCopilotQuota,
            copilotHost: settings.copilotEnterpriseHost,
            enableOpenRouter: settings.enableOpenRouterQuota,
            enableDeepSeek: settings.enableDeepSeekQuota,
            newAPIAccounts: settings.newAPIAccounts
        )
    }

    public func registerGlobalHotkeys() {
        guard !isDemoMode else { return }
        hotkeyManager.register(bindings: settings.hotkeyBindings) { [weak self] action in
            guard let self else { return }
            switch action {
            case .toggleNotch:
                self.toggleExpanded()
            case .clipboardAtPointer:
                if self.settings.useMaccyClipboard && self.clipboardManager.openMaccyIfInstalled() {
                    return
                }
                self.onOpenClipboardAtPointer?()
            case .colorPicker:
                self.colorPicker.sampleFromScreen { [weak self] in
                    self?.expand(tab: .tools)
                }
            case .screenAssistant:
                self.screenAssistant.captureInteractiveRegion()
                self.expand(tab: .tools)
            case .terminalPopOut:
                self.terminalService.startIfNeeded()
                self.terminalPopOut.togglePopOut(coordinator: self)
            case .cleanScreen:
                self.utilities.activateCleanScreen()
            }
        }
    }

    public func recomputeGeometry(using screen: NSScreen? = nil) {
        if let screen {
            displayInput = DisplayGeometryInput(screen: screen)
        } else if !lockDisplayToInjected,
                  let matched = NotchGeometryCalculator.preferredScreen(selectedDisplayID: settings.selectedDisplayID) {
            displayInput = DisplayGeometryInput(screen: matched)
        }

        let wingWidths = computeDesiredWingWidths()
        let expandedSize = CGSize(width: 724, height: 274)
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
        if !isDemoMode {
            bluetoothMonitor.refreshDevices()
            refreshActiveTabData()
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
        isExpanded ? expandAnimation : collapseAnimation
    }

    /// Smooth, natural expand spring with restrained bounce.
    public var expandAnimation: Animation {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            return .easeOut(duration: 0.16)
        }
        let speed = max(0.6, settings.animationSpeed)
        return .spring(response: 0.30 / speed, dampingFraction: 0.88, blendDuration: 0.04)
    }

    /// Critically damped collapse animation (dampingFraction = 1.0) so collapsing never overshoots below the hardware notch.
    public var collapseAnimation: Animation {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            return .easeOut(duration: 0.15)
        }
        let speed = max(0.6, settings.animationSpeed)
        return .spring(response: 0.24 / speed, dampingFraction: 1.0, blendDuration: 0.02)
    }

    public var tabSwitchAnimation: Animation {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            return .easeOut(duration: 0.14)
        }
        let speed = max(0.6, settings.animationSpeed)
        return .spring(response: 0.28 / speed, dampingFraction: 0.84, blendDuration: 0.05)
    }

    private func refreshActiveTabData() {
        guard !isDemoMode else { return }
        switch activeTab {
        case .system:
            systemMonitor.refresh()
        case .aiUsage:
            aiMonitor.refresh()
        case .media:
            mediaController.refresh()
        case .calendar:
            calendarService.refresh()
        default:
            break
        }
    }

    private func computeDesiredWingWidths() -> (left: CGFloat, right: CGFloat) {
        let extra = settings.collapsedWingSize.extraPerWing

        if hudService.activeHUD != nil && settings.enableSystemHUDs {
            let hudWidth = 132 + (extra * 0.45)
            return (hudWidth, hudWidth)
        }
        if settings.layoutStyle == .minimalistic || settings.wingMode == .minimal {
            let left: CGFloat = mediaController.state.hasTrack ? (86 + extra * 0.3) : 56
            let right: CGFloat = (utilities.activeWingCountdown != nil || hudService.isScreenRecording) ? (88 + extra * 0.3) : 56
            return (left, right)
        }
        switch settings.wingMode {
        case .smart:
            let leftBase: CGFloat = mediaController.state.hasTrack ? 128 : 122
            let rightBase: CGFloat = (utilities.activeWingCountdown != nil || hudService.isScreenRecording) ? 120 : 126
            return (leftBase + extra, rightBase + extra)
        case .telemetry:
            return (124 + extra, 126 + extra)
        case .aiFocus:
            return (120 + extra, 124 + extra)
        case .minimal:
            return (56, 56)
        }
    }

    private func syncMediaAndServicePreferences() {
        mediaController.sourcePreference = settings.mediaSourcePreference
        mediaController.ciderAPIToken = settings.ciderAPIToken
        mediaController.allowNetEaseLyricsFallback = settings.allowNetEaseLyricsFallback
    }

    private func bindChanges() {
        settings.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    SoundFeedbackService.shared.isEnabled = self.settings.enableSoundFeedback
                    self.clipboardManager.persistHistoryAcrossRestarts = self.settings.saveClipboardAcrossRestarts
                    self.aiMonitor.updateBudget(self.settings.aiFiveHourTokenBudget)
                    self.syncMediaAndServicePreferences()
                    self.weatherService.updateCity(self.settings.weatherCity)
                    if !self.isDemoMode {
                        if self.settings.enableLocalRPC && !self.rpcServer.isListening {
                            self.rpcServer.start()
                        } else if !self.settings.enableLocalRPC && self.rpcServer.isListening {
                            self.rpcServer.stop()
                        }
                        if self.settings.enableBluetoothHUD {
                            self.bluetoothMonitor.start()
                        } else {
                            self.bluetoothMonitor.stop()
                        }
                        if self.settings.enablePrivacyIndicators {
                            self.privacyMonitor.start()
                        } else {
                            self.privacyMonitor.stop()
                        }
                        if self.settings.enableDownloadActivity {
                            self.downloadMonitor.start()
                        } else {
                            self.downloadMonitor.stop()
                        }
                        if self.settings.fullscreenHidePolicy != .never {
                            self.fullscreenMonitor.start()
                        } else {
                            self.fullscreenMonitor.stop()
                        }
                        self.registerGlobalHotkeys()
                    }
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
            .sink { [weak self] state in
                guard let self else { return }
                self.recomputeGeometry()
                if !self.isDemoMode {
                    self.floatingMedia.syncVisibility(
                        shouldShow: self.settings.enableFloatingMediaControls && !self.isExpanded && state.hasTrack,
                        coordinator: self
                    )
                }
            }
            .store(in: &cancellables)

        downloadMonitor.$activeDownloads
            .receive(on: RunLoop.main)
            .sink { [weak self] items in
                guard let self, !self.isDemoMode, self.settings.enableDownloadActivity else { return }
                if let top = items.first {
                    let speed = TelemetryFormatter.formatCompactSpeed(top.bytesPerSecond)
                    let downloaded = TelemetryFormatter.formatByteSize(Int64(clamping: top.bytesDownloaded))
                    self.hudService.setLiveActivity(
                        CustomLiveActivity(
                            id: "downloads",
                            title: top.fileName,
                            subtitle: "↓\(downloaded) · \(speed)/s · \(top.browserLabel)",
                            symbolName: "arrow.down.circle.fill",
                            progress: nil
                        )
                    )
                } else if self.hudService.customLiveActivity?.id == "downloads" {
                    self.hudService.setLiveActivity(nil)
                }
            }
            .store(in: &cancellables)

        terminalService.$isRunning
            .receive(on: RunLoop.main)
            .sink { [weak self] running in
                guard let self, running, !self.isDemoMode, self.settings.terminalAutoFocusOnRun else { return }
                if !self.terminalPopOut.isPoppedOut {
                    self.expand(tab: .terminal)
                }
            }
            .store(in: &cancellables)

        utilities.$isTimerActive
            .receive(on: RunLoop.main)
            .sink { [weak self] active in
                guard let self else { return }
                self.recomputeGeometry()
                if !active && self.utilities.timerRemainingSeconds == 0 && !self.isDemoMode {
                    SoundFeedbackService.shared.play(.timerComplete)
                }
            }
            .store(in: &cancellables)

        utilities.$mirroredClockTimer
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.recomputeGeometry()
            }
            .store(in: &cancellables)

        hudService.$activeHUD
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.recomputeGeometry()
            }
            .store(in: &cancellables)

        hudService.$isScreenRecording
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.recomputeGeometry()
            }
            .store(in: &cancellables)
    }
}
