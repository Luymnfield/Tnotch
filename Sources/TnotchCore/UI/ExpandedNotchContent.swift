import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Restrained Palette & Glass Primitives

private enum TnotchPalette {
    static let ice = Color(red: 0.56, green: 0.74, blue: 0.86)
    static let sage = Color(red: 0.52, green: 0.78, blue: 0.68)
    static let lavender = Color(red: 0.66, green: 0.64, blue: 0.84)
    static let slateBlue = Color(red: 0.48, green: 0.58, blue: 0.82)
    static let amber = Color(red: 0.84, green: 0.68, blue: 0.44)
    static let rose = Color(red: 0.82, green: 0.46, blue: 0.46)
}

struct NotchGlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 14
    var accent: Color? = nil

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                (accent ?? Color.white).opacity(accent == nil ? 0.068 : 0.062),
                                Color.white.opacity(0.026)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.13),
                                        Color.white.opacity(0.038)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.75
                            )
                    }
            }
    }
}

extension View {
    func notchGlassCard(cornerRadius: CGFloat = 14, accent: Color? = nil) -> some View {
        modifier(NotchGlassCardModifier(cornerRadius: cornerRadius, accent: accent))
    }
}

struct TnotchSpringButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .animation(.spring(response: 0.20, dampingFraction: 0.74), value: configuration.isPressed)
    }
}

// MARK: - Main Expanded Content

public struct ExpandedNotchContent: View {
    @ObservedObject var coordinator: NotchCoordinator
    @ObservedObject private var settings: TnotchSettings
    @ObservedObject private var systemMonitor: SystemMonitorService
    @ObservedObject private var aiMonitor: AIUsageMonitor
    @ObservedObject private var shelfStore: FileShelfStore
    @ObservedObject private var mediaController: MediaController
    @ObservedObject private var calendarService: CalendarService
    @ObservedObject private var clipboardManager: ClipboardManager
    @ObservedObject private var terminalService: TerminalSessionService
    @ObservedObject private var hudService: SystemHUDService
    @ObservedObject private var bluetoothMonitor: BluetoothDeviceMonitor
    @ObservedObject private var audioMixer: AudioMixerService
    @ObservedObject private var utilities: UtilitiesManager
    @State private var showBluetoothPopover = false
    @Namespace private var tabNamespace

    public init(coordinator: NotchCoordinator) {
        self.coordinator = coordinator
        self.settings = coordinator.settings
        self.systemMonitor = coordinator.systemMonitor
        self.aiMonitor = coordinator.aiMonitor
        self.shelfStore = coordinator.shelfStore
        self.mediaController = coordinator.mediaController
        self.calendarService = coordinator.calendarService
        self.clipboardManager = coordinator.clipboardManager
        self.terminalService = coordinator.terminalService
        self.hudService = coordinator.hudService
        self.bluetoothMonitor = coordinator.bluetoothMonitor
        self.audioMixer = coordinator.audioMixer
        self.utilities = coordinator.utilities
    }

    public var body: some View {
        VStack(spacing: 8) {
            topEarRow
            if settings.tabNavigationStyle == .topBar {
                fullWidthTabStrip
                tabBody
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .id(coordinator.activeTab)
                    .transition(.opacity.combined(with: .scale(scale: 0.99, anchor: .top)))
                    .simultaneousGesture(tabSwipeGesture)
            } else {
                HStack(spacing: 9) {
                    leadingTabRail
                    tabBody
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .id(coordinator.activeTab)
                        .transition(.opacity)
                        .simultaneousGesture(tabSwipeGesture)
                }
            }
        }
        .animation(coordinator.tabSwitchAnimation, value: coordinator.activeTab)
        .animation(.easeInOut(duration: 0.22), value: settings.tabNavigationStyle)
    }

