import AppKit
import SwiftUI
import UniformTypeIdentifiers

public struct ExpandedNotchContent: View {
    @ObservedObject var coordinator: NotchCoordinator
    @ObservedObject private var systemMonitor: SystemMonitorService
    @ObservedObject private var aiMonitor: AIUsageMonitor
    @ObservedObject private var shelfStore: FileShelfStore
    @ObservedObject private var mediaController: MediaController
    @ObservedObject private var utilities: UtilitiesManager

    public init(coordinator: NotchCoordinator) {
        self.coordinator = coordinator
        self.systemMonitor = coordinator.systemMonitor
        self.aiMonitor = coordinator.aiMonitor
        self.shelfStore = coordinator.shelfStore
        self.mediaController = coordinator.mediaController
        self.utilities = coordinator.utilities
    }

    public var body: some View {
        VStack(spacing: 10) {
            headerBar
            tabBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var headerBar: some View {
        let cameraSpacerWidth: CGFloat = coordinator.metrics.hasHardwareNotch ? max(92, coordinator.metrics.cameraCoreWidth - 56) : 12
        return HStack(spacing: 0) {
            // Left header: compact tab switcher
            HStack(spacing: 3) {
                ForEach(NotchTab.allCases) { tab in
                    let isSelected = coordinator.activeTab == tab
                    Button {
                        withAnimation(coordinator.notchAnimation) {
                            coordinator.activeTab = tab
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: tab.symbolName)
                                .font(.system(size: 10.5, weight: .semibold))
                            if isSelected {
                                Text(tab == .aiUsage ? "AI" : tab.title)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                        }
                        .padding(.horizontal, isSelected ? 8 : 6)
                        .padding(.vertical, 4.5)
                        .foregroundStyle(isSelected ? .white : .white.opacity(0.55))
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? Color.white.opacity(0.16) : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                    .help(tab.title)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Center camera clearance
            Spacer()
                .frame(width: cameraSpacerWidth)

            // Right header: Keep Awake, Pin, Settings
            HStack(spacing: 6) {
                if utilities.isTimerActive {
                    Button {
                        coordinator.activeTab = .timer
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "timer")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(TelemetryFormatter.formatCountdown(utilities.timerRemainingSeconds))
                                .font(.system(size: 10, weight: .semibold))
                                .monospacedDigit()
                        }
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Color.orange.opacity(0.16), in: Capsule())
                    }
                    .buttonStyle(.plain)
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
                .buttonStyle(.plain)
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
                .buttonStyle(.plain)
                .help(coordinator.isPinned ? "Unpin Notch" : "Pin Notch Open")

                Button {
                    coordinator.onOpenSettings?()
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.72))
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .help("Tnotch Settings")
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: max(28, coordinator.metrics.collapsedHeight - 4))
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
            MediaTabView(mediaController: mediaController)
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
                coordinator.activeTab = .media
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 9) {
                        AlbumArtThumb(data: mediaController.state.artworkData, size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(mediaController.state.hasTrack ? mediaController.state.title : "Nothing Playing")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(mediaController.state.hasTrack ? mediaController.state.artist : "Apple Music · Spotify")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.white.opacity(0.6))
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }

                    Spacer(minLength: 0)

                    HStack(spacing: 12) {
                        Button { mediaController.previousTrack() } label: {
                            Image(systemName: "backward.fill").font(.system(size: 11))
                        }
                        .buttonStyle(.plain)

                        Button { mediaController.togglePlayPause() } label: {
                            Image(systemName: mediaController.state.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: 22))
                        }
                        .buttonStyle(.plain)

                        Button { mediaController.nextTrack() } label: {
                            Image(systemName: "forward.fill").font(.system(size: 11))
                        }
                        .buttonStyle(.plain)

                        Spacer()
                        MiniEqualizerBars(isPlaying: mediaController.state.isPlaying, tint: .cyan)
                    }
                    .foregroundStyle(.white.opacity(0.92))
                }
                .padding(11)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(cardBackground)
            }
            .buttonStyle(.plain)

