import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Glass & Motion Primitives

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
                                (accent ?? Color.white).opacity(accent == nil ? 0.092 : 0.11),
                                Color.white.opacity(0.036)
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
                                        Color.white.opacity(0.17),
                                        Color.white.opacity(0.045)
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
    @ObservedObject private var systemMonitor: SystemMonitorService
    @ObservedObject private var aiMonitor: AIUsageMonitor
    @ObservedObject private var shelfStore: FileShelfStore
    @ObservedObject private var mediaController: MediaController
    @ObservedObject private var terminalService: TerminalSessionService
    @ObservedObject private var utilities: UtilitiesManager
    @Namespace private var tabNamespace

    public init(coordinator: NotchCoordinator) {
        self.coordinator = coordinator
        self.systemMonitor = coordinator.systemMonitor
        self.aiMonitor = coordinator.aiMonitor
        self.shelfStore = coordinator.shelfStore
        self.mediaController = coordinator.mediaController
        self.terminalService = coordinator.terminalService
        self.utilities = coordinator.utilities
    }

    public var body: some View {
        VStack(spacing: 10) {
            headerBar
            tabBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .id(coordinator.activeTab)
                .transition(
                    .asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.985, anchor: .top)),
                        removal: .opacity
                    )
                )
        }
        .animation(coordinator.tabSwitchAnimation, value: coordinator.activeTab)
    }

    private var headerBar: some View {
        let cameraSpacerWidth: CGFloat = coordinator.metrics.hasHardwareNotch ? max(84, coordinator.metrics.cameraCoreWidth - 76) : 12
        return HStack(spacing: 0) {
            // Left header: fluid matchedGeometryEffect tab switcher
            HStack(spacing: 2) {
                ForEach(NotchTab.allCases) { tab in
                    let isSelected = coordinator.activeTab == tab
                    Button {
                        withAnimation(coordinator.tabSwitchAnimation) {
                            coordinator.activeTab = tab
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: tab.symbolName)
                                .font(.system(size: 10.5, weight: .semibold))
                            if isSelected {
                                Text(compactTabLabel(tab))
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .fixedSize(horizontal: true, vertical: false)
                                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
                            }
                        }
                        .padding(.horizontal, isSelected ? 8.5 : 6)
                        .padding(.vertical, 4.5)
                        .foregroundStyle(isSelected ? .white : .white.opacity(0.54))
                        .background {
                            if isSelected {
                                Capsule(style: .continuous)
                                    .fill(Color.white.opacity(0.17))
                                    .overlay(
                                        Capsule(style: .continuous)
                                            .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.6)
                                    )
                                    .matchedGeometryEffect(id: "ActiveTabPill", in: tabNamespace)
                            }
                        }
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                    .help(tab.title)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Center camera clearance
            Spacer()
                .frame(width: cameraSpacerWidth)

            // Right header: Timer chip, Keep Awake, Pin, Settings
            HStack(spacing: 6) {
                if utilities.isTimerActive {
                    Button {
                        withAnimation(coordinator.tabSwitchAnimation) {
                            coordinator.activeTab = .timer
                        }
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: "timer")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(TelemetryFormatter.formatCountdown(utilities.timerRemainingSeconds))
                                .font(.system(size: 10, weight: .semibold))
                                .monospacedDigit()
                        }
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 4)
                        .background(Color.orange.opacity(0.16), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.orange.opacity(0.28), lineWidth: 0.6))
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                }

                Button {
                    utilities.toggleKeepAwake()
                } label: {
                    Image(systemName: utilities.isKeepAwakeActive ? "cup.and.saucer.fill" : "cup.and.saucer")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(utilities.isKeepAwakeActive ? .orange : .white.opacity(0.62))
                        .frame(width: 24, height: 24)
                        .background(
                            Circle().fill(utilities.isKeepAwakeActive ? Color.orange.opacity(0.18) : Color.white.opacity(0.08))
                        )
                }
                .buttonStyle(TnotchSpringButtonStyle())
                .help(utilities.isKeepAwakeActive ? "Keep Awake Active" : "Keep Mac Awake")

                Button {
                    coordinator.isPinned.toggle()
                } label: {
                    Image(systemName: coordinator.isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(coordinator.isPinned ? .cyan : .white.opacity(0.62))
                        .frame(width: 24, height: 24)
                        .background(
                            Circle().fill(coordinator.isPinned ? Color.cyan.opacity(0.18) : Color.white.opacity(0.08))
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
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: max(28, coordinator.metrics.collapsedHeight - 4))
    }

    private func compactTabLabel(_ tab: NotchTab) -> String {
        switch tab {
        case .aiUsage: return "AI"
        case .terminal: return "Term"
        default: return tab.title
        }
    }

    @ViewBuilder
    private var tabBody: some View {
        switch coordinator.activeTab {
        case .overview:
            OverviewTabView(coordinator: coordinator)
        case .system:
            SystemTabView(systemMonitor: systemMonitor)
        case .aiUsage:
            AIUsageTabView(aiMonitor: aiMonitor)
        case .shelf:
            ShelfTabView(shelfStore: shelfStore, isDragTargeted: coordinator.isDragTargeted)
        case .media:
            MediaTabView(mediaController: mediaController, isDemoMode: coordinator.isDemoMode)
        case .terminal:
            TerminalTabView(terminalService: terminalService, isDemoMode: coordinator.isDemoMode)
        case .timer:
            TimerUtilitiesTabView(utilities: utilities)
        }
    }
}

// MARK: - 1. Overview Bento

struct OverviewTabView: View {
    @ObservedObject var coordinator: NotchCoordinator
    @ObservedObject private var systemMonitor: SystemMonitorService
    @ObservedObject private var aiMonitor: AIUsageMonitor
    @ObservedObject private var mediaController: MediaController
    @ObservedObject private var shelfStore: FileShelfStore
    @ObservedObject private var utilities: UtilitiesManager

    init(coordinator: NotchCoordinator) {
        self.coordinator = coordinator
        self.systemMonitor = coordinator.systemMonitor
        self.aiMonitor = coordinator.aiMonitor
        self.mediaController = coordinator.mediaController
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
                        CapsuleProgressBar(value: mediaController.state.progress, tint: .indigo, height: 3.5)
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
                        MiniEqualizerBars(isPlaying: mediaController.state.isPlaying, tint: .cyan, animate: !coordinator.isDemoMode)
                    }
                    .foregroundStyle(.white.opacity(0.92))
                }
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .notchGlassCard(cornerRadius: 15, accent: mediaController.state.isPlaying ? .indigo : nil)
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
                            tint: .cyan
                        )
                        MetricMiniPill(
                            label: "MEM",
                            value: TelemetryFormatter.formatPercent(systemMonitor.snapshot.memoryPercent),
                            tint: .mint
                        )
                        MetricMiniPill(
                            label: "NET ↓",
                            value: TelemetryFormatter.formatCompactSpeed(systemMonitor.snapshot.downloadBytesPerSec),
                            tint: .indigo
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
                        Image(systemName: "brain.head.profile")
                            .font(.system(size: 13))
                            .foregroundStyle(.purple)
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text("AI 5h")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.65))
                                Spacer()
                                Text(TelemetryFormatter.formatTokenCount(aiMonitor.snapshot.totalFiveHourTokens))
                                    .font(.system(size: 11, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                            }
                            CapsuleProgressBar(
                                value: aiMonitor.snapshot.fiveHourProgress,
                                tint: .purple,
                                height: 5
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

            // Right: Shelf + Quick Terminal
            VStack(spacing: 10) {
                Button {
                    withAnimation(coordinator.tabSwitchAnimation) {
                        coordinator.activeTab = .shelf
                    }
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: "tray.and.arrow.down.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(.cyan)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Drop Shelf")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.white)
                            Text(shelfStore.items.isEmpty ? "Drag files here" : "\(shelfStore.items.count) items staged")
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.55))
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .notchGlassCard(cornerRadius: 14)
                }
                .buttonStyle(TnotchSpringButtonStyle())

                Button {
                    withAnimation(coordinator.tabSwitchAnimation) {
                        coordinator.activeTab = .terminal
                    }
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: "terminal.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(.mint)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Quick Terminal")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.white)
                            Text(coordinator.terminalService.displayDirectory)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.55))
                                .lineLimit(1)
                                .truncationMode(.head)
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
            .frame(width: 184)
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
            TelemetryDetailCard(
                title: "CPU Load",
                icon: "cpu",
                tint: .cyan,
                primaryValue: TelemetryFormatter.formatPercent(s.cpuPercent),
                subtitle: String(format: "Usr %.0f%% · Sys %.0f%%", s.userCPUPercent, s.systemCPUPercent),
                history: systemMonitor.cpuHistory,
                maxScale: 100
            )

            TelemetryDetailCard(
                title: "Memory",
                icon: "memorychip",
                tint: .mint,
                primaryValue: TelemetryFormatter.formatMemoryGiB(s.memoryUsedBytes),
                subtitle: "\(TelemetryFormatter.formatPercent(s.memoryPercent)) · \(s.memoryPressure.rawValue)",
                history: systemMonitor.memoryHistory,
                maxScale: 100
            )

            TelemetryDetailCard(
                title: "Network",
                icon: "network",
                tint: .indigo,
                primaryValue: "↓ \(TelemetryFormatter.formatBytesPerSecond(s.downloadBytesPerSec))",
                subtitle: "↑ \(TelemetryFormatter.formatBytesPerSecond(s.uploadBytesPerSec))",
                history: systemMonitor.downloadHistory,
                maxScale: max(1024 * 512, systemMonitor.downloadHistory.max() ?? 1024 * 512)
            )

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "internaldrive.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.orange)
                    Text("Storage & Power")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.78))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(TelemetryFormatter.formatGigabytes(s.diskFreeBytes))
                        .font(.system(size: 16.5, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text("Free of \(TelemetryFormatter.formatGigabytes(s.diskTotalBytes))")
                        .font(.system(size: 10))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.55))
                }

                Spacer(minLength: 0)

                Divider().overlay(Color.white.opacity(0.09))

                HStack(spacing: 6) {
                    Image(systemName: s.isCharging || s.isPluggedIn ? "bolt.fill" : "battery.100")
                        .font(.system(size: 10.5))
                        .foregroundStyle(s.isCharging || s.isPluggedIn ? .green : .white.opacity(0.75))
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

    var body: some View {
        let snap = aiMonitor.snapshot
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Today Total")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.58))
                    Text(TelemetryFormatter.formatTokenCount(snap.totalTodayTokens))
                        .font(.system(size: 17.5, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }

                Divider().frame(height: 26).overlay(Color.white.opacity(0.1))

                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("5-Hour Rolling Window")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.68))
                        Spacer()
                        Text("\(TelemetryFormatter.formatTokenCount(snap.totalFiveHourTokens)) / \(TelemetryFormatter.formatTokenCount(snap.fiveHourBudget))")
                            .font(.system(size: 10.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.purple)
                    }
                    CapsuleProgressBar(
                        value: snap.fiveHourProgress,
                        tint: snap.fiveHourProgress > 0.85 ? .orange : .purple,
                        height: 6
                    )
                }

                Divider().frame(height: 26).overlay(Color.white.opacity(0.1))

                VStack(alignment: .trailing, spacing: 2) {
                    Text("Window Reset")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.58))
                    if let reset = snap.nextResetCountdown {
                        Text(TelemetryFormatter.formatCountdown(reset))
                            .font(.system(size: 13.5, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(.orange)
                    } else {
                        Text("Ready")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.green)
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
                .help("Rescan local AI logs")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .notchGlassCard(cornerRadius: 14)

            HStack(spacing: 8) {
                ForEach(snap.providers) { summary in
                    AIProviderCard(summary: summary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

struct AIProviderCard: View {
    let summary: AIProviderUsageSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: summary.provider.symbolName)
                    .font(.system(size: 10.5))
                    .foregroundStyle(providerColor)
                Text(summary.provider.shortName)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                if summary.isActiveRecently {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 6, height: 6)
                        .shadow(color: .green.opacity(0.7), radius: 4)
                }
            }

            Text(TelemetryFormatter.formatTokenCount(summary.todayTokens))
                .font(.system(size: 16, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(.white)

            Text("5h: \(TelemetryFormatter.formatTokenCount(summary.fiveHourTokens))")
                .font(.system(size: 10))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.62))

            Spacer(minLength: 0)

            Text(summary.latestModel ?? "Idle")
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .notchGlassCard(cornerRadius: 13)
    }

    private var providerColor: Color {
        switch summary.provider {
        case .claude: return .orange
        case .codex: return .mint
        case .orca: return .cyan
        case .gemini: return .indigo
        }
    }
}

// MARK: - 4. File Drop Shelf

struct ShelfTabView: View {
    @ObservedObject var shelfStore: FileShelfStore
    let isDragTargeted: Bool

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Label(
                    shelfStore.items.isEmpty ? "Drop files onto the notch to stage them" : "\(shelfStore.items.count) staged item(s) — drag out to any app",
                    systemImage: isDragTargeted ? "arrow.down.doc.fill" : "tray.and.arrow.down.fill"
                )
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(isDragTargeted ? .cyan : .white.opacity(0.78))

                Spacer()

                if !shelfStore.items.isEmpty {
                    Button("Copy Paths") {
                        shelfStore.copyAllPaths()
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.82))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.09), in: Capsule())

                    Button("Clear") {
                        shelfStore.clear()
                    }
                    .buttonStyle(TnotchSpringButtonStyle())
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.red.opacity(0.92))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.red.opacity(0.16), in: Capsule())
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
            } else if shelfStore.items.count <= 4 {
                HStack(spacing: 8) {
                    ForEach(shelfStore.items) { item in
                        ShelfFileCard(item: item, store: shelfStore, fillsWidth: true)
                    }
                    if shelfStore.items.count < 4 {
                        Spacer(minLength: 0)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(shelfStore.items) { item in
                            ShelfFileCard(item: item, store: shelfStore, fillsWidth: false)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.vertical, 2)
    }
}

struct ShelfFileCard: View {
    let item: ShelfFileItem
    @ObservedObject var store: FileShelfStore
    var fillsWidth: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                Image(nsImage: iconForItem)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 28, height: 28)
                Spacer()
                Button {
                    store.remove(item)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .buttonStyle(TnotchSpringButtonStyle())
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
                    store.revealInFinder(item)
                } label: {
                    Image(systemName: "folder")
                        .font(.system(size: 10))
                        .foregroundStyle(.cyan)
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
        .notchGlassCard(cornerRadius: 13)
        .onDrag {
            NSItemProvider(object: item.url as NSURL)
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
    var isDemoMode: Bool = false

    var body: some View {
        let s = mediaController.state
        if s.hasTrack {
            HStack(spacing: 16) {
                AlbumArtThumb(data: s.artworkData, size: 122)

                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Text(s.source.rawValue.uppercased())
                            .font(.system(size: 9.5, weight: .bold))
                            .tracking(0.9)
                            .foregroundStyle(.cyan)
                        Spacer()
                        MiniEqualizerBars(isPlaying: s.isPlaying, tint: .green, animate: !isDemoMode)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.title)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text("\(s.artist)\(s.album.isEmpty ? "" : " — \(s.album)")")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                    }

                    VStack(spacing: 5) {
                        CapsuleProgressBar(value: s.progress, tint: .white, height: 4.5)
                        HStack {
                            Text(TelemetryFormatter.formatCountdown(s.elapsedSeconds))
                            Spacer()
                            Text(TelemetryFormatter.formatCountdown(s.durationSeconds))
                        }
                        .font(.system(size: 9.5))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.52))
                    }

                    HStack(spacing: 24) {
                        Spacer()
                        Button { mediaController.previousTrack() } label: {
                            Image(systemName: "backward.fill").font(.system(size: 15))
                        }
                        .buttonStyle(TnotchSpringButtonStyle())

                        Button { mediaController.togglePlayPause() } label: {
                            Image(systemName: s.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: 30))
                        }
                        .buttonStyle(TnotchSpringButtonStyle())

                        Button { mediaController.nextTrack() } label: {
                            Image(systemName: "forward.fill").font(.system(size: 15))
                        }
                        .buttonStyle(TnotchSpringButtonStyle())
                        Spacer()
                    }
                    .foregroundStyle(.white)
                }
            }
            .padding(13)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .notchGlassCard(cornerRadius: 15, accent: .indigo)
        } else {
            HStack(spacing: 16) {
                AlbumArtThumb(data: nil, size: 78)
                VStack(alignment: .leading, spacing: 6) {
                    Text("No Music Playing")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("Play a track in Apple Music or Spotify to see live controls and artwork right in Tnotch.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.62))
                    HStack(spacing: 8) {
                        Button("Open Apple Music") {
                            mediaController.launchAppleMusic()
                        }
                        .buttonStyle(TnotchSpringButtonStyle())
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.15), in: Capsule())

                        Button("Refresh") {
                            mediaController.refresh()
                        }
                        .buttonStyle(TnotchSpringButtonStyle())
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.78))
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
                            colors: [Color(red: 0.25, green: 0.29, blue: 0.84), Color(red: 0.48, green: 0.17, blue: 0.65)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: size, height: size)
                Image(systemName: "music.quarternote.3")
                    .font(.system(size: size * 0.36, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.94))
            }
            .shadow(color: Color.indigo.opacity(0.35), radius: 10, y: 4)
        }
    }
}