    private var leadingTabRail: some View {
        VStack(spacing: 5) {
            ForEach(settings.enabledTabs) { tab in
                let selected = coordinator.activeTab == tab
                Button {
                    withAnimation(coordinator.tabSwitchAnimation) { coordinator.activeTab = tab }
                } label: {
                    Image(systemName: tab.symbolName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(selected ? .white : .white.opacity(0.52))
                        .frame(width: 34, height: 30)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color.white.opacity(0.14))
                                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.7))
                            }
                        }
                }
                .buttonStyle(TnotchSpringButtonStyle())
                .help(tab.title)
                .onHover { hovering in
                    guard hovering, settings.hoverSwitchesTabs else { return }
                    withAnimation(coordinator.tabSwitchAnimation) { coordinator.activeTab = tab }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(5)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func selectAdjacentTab(direction: Int) {
        let tabs = settings.enabledTabs
        guard let index = tabs.firstIndex(of: coordinator.activeTab), !tabs.isEmpty else { return }
        let next = (index + direction + tabs.count) % tabs.count
        withAnimation(coordinator.tabSwitchAnimation) { coordinator.activeTab = tabs[next] }
    }

    private var tabSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 42)
            .onEnded { value in
                let delta = value.translation.width
                guard abs(delta) > 60, abs(delta) > abs(value.translation.height) * 1.25 else { return }
                selectAdjacentTab(direction: delta < 0 ? 1 : -1)
            }
    }

    /// Top ear row flanking the physical camera housing — strictly respects full `cameraCoreWidth`.
    private var topEarRow: some View {
        let cameraSpacerWidth: CGFloat = coordinator.metrics.hasHardwareNotch ? (coordinator.metrics.cameraCoreWidth + 12) : 16
        let earHeight = max(28, coordinator.metrics.collapsedHeight - 4)
        return HStack(spacing: 0) {
            // Left ear: Tnotch identity + live status + Battery % pill
            HStack(spacing: 7) {
                Circle()
                    .fill(TnotchPalette.sage.opacity(0.9))
                    .frame(width: 6, height: 6)
                Text("Tnotch")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.90))

                if !shelfStore.items.isEmpty {
                    Button {
                        shelfStore.shareViaAirDrop(shelfStore.items.map(\.url))
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "dot.radiowaves.up.forward")
                                .font(.system(size: 9, weight: .semibold))
                            Text("AirDrop")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text("\(shelfStore.items.count)")
                                .font(.system(size: 9, weight: .bold))
                                .monospacedDigit()
                        }
                        .foregroundStyle(TnotchPalette.ice)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(TnotchPalette.ice.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                    .help("AirDrop \(shelfStore.items.count) staged items")
                }

                if settings.batteryDisplaySide == .left {
                    batteryStatusButton
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            .frame(maxWidth: .infinity, alignment: .leading)

            // Full hardware camera housing clearance — never overlapped
            Spacer()
                .frame(width: cameraSpacerWidth)

            // Right ear: Timer chip, Bluetooth, Keep Awake, Pin, Settings
            HStack(spacing: 5.5) {
                if let countdown = utilities.activeWingCountdown {
                    Button {
                        withAnimation(coordinator.tabSwitchAnimation) {
                            coordinator.activeTab = .timer
                        }
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: countdown.fromClockApp ? "clock.fill" : "timer")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(TelemetryFormatter.formatCountdown(countdown.seconds))
                                .font(.system(size: 10, weight: .semibold))
                                .monospacedDigit()
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(TnotchPalette.amber)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(TnotchPalette.amber.opacity(0.12), in: Capsule())
                        .overlay(Capsule().strokeBorder(TnotchPalette.amber.opacity(0.22), lineWidth: 0.6))
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                }

                Button {
                    if !coordinator.isDemoMode {
                        bluetoothMonitor.refreshDevices()
                    }
                    showBluetoothPopover.toggle()
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: bluetoothMonitor.isBluetoothPoweredOn ? "dot.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash")
                            .font(.system(size: 10, weight: .semibold))
                        if bluetoothMonitor.isBluetoothPoweredOn && bluetoothMonitor.connectedDevicesCount > 0 {
                            Text("\(bluetoothMonitor.connectedDevicesCount)")
                                .font(.system(size: 9.5, weight: .bold))
                                .monospacedDigit()
                        }
                    }
                    .foregroundStyle(bluetoothMonitor.isBluetoothPoweredOn ? TnotchPalette.ice : .white.opacity(0.52))
                    .padding(.horizontal, 7)
                    .frame(height: 24)
                    .background(
                        Capsule().fill(bluetoothMonitor.isBluetoothPoweredOn ? TnotchPalette.ice.opacity(0.14) : Color.white.opacity(0.075))
                    )
                }
                .buttonStyle(TnotchSpringButtonStyle())
                .help(bluetoothMonitor.isBluetoothPoweredOn ? "Bluetooth On — Click to manage" : "Bluetooth Off — Click to turn on")
                .popover(isPresented: $showBluetoothPopover, arrowEdge: .bottom) {
                    bluetoothControlPopover
                }

                Button {
                    utilities.toggleKeepAwake()
                } label: {
                    Image(systemName: utilities.isKeepAwakeActive ? "cup.and.saucer.fill" : "cup.and.saucer")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(utilities.isKeepAwakeActive ? TnotchPalette.amber : .white.opacity(0.60))
                        .frame(width: 24, height: 24)
                        .background(
                            Circle().fill(utilities.isKeepAwakeActive ? TnotchPalette.amber.opacity(0.14) : Color.white.opacity(0.075))
                        )
                }
                .buttonStyle(TnotchSpringButtonStyle())
                .help(utilities.isKeepAwakeActive ? "Keep Awake Active" : "Keep Mac Awake")

                Button {
                    coordinator.isPinned.toggle()
                } label: {
                    Image(systemName: coordinator.isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(coordinator.isPinned ? TnotchPalette.ice : .white.opacity(0.60))
                        .frame(width: 24, height: 24)
                        .background(
                            Circle().fill(coordinator.isPinned ? TnotchPalette.ice.opacity(0.14) : Color.white.opacity(0.075))
                        )
                }
                .buttonStyle(TnotchSpringButtonStyle())
                .help(coordinator.isPinned ? "Unpin Notch" : "Pin Notch Open")

                Button {
                    coordinator.onOpenSettings?()
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(TnotchSpringButtonStyle())
                .help("Tnotch Settings")

                if settings.batteryDisplaySide == .right {
                    batteryStatusButton
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: earHeight)
    }

    @ViewBuilder
    private var batteryStatusButton: some View {
        if let bat = systemMonitor.snapshot.batteryPercent {
            Button {
                withAnimation(coordinator.tabSwitchAnimation) {
                    coordinator.activeTab = .system
                }
            } label: {
                HStack(spacing: 3.5) {
                    Image(systemName: systemMonitor.snapshot.isCharging ? "battery.100percent.bolt" : (bat <= 20 ? "battery.25percent" : "battery.100percent"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(BatteryIndicatorStyle.tint(
                            percent: bat,
                            isCharging: systemMonitor.snapshot.isCharging,
                            isPluggedIn: systemMonitor.snapshot.isPluggedIn,
                            lowPowerMode: systemMonitor.snapshot.isLowPowerMode
                        ))
                    Text("\(bat)%")
                        .font(.system(size: 10, weight: .semibold))
                        .monospacedDigit()
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(.white.opacity(0.88))
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 3.5)
                .background(Color.white.opacity(0.075), in: Capsule())
            }
            .fixedSize(horizontal: true, vertical: false)
            .buttonStyle(TnotchSpringButtonStyle())
            .help(systemMonitor.snapshot.isCharging ? "Charging · \(bat)%" : "Battery · \(bat)%")
        }
    }

    private var bluetoothControlPopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(
                    bluetoothMonitor.isBluetoothPoweredOn ? "Bluetooth On" : "Bluetooth Off",
                    systemImage: bluetoothMonitor.isBluetoothPoweredOn ? "dot.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash"
                )
                .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Toggle("", isOn: Binding(
                    get: { bluetoothMonitor.isBluetoothPoweredOn },
                    set: { bluetoothMonitor.setBluetoothPower($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }

            if let bat = systemMonitor.snapshot.batteryPercent {
                HStack(spacing: 6) {
                    Image(systemName: systemMonitor.snapshot.isCharging ? "battery.100percent.bolt" : "battery.100percent")
                        .foregroundStyle(systemMonitor.snapshot.isCharging ? .green : .secondary)
                    Text("This Mac Battery: \(bat)%")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                    if let watts = systemMonitor.snapshot.systemPowerWatts {
                        Text("(\(TelemetryFormatter.formatWatts(watts)))")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Divider()

            if !bluetoothMonitor.isBluetoothPoweredOn {
                Text("Turn on Bluetooth to connect your headphones or peripherals.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if bluetoothMonitor.devices.isEmpty {
                Text("No paired Bluetooth devices found.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 6) {
                    ForEach(bluetoothMonitor.devices.prefix(6)) { dev in
                        HStack(spacing: 8) {
                            Image(systemName: dev.symbolName)
                                .font(.system(size: 12))
                                .foregroundStyle(dev.isConnected ? .blue : .secondary)
                                .frame(width: 18)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(dev.name)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .lineLimit(1)
                                if let batStr = dev.batterySummary {
                                    Text(batStr)
                                        .font(.system(size: 10))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                } else {
                                    Text(dev.isConnected ? "Connected" : "Paired")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Button(dev.isConnected ? "Disconnect" : "Connect") {
                                bluetoothMonitor.toggleConnection(for: dev)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                    }
                }
            }

            Divider()

            HStack {
                Button("Bluetooth Settings…") {
                    bluetoothMonitor.openSystemBluetoothSettings()
                }
                .buttonStyle(.link)
                .font(.caption)
                Spacer()
                Button("Refresh") {
                    bluetoothMonitor.refreshDevices()
                }
                .buttonStyle(.borderless)
                .font(.caption)
            }
        }
        .padding(12)
        .frame(width: 265)
    }

    /// Full-width tab switcher positioned cleanly below the hardware notch safe zone.
    private var fullWidthTabStrip: some View {
        HStack(spacing: 3) {
            ForEach(settings.enabledTabs) { tab in
                let isSelected = coordinator.activeTab == tab
                Button {
                    withAnimation(coordinator.tabSwitchAnimation) {
                        coordinator.activeTab = tab
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.symbolName)
                            .font(.system(size: 10, weight: .semibold))
                        Text(compactTabLabel(tab))
                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .foregroundStyle(isSelected ? TnotchPalette.ice : .white.opacity(0.58))
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [TnotchPalette.ice.opacity(0.026), Color.white.opacity(0.009)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .matchedGeometryEffect(id: "ActiveTabCard", in: tabNamespace)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .buttonStyle(TnotchSpringButtonStyle())
                .help(tab.title)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.055), Color.white.opacity(0.028)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.12), Color.white.opacity(0.045)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.7
                        )
                }
        }
    }

    private func compactTabLabel(_ tab: NotchTab) -> String {
        L10n.string(tab.localizationKey, language: settings.appLanguage)
    }

    @ViewBuilder
    private var tabBody: some View {
        switch coordinator.activeTab {
        case .overview:
            OverviewTabView(coordinator: coordinator)
        case .system:
            SystemTabView(systemMonitor: systemMonitor)
        case .aiUsage:
            AIUsageTabView(aiMonitor: aiMonitor, cloudQuota: coordinator.cloudAIQuota, settings: settings)
        case .shelf:
            ShelfTabView(shelfStore: shelfStore, localSend: coordinator.localSend, settings: settings, isDragTargeted: coordinator.isDragTargeted)
        case .media:
            MediaTabView(
                mediaController: mediaController,
                hudService: hudService,
                audioMixer: audioMixer,
                enableLyrics: settings.enableLyrics,
                isDemoMode: coordinator.isDemoMode,
                onToggleFullScreenArtwork: {
                    coordinator.fullScreenArtwork.toggle(mediaController: mediaController)
                }
            )
        case .calendar:
            CalendarTabView(calendarService: calendarService, settings: settings, isDemoMode: coordinator.isDemoMode)
        case .clipboard:
            ClipboardTabView(
                clipboardManager: clipboardManager,
                isDemoMode: coordinator.isDemoMode,
                useMaccy: settings.useMaccyClipboard,
                onOpenAtPointer: coordinator.onOpenClipboardAtPointer
            )
        case .terminal:
            TerminalTabView(
                terminalService: terminalService,
                isDemoMode: coordinator.isDemoMode,
                onPopOut: {
                    coordinator.terminalPopOut.togglePopOut(coordinator: coordinator)
                }
            )
        case .timer:
            TimerUtilitiesTabView(utilities: utilities)
        case .tools:
            ToolsTabView(coordinator: coordinator)
        }
    }
}

// MARK: - 1. Overview Bento

struct OverviewTabView: View {
    @ObservedObject var coordinator: NotchCoordinator
    @ObservedObject private var settings: TnotchSettings
    @ObservedObject private var systemMonitor: SystemMonitorService
    @ObservedObject private var aiMonitor: AIUsageMonitor
    @ObservedObject private var mediaController: MediaController
    @ObservedObject private var calendarService: CalendarService
    @ObservedObject private var shelfStore: FileShelfStore
    @ObservedObject private var utilities: UtilitiesManager

    init(coordinator: NotchCoordinator) {
        self.coordinator = coordinator
        self.settings = coordinator.settings
        self.systemMonitor = coordinator.systemMonitor
        self.aiMonitor = coordinator.aiMonitor
        self.mediaController = coordinator.mediaController
        self.calendarService = coordinator.calendarService
        self.shelfStore = coordinator.shelfStore
        self.utilities = coordinator.utilities
    }

    var body: some View {
        HStack(spacing: 10) {
            // Left: Media Mini Card
            Button {
                withAnimation(coordinator.tabSwitchAnimation) {
                    coordinator.activeTab = .media
                }
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        AlbumArtThumb(data: mediaController.state.artworkData, size: 46)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(mediaController.state.hasTrack ? mediaController.state.title : "Nothing Playing")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(mediaController.state.hasTrack ? mediaController.state.artist : "Apple Music · Spotify")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.white.opacity(0.6))
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }

                    if mediaController.state.hasTrack {
                        CapsuleProgressBar(value: mediaController.state.progress, tint: TnotchPalette.ice, height: 3.5)
                    }

                    Spacer(minLength: 0)

                    HStack(spacing: 12) {
                        Button { mediaController.previousTrack() } label: {
                            Image(systemName: "backward.fill").font(.system(size: 11))
                        }
                        .buttonStyle(TnotchSpringButtonStyle())

                        Button { mediaController.togglePlayPause() } label: {
                            Image(systemName: mediaController.state.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: 22))
                        }
                        .buttonStyle(TnotchSpringButtonStyle())

                        Button { mediaController.nextTrack() } label: {
                            Image(systemName: "forward.fill").font(.system(size: 11))
                        }
                        .buttonStyle(TnotchSpringButtonStyle())

                        Spacer()
                        MiniEqualizerBars(isPlaying: mediaController.state.isPlaying, tint: TnotchPalette.ice, animate: !coordinator.isDemoMode)
                    }
                    .foregroundStyle(.white.opacity(0.90))
                }
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .notchGlassCard(cornerRadius: 15)
            }
            .buttonStyle(TnotchSpringButtonStyle())

            // Middle: System + AI Summary
            VStack(spacing: 10) {
                Button {
                    withAnimation(coordinator.tabSwitchAnimation) {
                        coordinator.activeTab = .system
                    }
                } label: {
                    HStack(spacing: 10) {
                        MetricMiniPill(
                            label: "CPU",
                            value: TelemetryFormatter.formatPercent(systemMonitor.snapshot.cpuPercent),
                            tint: TnotchPalette.ice
                        )
                        MetricMiniPill(
                            label: "MEM",
                            value: TelemetryFormatter.formatPercent(systemMonitor.snapshot.memoryPercent),
                            tint: TnotchPalette.sage
                        )
                        MetricMiniPill(
                            label: "NET ↓",
                            value: TelemetryFormatter.formatCompactSpeed(systemMonitor.snapshot.downloadBytesPerSec),
                            tint: TnotchPalette.lavender
                        )
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .notchGlassCard(cornerRadius: 14)
                }
                .buttonStyle(TnotchSpringButtonStyle())

                Button {
                    withAnimation(coordinator.tabSwitchAnimation) {
                        coordinator.activeTab = .aiUsage
                    }
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 13))
                            .foregroundStyle(TnotchPalette.lavender)
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text("AI 5h")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.62))
                                Spacer()
                                Text(TelemetryFormatter.formatTokenCount(aiMonitor.snapshot.totalFiveHourTokens))
                                    .font(.system(size: 11, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(.white.opacity(0.92))
                            }
                            CapsuleProgressBar(
                                value: aiMonitor.snapshot.fiveHourProgress,
                                tint: TnotchPalette.lavender,
                                height: 4.5
                            )
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .notchGlassCard(cornerRadius: 14)
                }
                .buttonStyle(TnotchSpringButtonStyle())
            }
            .frame(width: 204)

            // Right: Calendar / Shelf + Quick Terminal
            VStack(spacing: 10) {
                let showCalendar = settings.showCalendarInOverview && !(settings.hideCalendarWhenMusicPlays && mediaController.state.isPlaying)
                if showCalendar {
                    Button {
                        withAnimation(coordinator.tabSwitchAnimation) {
                            coordinator.activeTab = .calendar
                        }
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: "calendar")
                                .font(.system(size: 13))
                                .foregroundStyle(TnotchPalette.amber)
                            VStack(alignment: .leading, spacing: 1) {
                                if let next = calendarService.nextUpcomingEvent {
                                    Text(next.title)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.94))
                                        .lineLimit(1)
                                    Text(next.timeRangeLabel())
                                        .font(.system(size: 10))
                                        .monospacedDigit()
                                        .foregroundStyle(.white.opacity(0.54))
                                } else {
                                    Text("Calendar")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.94))
                                    Text(calendarService.authorizationState == .authorized ? "No upcoming events" : "Tap to connect")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.white.opacity(0.52))
                                }
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .notchGlassCard(cornerRadius: 14)
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                } else {
                    Button {
                        withAnimation(coordinator.tabSwitchAnimation) {
                            coordinator.activeTab = .shelf
                        }
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: "tray.and.arrow.down.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(TnotchPalette.ice)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Drop Shelf")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.94))
                                Text(shelfStore.items.isEmpty ? "Drag files here" : "\(shelfStore.items.count) items staged")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.white.opacity(0.52))
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .notchGlassCard(cornerRadius: 14)
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                }

                HStack(spacing: 8) {
                    Button {
                        withAnimation(coordinator.tabSwitchAnimation) {
                            coordinator.activeTab = .shelf
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "tray.and.arrow.down.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(TnotchPalette.ice)
                            Text("\(shelfStore.items.count)")
                                .font(.system(size: 11, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.9))
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .notchGlassCard(cornerRadius: 14)
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                    .help("Drop Shelf")

                    Button {
                        withAnimation(coordinator.tabSwitchAnimation) {
                            coordinator.activeTab = .terminal
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "terminal.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(TnotchPalette.sage)
                            Text("zsh")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.9))
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .notchGlassCard(cornerRadius: 14)
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                    .help("Quick Terminal")
                }
            }
            .frame(width: 192)
        }
        .padding(.vertical, 2)
    }
}