            // Middle: System + AI Summary
            VStack(spacing: 10) {
                Button {
                    coordinator.activeTab = .system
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
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(cardBackground)
                }
                .buttonStyle(.plain)

                Button {
                    coordinator.activeTab = .aiUsage
                } label: {
                    HStack(spacing: 8) {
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
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(cardBackground)
                }
                .buttonStyle(.plain)
            }
            .frame(width: 196)

            // Right: Shelf & Timer Quick Action
            VStack(spacing: 10) {
                Button {
                    coordinator.activeTab = .shelf
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "tray.and.arrow.down.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(.cyan)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Drop Shelf")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white)
                            Text(shelfStore.items.isEmpty ? "Drag files here" : "\(shelfStore.items.count) items ready")
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.55))
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(cardBackground)
                }
                .buttonStyle(.plain)

                Button {
                    coordinator.activeTab = .timer
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: utilities.isTimerActive ? "timer" : "bolt.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(utilities.isTimerActive ? TelemetryFormatter.formatCountdown(utilities.timerRemainingSeconds) : "Focus Timer")
                                .font(.system(size: 11.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                            Text(utilities.isKeepAwakeActive ? "Keep Awake On" : "25m · Clean Screen")
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.55))
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(cardBackground)
                }
                .buttonStyle(.plain)
            }
            .frame(width: 170)
        }
        .padding(.vertical, 2)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.white.opacity(0.065))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.75)
            )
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
                .font(.system(size: 12, weight: .bold))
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
                        .foregroundStyle(.white.opacity(0.75))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(TelemetryFormatter.formatGigabytes(s.diskFreeBytes))
                        .font(.system(size: 16, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text("Free of \(TelemetryFormatter.formatGigabytes(s.diskTotalBytes))")
                        .font(.system(size: 10))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.55))
                }

                Spacer(minLength: 0)

                Divider().overlay(Color.white.opacity(0.08))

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
                            .foregroundStyle(.white.opacity(0.65))
                    } else if let adapter = s.adapterWatts {
                        Text("\(adapter)W")
                            .font(.system(size: 10.5, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.65))
                    }
                }
            }
            .padding(11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.065))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.75)
                    )
            )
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
                    .foregroundStyle(.white.opacity(0.75))
            }

            Text(primaryValue)
                .font(.system(size: 15.5, weight: .bold))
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
                .frame(height: 36)
        }
        .padding(11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.065))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.75)
                )
        )
    }
}

struct SparklineView: View {
    let values: [Double]
    let maxScale: Double
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            let pts = values.isEmpty ? [0.0, 0.0] : values
            let scale = max(1e-6, maxScale)
            let stepX = pts.count > 1 ? geo.size.width / CGFloat(pts.count - 1) : geo.size.width

            ZStack {
                Path { path in
                    for (idx, val) in pts.enumerated() {
                        let x = CGFloat(idx) * stepX
                        let clamped = max(0, min(1, val / scale))
                        let y = geo.size.height * (1.0 - CGFloat(clamped))
                        if idx == 0 {
                            path.move(to: CGPoint(x: x, y: geo.size.height))
                            path.addLine(to: CGPoint(x: x, y: y))
                        } else {
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                    path.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height))
                    path.closeSubpath()
                }
                .fill(
                    LinearGradient(
                        colors: [tint.opacity(0.32), tint.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                Path { path in
                    for (idx, val) in pts.enumerated() {
                        let x = CGFloat(idx) * stepX
                        let clamped = max(0, min(1, val / scale))
                        let y = geo.size.height * (1.0 - CGFloat(clamped))
                        if idx == 0 {
                            path.move(to: CGPoint(x: x, y: y))
                        } else {
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            }
        }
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
                        .font(.system(size: 17, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }

                Divider().frame(height: 26).overlay(Color.white.opacity(0.1))

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("5-Hour Rolling Window")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.65))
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
                            .font(.system(size: 13, weight: .bold))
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
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .help("Rescan local AI logs")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color.white.opacity(0.065))
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.75)
                    )
            )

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
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                if summary.isActiveRecently {
                    Circle().fill(Color.green).frame(width: 5.5, height: 5.5)
                }
            }

            Text(TelemetryFormatter.formatTokenCount(summary.todayTokens))
                .font(.system(size: 15, weight: .bold))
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
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.075), lineWidth: 0.75)
                )
        )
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
                .foregroundStyle(isDragTargeted ? .cyan : .white.opacity(0.75))

                Spacer()

                if !shelfStore.items.isEmpty {
                    Button("Copy Paths") {
                        shelfStore.copyAllPaths()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Color.white.opacity(0.08), in: Capsule())

                    Button("Clear") {
                        shelfStore.clear()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.red.opacity(0.9))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Color.red.opacity(0.14), in: Capsule())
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
                .buttonStyle(.plain)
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
                    .foregroundStyle(.white.opacity(0.52))
                Spacer()
                Button {
                    store.revealInFinder(item)
                } label: {
                    Image(systemName: "folder")
                        .font(.system(size: 10))
                        .foregroundStyle(.cyan)
                }
                .buttonStyle(.plain)
                .help("Reveal in Finder")

                Button {
                    store.copyPath(item)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .buttonStyle(.plain)
                .help("Copy Path")
            }
        }
        .padding(10)
        .frame(minWidth: 122, maxWidth: fillsWidth ? .infinity : 136, minHeight: 118, maxHeight: 122, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.white.opacity(0.07))
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.09), lineWidth: 0.75)
                )
        )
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

    var body: some View {
        let s = mediaController.state
        if s.hasTrack {
            HStack(spacing: 14) {
                AlbumArtThumb(data: s.artworkData, size: 114)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(s.source.rawValue.uppercased())
                            .font(.system(size: 9.5, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(.cyan)
                        Spacer()
                        MiniEqualizerBars(isPlaying: s.isPlaying, tint: .green)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.title)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text("\(s.artist)\(s.album.isEmpty ? "" : " — \(s.album)")")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                    }

                    VStack(spacing: 5) {
                        CapsuleProgressBar(value: s.progress, tint: .white, height: 4)
                        HStack {
                            Text(TelemetryFormatter.formatCountdown(s.elapsedSeconds))
                            Spacer()
                            Text(TelemetryFormatter.formatCountdown(s.durationSeconds))
                        }
                        .font(.system(size: 9.5))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.5))
                    }

                    HStack(spacing: 22) {
                        Spacer()
                        Button { mediaController.previousTrack() } label: {
                            Image(systemName: "backward.fill").font(.system(size: 15))
                        }
                        .buttonStyle(.plain)

                        Button { mediaController.togglePlayPause() } label: {
                            Image(systemName: s.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: 28))
                        }
                        .buttonStyle(.plain)

                        Button { mediaController.nextTrack() } label: {
                            Image(systemName: "forward.fill").font(.system(size: 15))
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                    .foregroundStyle(.white)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(Color.white.opacity(0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.75)
                    )
            )
        } else {
            HStack(spacing: 14) {
                AlbumArtThumb(data: nil, size: 72)
                VStack(alignment: .leading, spacing: 6) {
                    Text("No Music Playing")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("Play a track in Apple Music or Spotify to see live controls and artwork right in Tnotch.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.6))
                    HStack(spacing: 8) {
                        Button("Open Apple Music") {
                            mediaController.launchAppleMusic()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.14), in: Capsule())

                        Button("Refresh") {
                            mediaController.refresh()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.08), in: Capsule())
                    }
                }
                Spacer()
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(Color.white.opacity(0.055))
            )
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
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.24, green: 0.27, blue: 0.78), Color(red: 0.45, green: 0.16, blue: 0.62)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: size, height: size)
                Image(systemName: "music.quarternote.3")
                    .font(.system(size: size * 0.36, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
            }
        }
    }
}

