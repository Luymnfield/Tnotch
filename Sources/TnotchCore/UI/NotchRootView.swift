import AppKit
import SwiftUI

public struct NotchRootView: View {
    @ObservedObject public var coordinator: NotchCoordinator
    @ObservedObject private var settings: TnotchSettings
    @ObservedObject private var systemMonitor: SystemMonitorService
    @ObservedObject private var aiMonitor: AIUsageMonitor
    @ObservedObject private var shelfStore: FileShelfStore
    @ObservedObject private var mediaController: MediaController
    @ObservedObject private var utilities: UtilitiesManager

    public init(coordinator: NotchCoordinator) {
        self.coordinator = coordinator
        self.settings = coordinator.settings
        self.systemMonitor = coordinator.systemMonitor
        self.aiMonitor = coordinator.aiMonitor
        self.shelfStore = coordinator.shelfStore
        self.mediaController = coordinator.mediaController
        self.utilities = coordinator.utilities
    }

    public var body: some View {
        let metrics = coordinator.metrics
        let activeWidth = coordinator.isExpanded ? metrics.expandedWidth : metrics.collapsedWidth
        let activeHeight = coordinator.isExpanded ? metrics.expandedHeight : metrics.collapsedHeight
        let earRadius: CGFloat = metrics.isTopFlush ? (coordinator.isExpanded ? 16 : 10) : 0
        let bottomRadius: CGFloat = coordinator.isExpanded ? 26 : (metrics.isTopFlush ? 14 : 17)

        ZStack(alignment: .top) {
            Color.clear

            ZStack(alignment: .top) {
                NotchSilhouetteShape(
                    topEarRadius: earRadius,
                    bottomCornerRadius: bottomRadius,
                    isTopFlush: metrics.isTopFlush
                )
                .fill(Color.black)
                .overlay(alignment: .top) {
                    ambientHeaderGlow(width: activeWidth, height: activeHeight)
                        .clipShape(
                            NotchSilhouetteShape(
                                topEarRadius: earRadius,
                                bottomCornerRadius: bottomRadius,
                                isTopFlush: metrics.isTopFlush
                            )
                        )
                }
                .overlay {
                    NotchSilhouetteShape(
                        topEarRadius: earRadius,
                        bottomCornerRadius: bottomRadius,
                        isTopFlush: metrics.isTopFlush
                    )
                    .strokeBorder(
                        LinearGradient(
                            colors: borderColors,
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: coordinator.isDragTargeted ? 1.5 : 0.9
                    )
                }
                .shadow(
                    color: .black.opacity(coordinator.isExpanded ? 0.62 : (metrics.isTopFlush ? 0.0 : 0.36)),
                    radius: coordinator.isExpanded ? 26 : 10,
                    x: 0,
                    y: coordinator.isExpanded ? 14 : 4
                )

                if coordinator.isExpanded {
                    ExpandedNotchContent(coordinator: coordinator)
                        .padding(.horizontal, earRadius + 14)
                        .padding(.top, 5)
                        .padding(.bottom, 13)
                        .transition(
                            .asymmetric(
                                insertion: .opacity.combined(with: .scale(scale: 0.965, anchor: .top)),
                                removal: .opacity
                            )
                        )
                } else {
                    CollapsedNotchContent(coordinator: coordinator)
                        .padding(.horizontal, earRadius + 6)
                        .transition(.opacity)
                }
            }
            .frame(width: activeWidth, height: activeHeight, alignment: .top)
            .padding(.top, metrics.topMargin)
            .contentShape(
                NotchSilhouetteShape(
                    topEarRadius: earRadius,
                    bottomCornerRadius: bottomRadius,
                    isTopFlush: metrics.isTopFlush
                )
            )
            .onTapGesture {
                if !coordinator.isExpanded {
                    coordinator.expand()
                }
            }
        }
        .frame(
            width: metrics.containerWindowFrame.width,
            height: metrics.containerWindowFrame.height,
            alignment: .top
        )
        .animation(coordinator.notchAnimation, value: coordinator.isExpanded)
        .animation(coordinator.tabSwitchAnimation, value: coordinator.activeTab)
        .animation(.spring(response: 0.24, dampingFraction: 0.8), value: coordinator.isDragTargeted)
    }

    private var borderColors: [Color] {
        if coordinator.isDragTargeted {
            return [Color(red: 0.56, green: 0.74, blue: 0.86).opacity(0.75), Color.white.opacity(0.22)]
        }
        if coordinator.isExpanded {
            return [Color.white.opacity(0.14), Color.white.opacity(0.04)]
        }
        return [Color.white.opacity(0.09), Color.white.opacity(0.025)]
    }

    @ViewBuilder
    private func ambientHeaderGlow(width: CGFloat, height: CGFloat) -> some View {
        if coordinator.isDragTargeted {
            RadialGradient(
                colors: [Color(red: 0.56, green: 0.74, blue: 0.86).opacity(0.14), .clear],
                center: .bottom,
                startRadius: 10,
                endRadius: width * 0.62
            )
            .frame(width: width, height: height)
        } else if coordinator.isExpanded && coordinator.activeTab == .terminal {
            RadialGradient(
                colors: [Color(red: 0.52, green: 0.78, blue: 0.68).opacity(0.06), .clear],
                center: .top,
                startRadius: 10,
                endRadius: width * 0.68
            )
            .frame(width: width, height: height)
        } else if coordinator.isExpanded && mediaController.state.isPlaying {
            RadialGradient(
                colors: [Color(red: 0.48, green: 0.58, blue: 0.82).opacity(0.09), .clear],
                center: .topLeading,
                startRadius: 8,
                endRadius: width * 0.68
            )
            .frame(width: width, height: height)
        } else if coordinator.isExpanded && utilities.isKeepAwakeActive {
            RadialGradient(
                colors: [Color(red: 0.84, green: 0.68, blue: 0.44).opacity(0.06), .clear],
                center: .topTrailing,
                startRadius: 8,
                endRadius: width * 0.52
            )
            .frame(width: width, height: height)
        } else if coordinator.isExpanded {
            RadialGradient(
                colors: [Color.white.opacity(0.035), .clear],
                center: .top,
                startRadius: 4,
                endRadius: width * 0.56
            )
            .frame(width: width, height: height)
        }
    }
}

// MARK: - Collapsed Wings

struct CollapsedNotchContent: View {
    @ObservedObject var coordinator: NotchCoordinator
    @ObservedObject private var settings: TnotchSettings
    @ObservedObject private var systemMonitor: SystemMonitorService
    @ObservedObject private var aiMonitor: AIUsageMonitor
    @ObservedObject private var shelfStore: FileShelfStore
    @ObservedObject private var mediaController: MediaController
    @ObservedObject private var utilities: UtilitiesManager