struct MetricMiniPill: View {
    let label: String
    let value: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(tint)
            Text(value)
                .font(.system(size: 12.5, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 2. System Live Monitor

struct SystemTabView: View {
    @ObservedObject var systemMonitor: SystemMonitorService

    var body: some View {
        let s = systemMonitor.snapshot
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: "cpu")
                        .font(.system(size: 10.5))
                        .foregroundStyle(TnotchPalette.ice)
                    Text("CPU")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                    Spacer()
                    if let temp = s.cpuTemperatureC {
                        Text(String(format: "%.0f°C", temp))
                            .font(.system(size: 9.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(temp > 75 ? TnotchPalette.amber : .white.opacity(0.55))
                    }
                }

                Text(TelemetryFormatter.formatPercent(s.cpuPercent))
                    .font(.system(size: 18, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.95))

                Text(String(format: "Usr %.0f%% · Sys %.0f%%%@", s.userCPUPercent, s.systemCPUPercent, s.cpuFrequencyGHz.map { String(format: " · %.1fGHz", $0) } ?? ""))
                    .font(.system(size: 9.5))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.52))
                    .lineLimit(1)

                Spacer(minLength: 0)

                if !s.perCoreCPUPercents.isEmpty {
                    HStack(alignment: .bottom, spacing: 2.5) {
                        ForEach(Array(s.perCoreCPUPercents.prefix(16).enumerated()), id: \.offset) { _, pct in
                            let h = max(3.0, min(26.0, CGFloat(pct / 100.0) * 26.0))
                            Capsule(style: .continuous)
                                .fill(pct > 75 ? TnotchPalette.amber : TnotchPalette.ice.opacity(0.85))
                                .frame(maxWidth: .infinity)
                                .frame(height: h)
                        }
                    }
                    .frame(height: 28, alignment: .bottom)
                } else {
                    SparklineView(values: systemMonitor.cpuHistory, maxScale: 100, tint: TnotchPalette.ice)
                        .frame(height: 28)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .notchGlassCard(cornerRadius: 14)

            TelemetryDetailCard(
                title: "Memory",
                icon: "memorychip",
                tint: TnotchPalette.sage,
                primaryValue: TelemetryFormatter.formatMemoryGiB(s.memoryUsedBytes),
                subtitle: "\(TelemetryFormatter.formatPercent(s.memoryPercent)) · \(s.memoryPressure.rawValue)",
                history: systemMonitor.memoryHistory,
                maxScale: 100
            )

            TelemetryDetailCard(
                title: "Network",
                icon: "network",
                tint: TnotchPalette.lavender,
                primaryValue: "↓ \(TelemetryFormatter.formatBytesPerSecond(s.downloadBytesPerSec))",
                subtitle: "↑ \(TelemetryFormatter.formatBytesPerSecond(s.uploadBytesPerSec))",
                history: systemMonitor.downloadHistory,
                maxScale: max(1024 * 512, systemMonitor.downloadHistory.max() ?? 1024 * 512)
            )

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "internaldrive.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(TnotchPalette.amber)
                    Text("Storage & Power")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(TelemetryFormatter.formatGigabytes(s.diskFreeBytes))
                        .font(.system(size: 16.5, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.95))
                    Text("Free of \(TelemetryFormatter.formatGigabytes(s.diskTotalBytes))")
                        .font(.system(size: 10))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.52))
                }

                Spacer(minLength: 0)

                Divider().overlay(Color.white.opacity(0.08))

                HStack(spacing: 6) {
                    Image(systemName: s.isCharging || s.isPluggedIn ? "bolt.fill" : "battery.100")
                        .font(.system(size: 10.5))
                        .foregroundStyle(s.isCharging || s.isPluggedIn ? TnotchPalette.sage : .white.opacity(0.75))
                    if let pct = s.batteryPercent {
                        Text("\(pct)%")
                            .font(.system(size: 12, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    } else {
                        Text("AC")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    Spacer()
                    if let watts = s.systemPowerWatts {
                        Text(TelemetryFormatter.formatWatts(watts))
                            .font(.system(size: 10.5, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.68))
                    } else if let adapter = s.adapterWatts {
                        Text("\(adapter)W")
                            .font(.system(size: 10.5, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.68))
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .notchGlassCard(cornerRadius: 14)
        }
        .padding(.vertical, 2)
    }
}

struct TelemetryDetailCard: View {
    let title: String
    let icon: String
    let tint: Color
    let primaryValue: String
    let subtitle: String
    let history: [Double]
    let maxScale: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10.5))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.78))
            }

            Text(primaryValue)
                .font(.system(size: 16, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(subtitle)
                .font(.system(size: 9.5))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(1)

            Spacer(minLength: 2)

            SparklineView(values: history, maxScale: maxScale, tint: tint)
                .frame(height: 38)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .notchGlassCard(cornerRadius: 14)
    }
}

struct SparklineView: View {
    let values: [Double]
    let maxScale: Double
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            let pts = normalizedPoints(in: geo.size)
            ZStack {
                areaPath(points: pts, height: geo.size.height)
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.30), tint.opacity(0.01)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                smoothStrokePath(points: pts)
                    .stroke(tint, style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
            }
        }
    }

    private func normalizedPoints(in size: CGSize) -> [CGPoint] {
        let raw = values.isEmpty ? [0.0, 0.0] : values
        let scale = max(1e-6, maxScale)
        let stepX = raw.count > 1 ? size.width / CGFloat(raw.count - 1) : size.width
        return raw.enumerated().map { idx, val in
            let clamped = max(0, min(1, val / scale))
            return CGPoint(x: CGFloat(idx) * stepX, y: size.height * (1.0 - CGFloat(clamped)))
        }
    }

    private func smoothStrokePath(points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        if points.count == 2 {
            path.addLine(to: points[1])
            return path
        }
        for i in 1..<points.count {
            let prev = points[i - 1]
            let curr = points[i]
            let mid = CGPoint(x: (prev.x + curr.x) * 0.5, y: (prev.y + curr.y) * 0.5)
            path.addQuadCurve(to: mid, control: prev)
        }
        if let last = points.last {
            path.addLine(to: last)
        }
        return path
    }

    private func areaPath(points: [CGPoint], height: CGFloat) -> Path {
        var path = smoothStrokePath(points: points)
        guard let first = points.first, let last = points.last else { return path }
        path.addLine(to: CGPoint(x: last.x, y: height))
        path.addLine(to: CGPoint(x: first.x, y: height))
        path.closeSubpath()
        return path
    }
}

// MARK: - 3. AI Model Usage

struct AIUsageTabView: View {
    @ObservedObject var aiMonitor: AIUsageMonitor
    @ObservedObject var cloudQuota: CloudAIQuotaService
    @ObservedObject var settings: TnotchSettings