// MARK: - 6. Timer & Quick Utilities

struct TimerUtilitiesTabView: View {
    @ObservedObject var utilities: UtilitiesManager

    var body: some View {
        HStack(spacing: 10) {
            // Timer Card
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.12), lineWidth: 5)
                    Circle()
                        .trim(from: 0, to: utilities.isTimerActive ? (1.0 - utilities.timerProgress) : 1.0)
                        .stroke(Color.orange, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(TelemetryFormatter.formatCountdown(utilities.timerRemainingSeconds))
                        .font(.system(size: 16, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
                .frame(width: 84, height: 84)

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        ForEach(TimerPreset.defaults) { preset in
                            Button(preset.id) {
                                utilities.startTimer(seconds: preset.durationSeconds, label: preset.label)
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.10), in: Capsule())
                        }
                    }

                    HStack(spacing: 8) {
                        Button(utilities.isTimerRunning ? "Pause" : (utilities.isTimerActive ? "Resume" : "Start")) {
                            utilities.toggleTimerPause()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Color.orange, in: Capsule())

                        Button("+1m") {
                            utilities.addMinute()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.10), in: Capsule())

                        Button("Reset") {
                            utilities.resetTimer()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.65))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.07), in: Capsule())
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.065))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.75)
                    )
            )

            // Right: Keep Awake & Clean Screen
            VStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("Keep Awake", systemImage: "cup.and.saucer.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(utilities.isKeepAwakeActive ? .orange : .white)
                        Spacer()
                        if utilities.isKeepAwakeActive {
                            Text(utilities.keepAwakeRemainingSeconds.map(TelemetryFormatter.formatCountdown) ?? "∞")
                                .font(.system(size: 10, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(.orange)
                        }
                    }

                    HStack(spacing: 4) {
                        ForEach(KeepAwakeDuration.allCases) { dur in
                            let selected = utilities.isKeepAwakeActive && utilities.keepAwakeDuration == dur
                            Button(dur == .indefinite ? "∞" : dur.rawValue) {
                                if selected {
                                    utilities.disableKeepAwake()
                                } else {
                                    utilities.enableKeepAwake(duration: dur)
                                }
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(selected ? .black : .white.opacity(0.82))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(selected ? Color.orange : Color.white.opacity(0.09), in: Capsule())
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(Color.white.opacity(0.065))
                )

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
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.white.opacity(0.065))
                    )
                }
                .buttonStyle(.plain)
            }
            .frame(width: 210)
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