// MARK: - 6. Embedded Interactive Terminal

struct TerminalTabView: View {
    @ObservedObject var terminalService: TerminalSessionService
    var isDemoMode: Bool = false

    var body: some View {
        VStack(spacing: 6) {
            // Terminal Toolbar
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(terminalService.isRunning ? Color.mint : Color.white.opacity(0.35))
                        .frame(width: 6.5, height: 6.5)
                        .shadow(color: terminalService.isRunning ? .mint.opacity(0.75) : .clear, radius: 4)
                    Text("zsh")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                    Text(terminalService.displayDirectory)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.cyan.opacity(0.9))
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
                    TerminalQuickChip("^C", tint: .orange) {
                        terminalService.sendInterrupt()
                    }
                    TerminalQuickChip("Copy") {
                        let pb = NSPasteboard.general
                        pb.clearContents()
                        pb.setString(terminalService.allOutputText(), forType: .string)
                    }
                    TerminalQuickChip("Clear") {
                        terminalService.sendClear()
                    }
                    TerminalQuickChip("New") {
                        terminalService.startSession()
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
                    .foregroundStyle(.mint)

                if isDemoMode {
                    Text("open build/Tnotch.app")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.92))
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color.mint)
                        .frame(width: 6.5, height: 13)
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
                            .foregroundStyle(.black)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.mint, in: Capsule())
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
        .notchGlassCard(cornerRadius: 14, accent: .mint)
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
        case .normal, .white, .brightWhite: return .white
        case .black, .brightBlack: return Color.white.opacity(0.45)
        case .red, .brightRed: return Color(red: 1.0, green: 0.42, blue: 0.42)
        case .green, .brightGreen: return Color(red: 0.36, green: 0.92, blue: 0.58)
        case .yellow, .brightYellow: return Color(red: 1.0, green: 0.80, blue: 0.34)
        case .blue, .brightBlue: return Color(red: 0.42, green: 0.68, blue: 1.0)
        case .magenta, .brightMagenta: return Color(red: 0.84, green: 0.54, blue: 1.0)
        case .cyan, .brightCyan: return Color(red: 0.36, green: 0.88, blue: 0.98)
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
                            AngularGradient(colors: [.orange, .yellow, .orange], center: .center),
                            style: StrokeStyle(lineWidth: 5.5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                    Text(TelemetryFormatter.formatCountdown(utilities.timerRemainingSeconds))
                        .font(.system(size: 16.5, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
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
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(.horizontal, 8.5)
                            .padding(.vertical, 4.5)
                            .background(Color.white.opacity(0.11), in: Capsule())
                        }
                    }

                    HStack(spacing: 8) {
                        Button(utilities.isTimerRunning ? "Pause" : (utilities.isTimerActive ? "Resume" : "Start")) {
                            utilities.toggleTimerPause()
                        }
                        .buttonStyle(TnotchSpringButtonStyle())
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 5.5)
                        .background(Color.orange, in: Capsule())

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

            // Right: Keep Awake & Clean Screen
            VStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Label("Keep Awake", systemImage: "cup.and.saucer.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(utilities.isKeepAwakeActive ? .orange : .white)
                        Spacer()
                        if utilities.isKeepAwakeActive {
                            Text(utilities.keepAwakeRemainingSeconds.map(TelemetryFormatter.formatCountdown) ?? "∞")
                                .font(.system(size: 10.5, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(.orange)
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
                            .foregroundStyle(selected ? .black : .white.opacity(0.84))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4.5)
                            .background(selected ? Color.orange : Color.white.opacity(0.09), in: Capsule())
                        }
                    }
                }
                .padding(11)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .notchGlassCard(cornerRadius: 13)

                Button {
                    utilities.activateCleanScreen()
                } label: {
                    HStack {
                        Image(systemName: "sparkles.rectangle.stack")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.cyan)
                        Text("Clean Screen Mode")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .notchGlassCard(cornerRadius: 12)
                }
                .buttonStyle(TnotchSpringButtonStyle())
            }
            .frame(width: 218)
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