    var body: some View {
        let snap = aiMonitor.snapshot
        let totalCost = snap.providers.reduce(0.0) { $0 + $1.estimatedTodayCostUSD }
        let ratio = settings.aiShowRemainingQuota ? max(0, 1.0 - snap.fiveHourProgress) : snap.fiveHourProgress
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(totalCost > 0.01 ? String(format: "Today · ~$%.2f", totalCost) : "Today Total")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.58))
                    Text(TelemetryFormatter.formatTokenCount(snap.totalTodayTokens))
                        .font(.system(size: 17, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }

                Divider().frame(height: 26).overlay(Color.white.opacity(0.1))

                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(settings.aiShowRemainingQuota ? "5h Remaining Quota" : "5-Hour Rolling Window")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.68))
                        Spacer()
                        let metricValue = settings.aiShowRemainingQuota
                            ? max(0, snap.fiveHourBudget - snap.totalFiveHourTokens)
                            : snap.totalFiveHourTokens
                        Text("\(TelemetryFormatter.formatTokenCount(metricValue)) / \(TelemetryFormatter.formatTokenCount(snap.fiveHourBudget))")
                            .font(.system(size: 10.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(TnotchPalette.lavender)
                    }
                    CapsuleProgressBar(
                        value: ratio,
                        tint: snap.fiveHourProgress > 0.85 ? TnotchPalette.amber : TnotchPalette.lavender,
                        height: 5
                    )
                }

                Divider().frame(height: 26).overlay(Color.white.opacity(0.09))

                VStack(alignment: .trailing, spacing: 2) {
                    Text("Window Reset")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.56))
                    if let reset = snap.nextResetCountdown {
                        Text(TelemetryFormatter.formatCountdown(reset))
                            .font(.system(size: 13.5, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(TnotchPalette.amber)
                    } else {
                        Text("Ready")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(TnotchPalette.sage)
                    }
                }

                Button {
                    aiMonitor.refresh()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.84))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.white.opacity(0.09)))
                }
                .buttonStyle(TnotchSpringButtonStyle())
                .help("Rescan AI logs & quotas")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .notchGlassCard(cornerRadius: 14)

            HStack(spacing: 8) {
                ForEach(snap.providers) { summary in
                    AIProviderCard(
                        summary: summary,
                        planBadge: summary.provider == .claude ? cloudQuota.claudePlanBadge : nil
                    )
                }
            }

            if !cloudQuota.cards.isEmpty {
                HStack(spacing: 6) {
                    ForEach(cloudQuota.cards.prefix(4)) { card in
                        HStack(spacing: 6) {
                            Image(systemName: card.provider.symbolName)
                                .font(.system(size: 9.5))
                                .foregroundStyle(card.isLowBalance ? TnotchPalette.rose : TnotchPalette.ice)
                            Text(card.title)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.88))
                                .lineLimit(1)
                            Spacer(minLength: 2)
                            Text(card.primaryMetric)
                                .font(.system(size: 10, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(card.isLowBalance ? TnotchPalette.rose : TnotchPalette.sage)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .frame(maxWidth: .infinity)
                        .notchGlassCard(cornerRadius: 9)
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }
}

struct AIProviderCard: View {
    let summary: AIProviderUsageSummary
    var planBadge: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: summary.provider.symbolName)
                    .font(.system(size: 10.5))
                    .foregroundStyle(providerColor)
                Text(summary.provider.shortName)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white)
                if let planBadge {
                    Text(planBadge)
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(TnotchPalette.amber)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(TnotchPalette.amber.opacity(0.14), in: Capsule())
                }
                Spacer()
                if summary.isActiveRecently {
                    Circle()
                        .fill(TnotchPalette.sage)
                        .frame(width: 5.5, height: 5.5)
                }
            }

            Text(TelemetryFormatter.formatTokenCount(summary.todayTokens))
                .font(.system(size: 15.5, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(.white)

            HStack(spacing: 4) {
                Text("5h: \(TelemetryFormatter.formatTokenCount(summary.fiveHourTokens))")
                if summary.estimatedTodayCostUSD > 0.01 {
                    Text(String(format: "· $%.2f", summary.estimatedTodayCostUSD))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
            .font(.system(size: 9.5))
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.62))

            Spacer(minLength: 0)

            Text(summary.latestModel ?? "Idle")
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .notchGlassCard(cornerRadius: 13)
    }

    private var providerColor: Color {
        switch summary.provider {
        case .claude: return TnotchPalette.amber
        case .codex: return TnotchPalette.sage
        case .orca: return TnotchPalette.ice
        case .gemini: return TnotchPalette.lavender
        }
    }
}

// MARK: - 4. File Drop Shelf

struct ShelfTabView: View {
    @ObservedObject var shelfStore: FileShelfStore
    @ObservedObject var localSend: LocalSendService
    @ObservedObject var settings: TnotchSettings
    let isDragTargeted: Bool

    @State private var marqueeStart: CGPoint?
    @State private var marqueeCurrent: CGPoint?
    @State private var itemFrames: [UUID: CGRect] = [:]
    @State private var showLocalSendPopover = false

    var body: some View {
        let selectedURLs = shelfStore.items
            .filter { shelfStore.selectedIDs.isEmpty ? true : shelfStore.selectedIDs.contains($0.id) }
            .map(\.url)

        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Label(
                    shelfStore.conversionNote ?? (shelfStore.items.isEmpty ? "Drop files onto the notch to stage them" : "\(shelfStore.items.count) staged — drag out (\(settings.shelfMoveOnDragOut ? "Move" : "Copy"))"),
                    systemImage: isDragTargeted ? "arrow.down.doc.fill" : "tray.and.arrow.down.fill"
                )
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(isDragTargeted ? TnotchPalette.ice : .white.opacity(0.75))
                .lineLimit(1)

                Spacer()

                if !shelfStore.items.isEmpty {
                    Button {
                        showLocalSendPopover.toggle()
                    } label: {
                        Label("LocalSend", systemImage: "paperplane.fill")
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(TnotchPalette.sage)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(TnotchPalette.sage.opacity(0.12), in: Capsule())
                    .popover(isPresented: $showLocalSendPopover, arrowEdge: .bottom) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Send via LocalSend")
                                .font(.system(size: 11, weight: .semibold))
                            if localSend.peers.isEmpty {
                                Text("No nearby LocalSend devices found on LAN.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                ForEach(localSend.peers) { peer in
                                    Button {
                                        localSend.sendFiles(selectedURLs, to: peer)
                                        showLocalSendPopover = false
                                    } label: {
                                        Label("\(peer.alias) (\(peer.ipAddress))", systemImage: peer.symbolName)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(10)
                        .frame(minWidth: 210)
                    }

                    Button {
                        shelfStore.shareViaAirDrop(selectedURLs)
                    } label: {
                        Label("AirDrop", systemImage: "dot.radiowaves.up.forward")
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(TnotchPalette.ice)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(TnotchPalette.ice.opacity(0.12), in: Capsule())

                    Button("Copy Paths") {
                        shelfStore.copyAllPaths()
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.80))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.08), in: Capsule())

                    Button(shelfStore.selectedIDs.isEmpty ? "Clear" : "Remove (\(shelfStore.selectedIDs.count))") {
                        if shelfStore.selectedIDs.isEmpty {
                            shelfStore.clear()
                        } else {
                            shelfStore.removeSelected()
                        }
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(TnotchPalette.rose)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(TnotchPalette.rose.opacity(0.12), in: Capsule())
                }
            }

            if shelfStore.items.isEmpty {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        isDragTargeted ? Color.cyan : Color.white.opacity(0.18),
                        style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(isDragTargeted ? Color.cyan.opacity(0.10) : Color.white.opacity(0.035))
                    )
                    .overlay {
                        VStack(spacing: 5) {
                            Image(systemName: "arrow.down.circle.dotted")
                                .font(.system(size: 24))
                                .foregroundStyle(isDragTargeted ? .cyan : .white.opacity(0.5))
                            Text("Drag files or folders into the notch")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.65))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ZStack(alignment: .topLeading) {
                    Group {
                        if shelfStore.items.count <= 4 {
                            HStack(spacing: 8) {
                                ForEach(shelfStore.items) { item in
                                    ShelfFileCard(item: item, store: shelfStore, moveOnDragOut: settings.shelfMoveOnDragOut, fillsWidth: true)
                                        .background(GeometryReader { geo in
                                            Color.clear.preference(key: ShelfFramePrefKey.self, value: [item.id: geo.frame(in: .named("ShelfCanvas"))])
                                        })
                                }
                                if shelfStore.items.count < 4 { Spacer(minLength: 0) }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        } else {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(shelfStore.items) { item in
                                        ShelfFileCard(item: item, store: shelfStore, moveOnDragOut: settings.shelfMoveOnDragOut, fillsWidth: false)
                                            .background(GeometryReader { geo in
                                                Color.clear.preference(key: ShelfFramePrefKey.self, value: [item.id: geo.frame(in: .named("ShelfCanvas"))])
                                            })
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    .coordinateSpace(name: "ShelfCanvas")
                    .onPreferenceChange(ShelfFramePrefKey.self) { itemFrames = $0 }
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 10, coordinateSpace: .named("ShelfCanvas"))
                            .onChanged { value in
                                marqueeStart = value.startLocation
                                marqueeCurrent = value.location
                                let rect = normalizedRect(value.startLocation, value.location)
                                let hits = Set(itemFrames.filter { $0.value.intersects(rect) }.map(\.key))
                                shelfStore.setSelection(hits, additive: NSEvent.modifierFlags.contains(.shift))
                            }
                            .onEnded { _ in
                                marqueeStart = nil
                                marqueeCurrent = nil
                            }
                    )

                    if let start = marqueeStart, let end = marqueeCurrent {
                        let rect = normalizedRect(start, end)
                        Rectangle()
                            .fill(TnotchPalette.ice.opacity(0.16))
                            .overlay(Rectangle().strokeBorder(TnotchPalette.ice.opacity(0.65), lineWidth: 1))
                            .frame(width: rect.width, height: rect.height)
                            .offset(x: rect.minX, y: rect.minY)
                            .allowsHitTesting(false)
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func normalizedRect(_ a: CGPoint, _ b: CGPoint) -> CGRect {
        CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
    }
}

private struct ShelfFramePrefKey: PreferenceKey {
    static var defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

struct ShelfFileCard: View {
    let item: ShelfFileItem
    @ObservedObject var store: FileShelfStore
    var moveOnDragOut: Bool = false
    var fillsWidth: Bool = false
    @State private var isHovered = false

    var body: some View {
        let isSelected = store.selectedIDs.contains(item.id)
        let convertTargets = FileConverterService.availableTargets(for: item.url)

        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                Image(nsImage: iconForItem)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 28, height: 28)
                Spacer()
                if isHovered || isSelected {
                    Button {
                        store.remove(item)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.70))
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                    .accessibilityLabel("Remove \(item.name)")
                }
            }

            Text(item.name)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(2)
                .truncationMode(.middle)

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                Text(item.isDirectory ? "Folder" : TelemetryFormatter.formatByteSize(item.fileSizeBytes))
                    .font(.system(size: 9.5))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.54))
                Spacer()
                Button {
                    store.shareViaAirDrop([item.url])
                } label: {
                    Image(systemName: "dot.radiowaves.up.forward")
                        .font(.system(size: 10))
                        .foregroundStyle(TnotchPalette.ice)
                }
                .buttonStyle(TnotchSpringButtonStyle())
                .help("Send via AirDrop")

                Button {
                    store.revealInFinder(item)
                } label: {
                    Image(systemName: "folder")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.74))
                }
                .buttonStyle(TnotchSpringButtonStyle())
                .help("Reveal in Finder")

                Button {
                    store.copyPath(item)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.74))
                }
                .buttonStyle(TnotchSpringButtonStyle())
                .help("Copy Path")
            }
        }
        .padding(11)
        .frame(minWidth: 122, maxWidth: fillsWidth ? .infinity : 140, minHeight: 122, maxHeight: 128, alignment: .leading)
        .notchGlassCard(cornerRadius: 13, accent: isSelected ? TnotchPalette.ice : nil)
        .onHover { isHovered = $0 }
        .onTapGesture {
            store.toggleSelection(item, additive: NSEvent.modifierFlags.contains(.shift))
        }
        .contextMenu {
            Button("Reveal in Finder") { store.revealInFinder(item) }
            Button("Copy Path") { store.copyPath(item) }
            Button("AirDrop") { store.shareViaAirDrop([item.url]) }
            if !convertTargets.isEmpty {
                Menu("Convert To") {
                    ForEach(convertTargets) { target in
                        Button(target.rawValue) {
                            store.convert(item, to: target)
                        }
                    }
                }
            }
            Divider()
            Button("Remove from Shelf", role: .destructive) { store.remove(item) }
        }
        .onDrag {
            let provider = NSItemProvider(object: item.url as NSURL)
            if moveOnDragOut {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    store.remove(item)
                }
            }
            return provider
        }
    }

    private var iconForItem: NSImage {
        if FileManager.default.fileExists(atPath: item.path) {
            return NSWorkspace.shared.icon(forFile: item.path)
        }
        if item.isDirectory {
            return NSWorkspace.shared.icon(for: .folder)
        }
        let ext = item.url.pathExtension
        if !ext.isEmpty, let utType = UTType(filenameExtension: ext) {
            return NSWorkspace.shared.icon(for: utType)
        }
        return NSWorkspace.shared.icon(for: .data)
    }
}