    init(coordinator: NotchCoordinator) {
        self.coordinator = coordinator
        self.settings = coordinator.settings
        self.systemMonitor = coordinator.systemMonitor
        self.aiMonitor = coordinator.aiMonitor
        self.shelfStore = coordinator.shelfStore
        self.mediaController = coordinator.mediaController
        self.utilities = coordinator.utilities
    }

    var body: some View {
        let m = coordinator.metrics
        HStack(spacing: 0) {
            leftWing
                .frame(width: m.leftWingWidth, height: m.collapsedHeight, alignment: .leading)

            // Hardware camera housing / center spacer — strictly protected from overlap
            Color.clear
                .frame(width: m.cameraCoreWidth, height: m.collapsedHeight)

            rightWing
                .frame(width: m.rightWingWidth, height: m.collapsedHeight, alignment: .trailing)
        }
        .frame(height: m.collapsedHeight)
    }

    @ViewBuilder
    private var leftWing: some View {
        let isMinimal = settings.layoutStyle == .minimalistic || settings.wingMode == .minimal
        if isMinimal {
            HStack(spacing: 6) {
                Circle()
                    .fill(statusDotColor)
                    .frame(width: 6, height: 6)
                if mediaController.state.isPlaying {
                    MiniEqualizerBars(isPlaying: true, tint: Color(red: 0.56, green: 0.74, blue: 0.86), animate: !coordinator.isDemoMode)
                }
            }
            .padding(.leading, 4)
        } else {
            switch settings.wingMode {
            case .smart:
                if mediaController.state.hasTrack {
                    HStack(spacing: 6) {
                        MiniArtworkOrBadge(data: mediaController.state.artworkData)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(mediaController.state.title)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.92))
                                .lineLimit(1)
                            Text(mediaController.state.artist)
                                .font(.system(size: 9))
                                .foregroundStyle(.white.opacity(0.52))
                                .lineLimit(1)
                        }
                    }
                    .padding(.leading, 2)
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "cpu")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Color(red: 0.56, green: 0.74, blue: 0.86))
                        Text(TelemetryFormatter.formatPercent(systemMonitor.snapshot.cpuPercent))
                            .font(.system(size: 11, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.90))
                        Text("MEM \(TelemetryFormatter.formatPercent(systemMonitor.snapshot.memoryPercent))")
                            .font(.system(size: 9.5, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.52))
                            .lineLimit(1)
                    }
                    .padding(.leading, 2)
                }
            case .telemetry:
                HStack(spacing: 5) {
                    Image(systemName: "cpu")
                        .font(.system(size: 10))
                        .foregroundStyle(Color(red: 0.56, green: 0.74, blue: 0.86))
                    Text(TelemetryFormatter.formatPercent(systemMonitor.snapshot.cpuPercent))
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.92))
                    Text("·")
                        .foregroundStyle(.white.opacity(0.32))
                    Text(TelemetryFormatter.formatPercent(systemMonitor.snapshot.memoryPercent))
                        .font(.system(size: 10.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Color(red: 0.52, green: 0.78, blue: 0.68))
                }
                .padding(.leading, 2)
            case .aiFocus:
                let active = aiMonitor.snapshot.primaryActiveProvider
                HStack(spacing: 5) {
                    Image(systemName: active?.provider.symbolName ?? "sparkles")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color(red: 0.66, green: 0.64, blue: 0.84))
                    Text(active?.provider.shortName ?? "AI")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                    Text(TelemetryFormatter.formatTokenCount(aiMonitor.snapshot.totalTodayTokens))
                        .font(.system(size: 10.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.60))
                }
                .padding(.leading, 2)
            case .minimal:
                EmptyView()
            }
        }
    }

    @ViewBuilder
    private var rightWing: some View {
        let isMinimal = settings.layoutStyle == .minimalistic || settings.wingMode == .minimal
        if utilities.isTimerActive {
            HStack(spacing: 5) {
                Image(systemName: utilities.isTimerRunning ? "timer" : "pause.fill")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Color(red: 0.84, green: 0.68, blue: 0.44))
                Text(TelemetryFormatter.formatCountdown(utilities.timerRemainingSeconds))
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Color(red: 0.86, green: 0.73, blue: 0.52))
                    .lineLimit(1)
            }
            .padding(.trailing, 4)
        } else if isMinimal {
            HStack(spacing: 6) {
                if utilities.isKeepAwakeActive {
                    Image(systemName: "cup.and.saucer.fill")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Color(red: 0.84, green: 0.68, blue: 0.44))
                }
                if !shelfStore.items.isEmpty {
                    Text("\(shelfStore.items.count)")
                        .font(.system(size: 10, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color(red: 0.56, green: 0.74, blue: 0.86))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.white.opacity(0.10), in: Capsule())
                }
            }
            .padding(.trailing, 4)
        } else {
            switch settings.wingMode {
            case .smart:
                if mediaController.state.hasTrack {
                    HStack(spacing: 7) {
                        if let reset = aiMonitor.snapshot.nextResetCountdown {
                            Text(TelemetryFormatter.formatCountdown(reset))
                                .font(.system(size: 9.5, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.52))
                        }
                        MiniEqualizerBars(isPlaying: mediaController.state.isPlaying, tint: Color(red: 0.52, green: 0.78, blue: 0.68), animate: !coordinator.isDemoMode)
                    }
                    .padding(.trailing, 4)
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Color(red: 0.56, green: 0.74, blue: 0.86))
                        Text(TelemetryFormatter.formatCompactSpeed(systemMonitor.snapshot.downloadBytesPerSec))
                            .font(.system(size: 10.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.88))
                        if aiMonitor.snapshot.totalFiveHourTokens > 0 {
                            Text("· \(TelemetryFormatter.formatTokenCount(aiMonitor.snapshot.totalFiveHourTokens))")
                                .font(.system(size: 10, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(Color(red: 0.66, green: 0.64, blue: 0.84))
                        }
                    }
                    .padding(.trailing, 4)
                }
            case .telemetry:
                HStack(spacing: 6) {
                    Text("↓\(TelemetryFormatter.formatCompactSpeed(systemMonitor.snapshot.downloadBytesPerSec))")
                        .font(.system(size: 10, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color(red: 0.56, green: 0.74, blue: 0.86))
                    Text("↑\(TelemetryFormatter.formatCompactSpeed(systemMonitor.snapshot.uploadBytesPerSec))")
                        .font(.system(size: 10, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.58))
                }
                .padding(.trailing, 4)
            case .aiFocus:
                HStack(spacing: 5) {
                    Text("5h \(TelemetryFormatter.formatTokenCount(aiMonitor.snapshot.totalFiveHourTokens))")
                        .font(.system(size: 10, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.86))
                    if let reset = aiMonitor.snapshot.nextResetCountdown {
                        Text(TelemetryFormatter.formatCountdown(reset))
                            .font(.system(size: 9.5, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(Color(red: 0.84, green: 0.68, blue: 0.44))
                    }
                }
                .padding(.trailing, 4)
            case .minimal:
                EmptyView()
            }
        }
    }

    private var statusDotColor: Color {
        if utilities.isTimerActive { return Color(red: 0.84, green: 0.68, blue: 0.44) }
        if mediaController.state.isPlaying { return Color(red: 0.52, green: 0.78, blue: 0.68) }
        if utilities.isKeepAwakeActive { return Color(red: 0.82, green: 0.74, blue: 0.52) }
        return .white.opacity(0.42)
    }
}

struct MiniArtworkOrBadge: View {
    let data: Data?

    var body: some View {
        if let data, let nsImage = NSImage(data: data) {
            Image(nsImage: nsImage)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 18, height: 18)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.24, green: 0.28, blue: 0.42), Color(red: 0.16, green: 0.18, blue: 0.28)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 18, height: 18)
                Image(systemName: "music.note")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white.opacity(0.9))
            }
        }
    }
}

struct MiniEqualizerBars: View {
    let isPlaying: Bool
    let tint: Color
    var animate: Bool = true

    var body: some View {
        if isPlaying && animate && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                barsRow(time: t)
            }
        } else {
            barsRow(time: nil)
        }
    }

    private func barsRow(time: TimeInterval?) -> some View {
        HStack(spacing: 2) {
            ForEach(0..<4, id: \.self) { idx in
                let barHeight: CGFloat = {
                    guard isPlaying else { return 4 }
                    if let t = time {
                        let phase = Double(idx) * 1.15
                        let freq = 5.4 + Double(idx) * 0.7
                        let wave = 0.5 + 0.5 * sin(t * freq + phase)
                        return 4.5 + CGFloat(wave) * 10.0
                    } else {
                        return [8, 14, 10, 13][idx]
                    }
                }()
                Capsule(style: .continuous)
                    .fill(tint.opacity(0.94))
                    .frame(width: 2.3, height: barHeight)
            }
        }
        .frame(height: 15)
    }
}