// MARK: - 5. Now Playing Media

struct MediaTabView: View {
    @ObservedObject var mediaController: MediaController
    @ObservedObject private var lyricsService: LyricsService
    @ObservedObject var hudService: SystemHUDService
    @ObservedObject var audioMixer: AudioMixerService
    var enableLyrics: Bool = true
    var isDemoMode: Bool = false
    var onToggleFullScreenArtwork: (() -> Void)? = nil

    @State private var showMixer = false
    @State private var showAirPlayPopover = false

    init(
        mediaController: MediaController,
        hudService: SystemHUDService,
        audioMixer: AudioMixerService,
        enableLyrics: Bool = true,
        isDemoMode: Bool = false,
        onToggleFullScreenArtwork: (() -> Void)? = nil
    ) {
        self.mediaController = mediaController
        self.lyricsService = mediaController.lyricsService
        self.hudService = hudService
        self.audioMixer = audioMixer
        self.enableLyrics = enableLyrics
        self.isDemoMode = isDemoMode
        self.onToggleFullScreenArtwork = onToggleFullScreenArtwork
    }

    var body: some View {
        let s = mediaController.state
        if showMixer {
            mixerOverlay
        } else if s.hasTrack {
            HStack(spacing: 12) {
                HStack(spacing: 14) {
                    AlbumArtThumb(data: s.artworkData, size: 112)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text(s.source.rawValue.uppercased())
                                .font(.system(size: 9.5, weight: .bold))
                                .tracking(0.8)
                                .foregroundStyle(TnotchPalette.ice)
                            Spacer()
                            if let onToggleFullScreenArtwork {
                                Button {
                                    onToggleFullScreenArtwork()
                                } label: {
                                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.75))
                                        .frame(width: 22, height: 22)
                                        .background(Color.white.opacity(0.08), in: Circle())
                                }
                                .buttonStyle(TnotchSpringButtonStyle())
                                .help("Full-Screen Album Backdrop")
                            }

                            if !mediaController.airPlayRoutes.isEmpty {
                                Button {
                                    showAirPlayPopover.toggle()
                                } label: {
                                    Image(systemName: "airplayaudio")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(TnotchPalette.ice)
                                        .frame(width: 22, height: 22)
                                        .background(Color.white.opacity(0.08), in: Circle())
                                }
                                .buttonStyle(TnotchSpringButtonStyle())
                                .help("AirPlay Output")
                                .popover(isPresented: $showAirPlayPopover, arrowEdge: .bottom) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text("AirPlay Audio Output")
                                            .font(.system(size: 11, weight: .semibold))
                                        ForEach(mediaController.airPlayRoutes) { route in
                                            Button {
                                                mediaController.selectAirPlayRoute(route)
                                                showAirPlayPopover = false
                                            } label: {
                                                HStack {
                                                    Image(systemName: route.kindSymbol)
                                                    Text(route.name)
                                                    Spacer()
                                                    if route.isSelected {
                                                        Image(systemName: "checkmark")
                                                            .foregroundStyle(.blue)
                                                    }
                                                }
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(10)
                                    .frame(minWidth: 200)
                                }
                            }

                            Button {
                                audioMixer.refreshActiveAudioApps()
                                showMixer = true
                            } label: {
                                Image(systemName: "slider.horizontal.3")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.75))
                                    .frame(width: 22, height: 22)
                                    .background(Color.white.opacity(0.08), in: Circle())
                            }
                            .buttonStyle(TnotchSpringButtonStyle())
                            .help("App Volume Mixer")

                            MiniEqualizerBars(isPlaying: s.isPlaying, tint: TnotchPalette.sage, animate: !isDemoMode)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.title)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text("\(s.artist)\(s.album.isEmpty ? "" : " — \(s.album)")")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.62))
                                .lineLimit(1)
                        }

                        VStack(spacing: 4) {
                            CapsuleProgressBar(value: s.progress, tint: .white, height: 4)
                            HStack {
                                Text(TelemetryFormatter.formatCountdown(s.elapsedSeconds))
                                Spacer()
                                Text(TelemetryFormatter.formatCountdown(s.durationSeconds))
                            }
                            .font(.system(size: 9.5))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.50))
                        }

                        HStack(spacing: 16) {
                            Button { mediaController.toggleFavorite() } label: {
                                Image(systemName: s.isFavorited ? "heart.fill" : "heart")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(s.isFavorited ? TnotchPalette.rose : .white.opacity(s.source.supportsHeart ? 0.65 : 0.25))
                            }
                            .buttonStyle(TnotchSpringButtonStyle())
                            .disabled(!s.source.supportsHeart)

                            Spacer()

                            Button { mediaController.seek(by: -10) } label: {
                                Image(systemName: "gobackward.10").font(.system(size: 12))
                            }
                            .buttonStyle(TnotchSpringButtonStyle())

                            Button { mediaController.previousTrack() } label: {
                                Image(systemName: "backward.fill").font(.system(size: 13.5))
                            }
                            .buttonStyle(TnotchSpringButtonStyle())

                            Button { mediaController.togglePlayPause() } label: {
                                Image(systemName: s.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 28))
                            }
                            .buttonStyle(TnotchSpringButtonStyle())

                            Button { mediaController.nextTrack() } label: {
                                Image(systemName: "forward.fill").font(.system(size: 13.5))
                            }
                            .buttonStyle(TnotchSpringButtonStyle())

                            Button { mediaController.seek(by: 10) } label: {
                                Image(systemName: "goforward.10").font(.system(size: 12))
                            }
                            .buttonStyle(TnotchSpringButtonStyle())

                            Spacer()
                        }
                        .foregroundStyle(.white)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .notchGlassCard(cornerRadius: 15)

                if enableLyrics && !lyricsService.lines.isEmpty {
                    NotchLyricsSidePanel(
                        lyricsService: lyricsService,
                        elapsedSeconds: s.elapsedSeconds,
                        isDemoMode: isDemoMode
                    )
                    .frame(width: 222)
                    .frame(maxHeight: .infinity)
                }
            }
        } else {
            HStack(spacing: 16) {
                AlbumArtThumb(data: nil, size: 78)
                VStack(alignment: .leading, spacing: 6) {
                    Text(mediaController.spotifyAutomationDenied ? "Spotify Permission Needed" : "No Music Playing")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(
                        mediaController.spotifyAutomationDenied
                            ? "Allow Tnotch to control Spotify in System Settings › Privacy & Security › Automation."
                            : "Supports Apple Music, Spotify, NetEase, QQ Music, TIDAL, YouTube Music, and Cider."
                    )
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.60))
                    HStack(spacing: 8) {
                        if mediaController.spotifyAutomationDenied {
                            Button("Automation Settings") {
                                mediaController.openAutomationSettings()
                            }
                            .buttonStyle(TnotchSpringButtonStyle())
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.15), in: Capsule())
                        } else {
                            Button("Open Apple Music") {
                                mediaController.launchAppleMusic()
                            }
                            .buttonStyle(TnotchSpringButtonStyle())
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.15), in: Capsule())
                        }

                        Button("Volume Mixer") {
                            audioMixer.refreshActiveAudioApps()
                            showMixer = true
                        }
                        .buttonStyle(TnotchSpringButtonStyle())
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.82))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.08), in: Capsule())
                    }
                }
                Spacer()
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .notchGlassCard(cornerRadius: 15)
        }
    }

    private var mixerOverlay: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Audio Volume Mixer", systemImage: "slider.horizontal.3")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                Spacer()
                Button("Back to Player") {
                    showMixer = false
                }
                .buttonStyle(TnotchSpringButtonStyle())
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.80))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.08), in: Capsule())
            }

            HStack(spacing: 10) {
                Image(systemName: hudService.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(TnotchPalette.ice)
                    .frame(width: 18)
                Text("System Master")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.88))
                    .frame(width: 108, alignment: .leading)
                Slider(
                    value: Binding(
                        get: { hudService.currentVolume },
                        set: { hudService.setSystemVolume($0) }
                    ),
                    in: 0...1
                )
                Text("\(Int((hudService.currentVolume * 100).rounded()))%")
                    .font(.system(size: 10.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.65))
                    .frame(width: 36, alignment: .trailing)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            if audioMixer.channels.isEmpty {
                Text("No active per-app audio streams detected right now.")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.50))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 6) {
                        ForEach(audioMixer.channels) { ch in
                            HStack(spacing: 10) {
                                Button {
                                    audioMixer.toggleMute(for: ch)
                                } label: {
                                    Image(systemName: ch.isMuted ? "speaker.slash.fill" : "app.fill")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(ch.isMuted ? TnotchPalette.rose : .white.opacity(0.75))
                                        .frame(width: 18)
                                }
                                .buttonStyle(.plain)
                                .disabled(!ch.supportsDirectControl)

                                Text(ch.appName)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.86))
                                    .frame(width: 108, alignment: .leading)
                                    .lineLimit(1)

                                if ch.supportsDirectControl {
                                    Slider(
                                        value: Binding(
                                            get: { ch.volume },
                                            set: { audioMixer.setVolume($0, for: ch) }
                                        ),
                                        in: 0...1
                                    )
                                    Text("\(Int((ch.volume * 100).rounded()))%")
                                        .font(.system(size: 10.5))
                                        .monospacedDigit()
                                        .foregroundStyle(.white.opacity(0.6))
                                        .frame(width: 36, alignment: .trailing)
                                } else {
                                    Spacer()
                                    Text("Active Output")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.white.opacity(0.45))
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .notchGlassCard(cornerRadius: 15)
    }
}

struct NotchLyricsSidePanel: View {
    @ObservedObject var lyricsService: LyricsService
    let elapsedSeconds: Double
    var isDemoMode: Bool = false

    var body: some View {
        let activeIdx = lyricsService.activeLineIndex(at: elapsedSeconds) ?? 0
        let sweep = lyricsService.lineSweepProgress(lineIndex: activeIdx, at: elapsedSeconds)

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("LYRICS")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(.white.opacity(0.48))
                Spacer()
                Text(lyricsService.source.rawValue)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.white.opacity(0.38))
            }

            if isDemoMode {
                let slice = Array(lyricsService.lines.enumerated().prefix(4))
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(slice, id: \.element.id) { idx, line in
                        lyricRow(line: line, isActive: idx == activeIdx, sweep: sweep)
                    }
                }
                Spacer(minLength: 0)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(lyricsService.lines.enumerated()), id: \.element.id) { idx, line in
                                lyricRow(line: line, isActive: idx == activeIdx, sweep: sweep)
                                    .id(line.id)
                            }
                        }
                    }
                    .onChange(of: activeIdx) { _, nextIdx in
                        if nextIdx >= 0, nextIdx < lyricsService.lines.count {
                            withAnimation(.easeInOut(duration: 0.22)) {
                                proxy.scrollTo(lyricsService.lines[nextIdx].id, anchor: .center)
                            }
                        }
                    }
                }
            }
        }
        .padding(11)
        .notchGlassCard(cornerRadius: 15)
    }

    @ViewBuilder
    private func lyricRow(line: LyricLine, isActive: Bool, sweep: Double) -> some View {
        let displayText = line.isInstrumental ? "♪  ♪  ♪" : line.text
        if isActive && !line.words.isEmpty {
            // Word-by-word sweep highlight
            line.words.reduce(Text("")) { acc, word in
                let lit = elapsedSeconds >= word.startTime
                return acc + Text(word.text)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(lit ? .white : .white.opacity(0.45))
            }
            .lineLimit(2)
        } else if isActive {
            Text(displayText)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(.white.opacity(0.75 + 0.25 * sweep))
                .lineLimit(2)
        } else {
            Text(displayText)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.38))
                .lineLimit(2)
        }
    }
}

struct AlbumArtThumb: View {
    let data: Data?
    let size: CGFloat

    var body: some View {
        if let data, let nsImage = NSImage(data: data) {
            Image(nsImage: nsImage)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.20, green: 0.24, blue: 0.36), Color(red: 0.12, green: 0.14, blue: 0.22)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: size, height: size)
                Image(systemName: "music.quarternote.3")
                    .font(.system(size: size * 0.36, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.88))
            }
            .shadow(color: Color.black.opacity(0.35), radius: 10, y: 4)
        }
    }
}

// MARK: - 6. Calendar & Agenda

struct CalendarTabView: View {
    @ObservedObject var calendarService: CalendarService
    @ObservedObject var settings: TnotchSettings
    var isDemoMode: Bool = false

    private let weekdayLabels = ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

    var body: some View {
        HStack(spacing: 10) {
            // Left: Date Picker (Month / Week / 3-Day) — hideable for minimal Agenda-only view
            if settings.showCalendarDatePicker {
                VStack(spacing: 6) {
                    HStack(spacing: 4) {
                        Text(monthTitle(calendarService.displayedMonth))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.92))
                            .lineLimit(1)
                        Spacer()
                        HStack(spacing: 2) {
                            ForEach(CalendarViewMode.allCases) { m in
                                let active = settings.calendarViewMode == m
                                Button {
                                    withAnimation(.easeOut(duration: 0.16)) {
                                        settings.calendarViewMode = m
                                    }
                                } label: {
                                    Text(m == .threeDays ? "3D" : (m == .week ? "Wk" : "Mo"))
                                        .font(.system(size: 9, weight: active ? .bold : .medium))
                                        .foregroundStyle(active ? .white : .white.opacity(0.55))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2.5)
                                        .background(active ? Color.white.opacity(0.16) : Color.clear, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(2)
                        .background(Color.white.opacity(0.06), in: Capsule())
                    }

                    if settings.calendarViewMode == .month {
                        HStack(spacing: 4) {
                            Spacer()
                            Button { calendarService.shiftMonth(-1) } label: {
                                Image(systemName: "chevron.left").font(.system(size: 9, weight: .semibold))
                                    .frame(width: 18, height: 18).background(Color.white.opacity(0.07), in: Circle())
                            }
                            .buttonStyle(TnotchSpringButtonStyle())

                            Button("Today") {
                                calendarService.displayedMonth = Date()
                                calendarService.selectedDate = Date()
                            }
                            .buttonStyle(TnotchSpringButtonStyle())
                            .font(.system(size: 9, weight: .medium))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color.white.opacity(0.07), in: Capsule())

                            Button { calendarService.shiftMonth(1) } label: {
                                Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                                    .frame(width: 18, height: 18).background(Color.white.opacity(0.07), in: Circle())
                            }
                            .buttonStyle(TnotchSpringButtonStyle())
                        }
                        .foregroundStyle(.white.opacity(0.75))

                        LazyVGrid(columns: columns, spacing: 2) {
                            ForEach(weekdayLabels, id: \.self) { wd in
                                Text(wd)
                                    .font(.system(size: 8.5, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.42))
                                    .frame(height: 12)
                            }

                            ForEach(calendarService.monthGridDays) { day in
                                let isSelected = Calendar.current.isDate(day.date, inSameDayAs: calendarService.selectedDate)
                                VStack(spacing: 1) {
                                    Text("\(day.dayNumber)")
                                        .font(.system(size: 9.5, weight: day.isToday || isSelected ? .bold : .regular))
                                        .monospacedDigit()
                                        .foregroundStyle(dayForeground(day: day, isSelected: isSelected))
                                    Circle()
                                        .fill(day.hasEvents ? TnotchPalette.ice.opacity(day.isToday ? 0.95 : 0.75) : .clear)
                                        .frame(width: 3, height: 3)
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 18)
                                .background {
                                    if day.isToday {
                                        RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.white.opacity(0.86))
                                    } else if isSelected {
                                        RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.white.opacity(0.14))
                                    }
                                }
                                .contentShape(Rectangle())
                                .onTapGesture(count: 2) {
                                    calendarService.openDayInExternalCalendar(day.date, app: settings.calendarExternalApp)
                                }
                                .onTapGesture {
                                    calendarService.selectedDate = day.date
                                }
                            }
                        }
                    } else {
                        let days = CalendarService.periodDays(for: settings.calendarViewMode, referenceDate: calendarService.selectedDate)
                        HStack(spacing: 5) {
                            ForEach(days, id: \.self) { d in
                                let isSel = Calendar.current.isDate(d, inSameDayAs: calendarService.selectedDate)
                                let isToday = Calendar.current.isDateInToday(d)
                                let count = calendarService.events(on: d).count
                                VStack(spacing: 4) {
                                    Text(shortWeekday(d))
                                        .font(.system(size: 9, weight: .medium))
                                        .foregroundStyle(isToday ? .black.opacity(0.75) : .white.opacity(0.5))
                                    Text("\(Calendar.current.component(.day, from: d))")
                                        .font(.system(size: 13, weight: .bold))
                                        .monospacedDigit()
                                        .foregroundStyle(isToday ? .black : .white)
                                    Circle()
                                        .fill(count > 0 ? TnotchPalette.ice : .clear)
                                        .frame(width: 4, height: 4)
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(isToday ? Color.white.opacity(0.88) : (isSel ? Color.white.opacity(0.15) : Color.white.opacity(0.04)))
                                )
                                .onTapGesture(count: 2) {
                                    calendarService.openDayInExternalCalendar(d, app: settings.calendarExternalApp)
                                }
                                .onTapGesture {
                                    calendarService.selectedDate = d
                                }
                            }
                        }
                        .padding(.top, 6)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .frame(width: 248)
                .frame(maxHeight: .infinity)
                .notchGlassCard(cornerRadius: 14)
            }

            // Right: Selected Day Agenda
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(selectedDayTitle(calendarService.selectedDate))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                    Spacer()
                    if calendarService.authorizationState == .authorized {
                        Button {
                            calendarService.refresh()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.68))
                                .frame(width: 22, height: 22)
                                .background(Color.white.opacity(0.07), in: Circle())
                        }
                        .buttonStyle(TnotchSpringButtonStyle())
                    }
                }

                if calendarService.authorizationState != .authorized {
                    VStack(alignment: .leading, spacing: 8) {
                        Spacer(minLength: 0)
                        Text(calendarService.authorizationState == .denied ? "Calendar permission is turned off" : "Connect Apple Calendar")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.90))
                        Text("Allow Tnotch to read your events in macOS Privacy & Security › Calendars.")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.54))
                        Button(calendarService.authorizationState == .denied ? "Open System Settings" : "Allow Calendar Access") {
                            if calendarService.authorizationState == .denied,
                               let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                                NSWorkspace.shared.open(url)
                            } else {
                                calendarService.requestAccess()
                            }
                        }
                        .buttonStyle(TnotchSpringButtonStyle())
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.black.opacity(0.92))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.86), in: Capsule())
                        Spacer(minLength: 0)
                    }
                } else {
                    let dayEvents = calendarService.events(on: calendarService.selectedDate)
                    if dayEvents.isEmpty {
                        VStack(spacing: 5) {
                            Spacer(minLength: 0)
                            Image(systemName: "calendar.badge.checkmark")
                                .font(.system(size: 20))
                                .foregroundStyle(.white.opacity(0.42))
                            Text("Clear schedule for this day")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.55))
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity)
                    } else if isDemoMode {
                        VStack(spacing: 6) {
                            ForEach(dayEvents.prefix(3)) { event in
                                CalendarEventRow(event: event)
                            }
                        }
                        Spacer(minLength: 0)
                    } else {
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(spacing: 6) {
                                ForEach(dayEvents) { event in
                                    CalendarEventRow(event: event)
                                }
                            }
                        }
                    }

                    if !calendarService.reminders.isEmpty {
                        Divider().overlay(Color.white.opacity(0.08))
                        HStack(spacing: 6) {
                            Image(systemName: "checklist")
                                .font(.system(size: 10))
                                .foregroundStyle(TnotchPalette.lavender)
                            ForEach(calendarService.reminders.prefix(2)) { rem in
                                Button {
                                    calendarService.toggleReminderComplete(rem)
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: rem.isCompleted ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 9.5))
                                        Text(rem.title)
                                            .font(.system(size: 9.5, weight: .medium))
                                            .strikethrough(rem.isCompleted)
                                            .lineLimit(1)
                                    }
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Color.white.opacity(0.06), in: Capsule())
                                    .foregroundStyle(.white.opacity(rem.isCompleted ? 0.42 : 0.85))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .notchGlassCard(cornerRadius: 14)
        }
        .padding(.vertical, 2)
    }

    private func shortWeekday(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "EEE"
        return f.string(from: date)
    }

    private func dayForeground(day: CalendarMonthDay, isSelected: Bool) -> Color {
        if day.isToday { return .black }
        if isSelected { return .white }
        return day.isInCurrentMonth ? .white.opacity(0.86) : .white.opacity(0.30)
    }

    private func monthTitle(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "MMMM yyyy"
        return f.string(from: date)
    }

    private func selectedDayTitle(_ date: Date) -> String {
        let cal = Calendar.current
        let f = DateFormatter()
        f.dateFormat = "EEE, MMM d"
        if cal.isDateInToday(date) {
            return "Today · \(f.string(from: date))"
        }
        return f.string(from: date)
    }
}

struct CalendarEventRow: View {
    let event: CalendarEventItem

    var body: some View {
        HStack(spacing: 9) {
            Capsule(style: .continuous)
                .fill(softColor(hex: event.colorHex))
                .frame(width: 3, height: 28)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(event.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(event.timeRangeLabel())
                        .monospacedDigit()
                    if let loc = event.location, !loc.isEmpty {
                        Text("· \(loc)")
                            .lineLimit(1)
                    }
                }
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.52))
            }

            Spacer(minLength: 0)

            Text(event.calendarName)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.52))
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2.5)
                .background(Color.white.opacity(0.06), in: Capsule())
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.042), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func softColor(hex: String) -> Color {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let val = UInt64(cleaned, radix: 16) else {
            return TnotchPalette.ice
        }
        let r = Double((val >> 16) & 0xFF) / 255.0
        let g = Double((val >> 8) & 0xFF) / 255.0
        let b = Double(val & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b).opacity(0.85)
    }
}

// MARK: - 7. Clipboard History

public struct ClipboardTabView: View {
    @ObservedObject var clipboardManager: ClipboardManager
    var isDemoMode: Bool = false
    var compactPopover: Bool = false
    var useMaccy: Bool = false
    var onOpenAtPointer: (() -> Void)? = nil
    var onDismiss: (() -> Void)? = nil

    public init(
        clipboardManager: ClipboardManager,
        isDemoMode: Bool = false,
        compactPopover: Bool = false,
        useMaccy: Bool = false,
        onOpenAtPointer: (() -> Void)? = nil,
        onDismiss: (() -> Void)? = nil
    ) {
        self.clipboardManager = clipboardManager
        self.isDemoMode = isDemoMode
        self.compactPopover = compactPopover
        self.useMaccy = useMaccy
        self.onOpenAtPointer = onOpenAtPointer
        self.onDismiss = onDismiss
    }

    public var body: some View {
        let filtered = clipboardManager.filteredItems
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.45))

                    if isDemoMode {
                        Text(clipboardManager.searchQuery.isEmpty ? "Search clipboard history…" : clipboardManager.searchQuery)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.42))
                        Spacer()
                    } else {
                        ClipboardSearchInputField(
                            text: $clipboardManager.searchQuery,
                            onMoveUp: { clipboardManager.moveSelection(delta: -1) },
                            onMoveDown: { clipboardManager.moveSelection(delta: 1) },
                            onSubmit: {
                                clipboardManager.copySelected()
                                onDismiss?()
                            },
                            onCancel: { onDismiss?() }
                        )
                        .frame(height: 17)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                if useMaccy {
                    Button {
                        _ = clipboardManager.openMaccyIfInstalled()
                    } label: {
                        Label("Maccy", systemImage: "arrow.up.forward.app")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(TnotchPalette.ice)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(TnotchPalette.ice.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                }

                if !compactPopover, let onOpenAtPointer {
                    Button {
                        onOpenAtPointer()
                    } label: {
                        Label("At Pointer", systemImage: "cursorarrow.click.2")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.78))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                }

                if !clipboardManager.items.isEmpty {
                    Button("Clear") {
                        clipboardManager.clear()
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(TnotchPalette.rose)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(TnotchPalette.rose.opacity(0.12), in: Capsule())
                }
            }

            if filtered.isEmpty {
                VStack(spacing: 4) {
                    Spacer(minLength: 0)
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 20))
                        .foregroundStyle(.white.opacity(0.38))
                    Text(clipboardManager.items.isEmpty ? "Copy text, links, or files to capture history" : "No matches")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.52))
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if isDemoMode {
                VStack(spacing: 5) {
                    ForEach(Array(filtered.prefix(3).enumerated()), id: \.element.id) { idx, entry in
                        clipboardRow(entry: entry, isSelected: idx == clipboardManager.selectedIndex)
                    }
                }
                Spacer(minLength: 0)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 5) {
                        ForEach(Array(filtered.enumerated()), id: \.element.id) { idx, entry in
                            clipboardRow(entry: entry, isSelected: idx == clipboardManager.selectedIndex)
                        }
                    }
                }
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .notchGlassCard(cornerRadius: 14)
    }

    private func clipboardRow(entry: ClipboardEntry, isSelected: Bool) -> some View {
        Button {
            clipboardManager.copyToPasteboard(entry)
            onDismiss?()
        } label: {
            HStack(spacing: 9) {
                Image(systemName: iconForKind(entry.kind))
                    .font(.system(size: 10.5))
                    .foregroundStyle(isSelected ? TnotchPalette.ice : .white.opacity(0.55))
                    .frame(width: 18)

                Text(entry.previewText)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 6)

                if let app = entry.appName {
                    Text(app)
                        .font(.system(size: 9.5))
                        .foregroundStyle(.white.opacity(0.45))
                }

                Button {
                    clipboardManager.remove(entry)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.42))
                }
                .buttonStyle(.plain)
                .help("Delete item")
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isSelected ? Color.white.opacity(0.11) : Color.white.opacity(0.035))
            )
        }
        .buttonStyle(.plain)
        .onDrag {
            clipboardManager.itemProvider(for: entry)
        }
    }

    private func iconForKind(_ kind: ClipboardItemKind) -> String {
        switch kind {
        case .text: return "doc.text"
        case .link: return "link"
        case .filePath: return "folder"
        case .image: return "photo"
        }
    }
}

private struct ClipboardSearchInputField: NSViewRepresentable {
    @Binding var text: String
    var onMoveUp: () -> Void
    var onMoveDown: () -> Void
    var onSubmit: () -> Void
    var onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 11)
        field.textColor = .white
        field.placeholderAttributedString = NSAttributedString(
            string: "Search clipboard (↑/↓, Return to copy)…",
            attributes: [
                .foregroundColor: NSColor.white.withAlphaComponent(0.35),
                .font: NSFont.systemFont(ofSize: 11)
            ]
        )
        field.delegate = context.coordinator

        DispatchQueue.main.async {
            if let window = field.window, window.canBecomeKey {
                window.makeKey()
                window.makeFirstResponder(field)
            }
        }
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        context.coordinator.parent = self
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: ClipboardSearchInputField

        init(parent: ClipboardSearchInputField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.moveUp(_:)) {
                parent.onMoveUp()
                return true
            }
            if commandSelector == #selector(NSResponder.moveDown(_:)) {
                parent.onMoveDown()
                return true
            }
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                parent.onSubmit()
                return true
            }
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                parent.onCancel()
                return true
            }
            return false
        }
    }
}

// MARK: - 8. Embedded Interactive Terminal

struct TerminalTabView: View {
    @ObservedObject var terminalService: TerminalSessionService
    var isDemoMode: Bool = false
    var onPopOut: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 6) {
            // Terminal Toolbar
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(terminalService.isRunning ? TnotchPalette.sage : Color.white.opacity(0.35))
                        .frame(width: 6, height: 6)
                    Text("zsh")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.92))
                    Text(terminalService.displayDirectory)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(TnotchPalette.ice.opacity(0.88))
                        .lineLimit(1)
                        .truncationMode(.head)
                }

                Spacer()

                // Quick command pills
                HStack(spacing: 4) {
                    TerminalQuickChip("git status") {
                        terminalService.submitCommand("git status -sb")
                    }
                    TerminalQuickChip("pwd") {
                        terminalService.submitCommand("pwd")
                    }
                    TerminalQuickChip("^C", tint: TnotchPalette.amber) {
                        terminalService.sendInterrupt()
                    }
                    TerminalQuickChip("Copy") {
                        let pb = NSPasteboard.general
                        pb.clearContents()
                        pb.setString(terminalService.allOutputText(), forType: .string)
                    }
                    TerminalQuickChip("Paste") {
                        terminalService.pasteFromClipboard()
                    }
                    TerminalQuickChip("Clear") {
                        terminalService.sendClear()
                    }
                    TerminalQuickChip("New") {
                        terminalService.startSession()
                    }
                    if let onPopOut {
                        TerminalQuickChip("Pop Out", tint: TnotchPalette.ice) {
                            onPopOut()
                        }
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 7)

            Divider().overlay(Color.white.opacity(0.08))

            // Scrollable ANSI Terminal Output
            if isDemoMode {
                VStack(alignment: .leading, spacing: 2.5) {
                    ForEach(terminalService.lines.suffix(6)) { line in
                        TerminalLineView(line: line)
                    }
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: true) {
                        LazyVStack(alignment: .leading, spacing: 2.5) {
                            ForEach(terminalService.lines) { line in
                                TerminalLineView(line: line)
                                    .id(line.id)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .onChange(of: terminalService.lines.count) { _, _ in
                        if let lastID = terminalService.lines.last?.id {
                            withAnimation(.easeOut(duration: 0.1)) {
                                proxy.scrollTo(lastID, anchor: .bottom)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            // Bottom Interactive Command Prompt
            HStack(spacing: 6) {
                Text("❯")
                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(TnotchPalette.sage)

                if isDemoMode {
                    Text("open build/Tnotch.app")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.90))
                    RoundedRectangle(cornerRadius: 1)
                        .fill(TnotchPalette.sage.opacity(0.85))
                        .frame(width: 6, height: 13)
                    Spacer()
                } else {
                    TerminalCommandInputField(
                        text: $terminalService.commandDraft,
                        onSubmit: { terminalService.submitCommand() },
                        onHistoryUp: { terminalService.recallPreviousHistory() },
                        onHistoryDown: { terminalService.recallNextHistory() },
                        onInterrupt: { terminalService.sendInterrupt() },
                        onClear: { terminalService.sendClear() }
                    )
                    .frame(height: 18)

                    Button {
                        terminalService.submitCommand()
                    } label: {
                        Image(systemName: "return")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white.opacity(0.88))
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 3)
                            .background(Color.white.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.45))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .notchGlassCard(cornerRadius: 14)
        .onAppear {
            if !isDemoMode {
                terminalService.startIfNeeded()
            }
        }
    }
}

struct TerminalQuickChip: View {
    let title: String
    var tint: Color = .white
    let action: () -> Void

    init(_ title: String, tint: Color = .white, action: @escaping () -> Void) {
        self.title = title
        self.tint = tint
        self.action = action
    }

    var body: some View {
        Button(title, action: action)
            .buttonStyle(TnotchSpringButtonStyle())
            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
            .foregroundStyle(tint == .white ? .white.opacity(0.78) : tint)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2.5)
            .background(
                (tint == .white ? Color.white : tint).opacity(0.11),
                in: Capsule()
            )
    }
}

struct TerminalLineView: View {
    let line: TerminalLine

    var body: some View {
        if line.spans.isEmpty {
            Text(" ")
                .font(.system(size: 11, design: .monospaced))
        } else {
            line.spans.reduce(Text("")) { acc, span in
                acc + Text(span.text)
                    .font(.system(size: 11, weight: span.isBold ? .bold : .regular, design: .monospaced))
                    .foregroundColor(color(for: span.color).opacity(span.isDim ? 0.55 : 0.94))
            }
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func color(for ansi: TerminalANSIColor) -> Color {
        switch ansi {
        case .normal, .white, .brightWhite: return .white.opacity(0.92)
        case .black, .brightBlack: return Color.white.opacity(0.42)
        case .red, .brightRed: return TnotchPalette.rose
        case .green, .brightGreen: return TnotchPalette.sage
        case .yellow, .brightYellow: return TnotchPalette.amber
        case .blue, .brightBlue: return TnotchPalette.slateBlue
        case .magenta, .brightMagenta: return TnotchPalette.lavender
        case .cyan, .brightCyan: return TnotchPalette.ice
        }
    }
}

struct TerminalCommandInputField: NSViewRepresentable {
    @Binding var text: String
    var onSubmit: () -> Void
    var onHistoryUp: () -> Void
    var onHistoryDown: () -> Void
    var onInterrupt: () -> Void
    var onClear: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
        field.textColor = .white
        field.placeholderAttributedString = NSAttributedString(
            string: "Type command (Enter to run, ↑/↓ history)…",
            attributes: [
                .foregroundColor: NSColor.white.withAlphaComponent(0.35),
                .font: NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
            ]
        )
        field.delegate = context.coordinator

        DispatchQueue.main.async {
            if let window = field.window, window.canBecomeKey {
                window.makeKey()
                window.makeFirstResponder(field)
            }
        }
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        context.coordinator.parent = self
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: TerminalCommandInputField

        init(parent: TerminalCommandInputField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                parent.onSubmit()
                return true
            }
            if commandSelector == #selector(NSResponder.moveUp(_:)) {
                parent.onHistoryUp()
                return true
            }
            if commandSelector == #selector(NSResponder.moveDown(_:)) {
                parent.onHistoryDown()
                return true
            }
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                parent.onInterrupt()
                return true
            }
            if let event = NSApp.currentEvent,
               event.modifierFlags.contains(.control),
               let chars = event.charactersIgnoringModifiers?.lowercased() {
                if chars == "c" {
                    parent.onInterrupt()
                    return true
                }
                if chars == "l" {
                    parent.onClear()
                    return true
                }
            }
            return false
        }
    }
}

// MARK: - 7. Timer & Quick Utilities

struct TimerUtilitiesTabView: View {
    @ObservedObject var utilities: UtilitiesManager

    var body: some View {
        HStack(spacing: 10) {
            // Timer Card
            HStack(spacing: 16) {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.12), lineWidth: 5.5)
                    Circle()
                        .trim(from: 0, to: utilities.isTimerActive ? (1.0 - utilities.timerProgress) : 1.0)
                        .stroke(
                            TnotchPalette.amber.opacity(0.88),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                    Text(TelemetryFormatter.formatCountdown(utilities.timerRemainingSeconds))
                        .font(.system(size: 16.5, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.95))
                }
                .frame(width: 88, height: 88)

                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 6) {
                        ForEach(TimerPreset.defaults) { preset in
                            Button(preset.id) {
                                utilities.startTimer(seconds: preset.durationSeconds, label: preset.label)
                            }
                            .buttonStyle(TnotchSpringButtonStyle())
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.88))
                            .padding(.horizontal, 8.5)
                            .padding(.vertical, 4.5)
                            .background(Color.white.opacity(0.09), in: Capsule())
                        }
                    }

                    HStack(spacing: 8) {
                        Button(utilities.isTimerRunning ? "Pause" : (utilities.isTimerActive ? "Resume" : "Start")) {
                            utilities.toggleTimerPause()
                        }
                        .buttonStyle(TnotchSpringButtonStyle())
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.black.opacity(0.92))
                        .padding(.horizontal, 13)
                        .padding(.vertical, 5.5)
                        .background(Color.white.opacity(0.88), in: Capsule())

                        Button("+1m") {
                            utilities.addMinute()
                        }
                        .buttonStyle(TnotchSpringButtonStyle())
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.88))
                        .padding(.horizontal, 9.5)
                        .padding(.vertical, 5.5)
                        .background(Color.white.opacity(0.10), in: Capsule())

                        Button("Reset") {
                            utilities.resetTimer()
                        }
                        .buttonStyle(TnotchSpringButtonStyle())
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.68))
                        .padding(.horizontal, 9.5)
                        .padding(.vertical, 5.5)
                        .background(Color.white.opacity(0.07), in: Capsule())
                    }
                }
            }
            .padding(13)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .notchGlassCard(cornerRadius: 14)

            // Right: Keep Awake & Clean Modes
            VStack(spacing: 7) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("Keep Awake", systemImage: "cup.and.saucer.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(utilities.isKeepAwakeActive ? TnotchPalette.amber : .white.opacity(0.90))
                        Spacer()
                        if utilities.isKeepAwakeActive {
                            Text(utilities.keepAwakeRemainingSeconds.map(TelemetryFormatter.formatCountdown) ?? "∞")
                                .font(.system(size: 10, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(TnotchPalette.amber)
                        }
                    }

                    HStack(spacing: 5) {
                        ForEach(KeepAwakeDuration.allCases) { dur in
                            let selected = utilities.isKeepAwakeActive && utilities.keepAwakeDuration == dur
                            Button(dur == .indefinite ? "∞" : dur.rawValue) {
                                if selected {
                                    utilities.disableKeepAwake()
                                } else {
                                    utilities.enableKeepAwake(duration: dur)
                                }
                            }
                            .buttonStyle(TnotchSpringButtonStyle())
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(selected ? .black.opacity(0.92) : .white.opacity(0.80))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(selected ? Color.white.opacity(0.86) : Color.white.opacity(0.08), in: Capsule())
                        }
                    }

                    if let clockTimer = utilities.mirroredClockTimer {
                        HStack(spacing: 5) {
                            Image(systemName: "clock.fill")
                                .font(.system(size: 9.5))
                                .foregroundStyle(TnotchPalette.ice)
                            Text("\(clockTimer.title): \(TelemetryFormatter.formatCountdown(clockTimer.remainingSeconds))")
                                .font(.system(size: 10, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.75))
                                .lineLimit(1)
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .notchGlassCard(cornerRadius: 13)

                HStack(spacing: 7) {
                    Button {
                        utilities.activateCleanScreen()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles.rectangle.stack")
                                .font(.system(size: 10.5))
                                .foregroundStyle(TnotchPalette.ice)
                            Text("Screen")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity)
                        .notchGlassCard(cornerRadius: 12)
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                    .help("Clean Screen Mode (black out displays)")

                    Button {
                        utilities.toggleCleanKeyboard()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: utilities.isKeyboardCleanActive ? "keyboard.badge.ellipsis" : "keyboard")
                                .font(.system(size: 10.5))
                                .foregroundStyle(utilities.isKeyboardCleanActive ? TnotchPalette.amber : TnotchPalette.sage)
                            Text(utilities.isKeyboardCleanActive ? "Unlock" : "Keys")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity)
                        .notchGlassCard(cornerRadius: 12)
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                    .help("Clean Keyboard Lock (ignores key presses while wiping)")
                }
            }
            .frame(width: 222)
        }
        .padding(.vertical, 2)
    }
}

struct CapsuleProgressBar: View {
    let value: Double
    let tint: Color
    var height: CGFloat = 5

    var body: some View {
        let clamped = max(0, min(1, value))
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.14))
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.85), tint],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(height, geo.size.width * CGFloat(clamped)))
            }
        }
        .frame(height: height)
    }
}
