import AppKit
import SwiftUI

public struct NotchRootView: View {
    @ObservedObject public var coordinator: NotchCoordinator
    @ObservedObject private var settings: TnotchSettings
    @ObservedObject private var systemMonitor: SystemMonitorService
    @ObservedObject private var aiMonitor: AIUsageMonitor
    @ObservedObject private var shelfStore: FileShelfStore
    @ObservedObject private var mediaController: MediaController
    @ObservedObject private var lyricsService: LyricsService
    @ObservedObject private var hudService: SystemHUDService
    @ObservedObject private var utilities: UtilitiesManager

    public init(coordinator: NotchCoordinator) {
        self.coordinator = coordinator
        self.settings = coordinator.settings
        self.systemMonitor = coordinator.systemMonitor
        self.aiMonitor = coordinator.aiMonitor
        self.shelfStore = coordinator.shelfStore
        self.mediaController = coordinator.mediaController
        self.lyricsService = coordinator.mediaController.lyricsService
        self.hudService = coordinator.hudService
        self.utilities = coordinator.utilities
    }

    public var body: some View {
        let metrics = coordinator.metrics
        let activeWidth = coordinator.isExpanded ? metrics.expandedWidth : metrics.collapsedWidth
        let activeHeight = coordinator.isExpanded ? metrics.expandedHeight : metrics.collapsedHeight
        let earRadius: CGFloat = metrics.isTopFlush ? (coordinator.isExpanded ? 16 : 10) : 0
        let bottomRadius: CGFloat = coordinator.isExpanded ? 26 : (metrics.isTopFlush ? 14 : 17)

        let pureNotchBlack = Color(.displayP3, red: 0, green: 0, blue: 0, opacity: 1)

        ZStack(alignment: .top) {
            Color.clear

            VStack(spacing: 5) {
                ZStack(alignment: .top) {
                    NotchSilhouetteShape(
                        topEarRadius: earRadius,
                        bottomCornerRadius: bottomRadius,
                        isTopFlush: metrics.isTopFlush
                    )
                    .fill(pureNotchBlack)
                    .overlay(alignment: .bottom) {
                        ambientDragGlow(width: activeWidth, height: activeHeight)
                            .clipShape(
                                NotchSilhouetteShape(
                                    topEarRadius: earRadius,
                                    bottomCornerRadius: bottomRadius,
                                    isTopFlush: metrics.isTopFlush
                                )
                            )
                    }
                    .overlay {
                        borderStrokeOverlay(
                            earRadius: earRadius,
                            bottomRadius: bottomRadius,
                            isTopFlush: metrics.isTopFlush
                        )
                    }

                    if coordinator.isExpanded {
                        ExpandedNotchContent(coordinator: coordinator)
                            .padding(.horizontal, earRadius + 14)
                            .padding(.top, 5)
                            .padding(.bottom, 13)
                            .transition(
                                .asymmetric(
                                    insertion: .opacity.combined(with: .scale(scale: 0.975, anchor: .top)),
                                    removal: .opacity
                                )
                            )
                    } else {
                        CollapsedNotchContent(coordinator: coordinator)
                            .padding(.horizontal, metrics.wingHorizontalInset)
                            .transition(.opacity)
                    }
                }
                .modifier(
                    ClampedNotchSizeModifier(
                        width: activeWidth,
                        height: activeHeight,
                        minWidth: metrics.collapsedWidth,
                        minHeight: metrics.collapsedHeight
                    )
                )
                .clipShape(
                    NotchSilhouetteShape(
                        topEarRadius: earRadius,
                        bottomCornerRadius: bottomRadius,
                        isTopFlush: metrics.isTopFlush
                    )
                )
                .shadow(
                    color: .black.opacity(coordinator.isExpanded ? 0.60 : (metrics.isTopFlush ? 0.0 : 0.36)),
                    radius: coordinator.isExpanded ? 24 : 10,
                    x: 0,
                    y: coordinator.isExpanded ? 12 : 4
                )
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

                // Optional pinned synced lyrics strip beneath closed notch
                if !coordinator.isExpanded,
                   settings.pinLyricsUnderNotch,
                   mediaController.state.isPlaying,
                   let idx = lyricsService.activeLineIndex(at: mediaController.state.elapsedSeconds),
                   idx < lyricsService.lines.count {
                    let line = lyricsService.lines[idx]
                    Text(line.isInstrumental ? "♪  ♪  ♪" : line.text)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.88))
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.82), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.6))
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(.top, metrics.topMargin)
        }
        .frame(
            width: metrics.containerWindowFrame.width,
            height: metrics.containerWindowFrame.height,
            alignment: .top
        )
        .animation(coordinator.notchAnimation, value: coordinator.isExpanded)
        .animation(coordinator.tabSwitchAnimation, value: coordinator.activeTab)
        .animation(.spring(response: 0.24, dampingFraction: 0.8), value: coordinator.isDragTargeted)
        .animation(.spring(response: 0.26, dampingFraction: 0.82), value: hudService.activeHUD)
    }

    @ViewBuilder
    private func borderStrokeOverlay(earRadius: CGFloat, bottomRadius: CGFloat, isTopFlush: Bool) -> some View {
        let shape = NotchSilhouetteShape(
            topEarRadius: earRadius,
            bottomCornerRadius: bottomRadius,
            isTopFlush: isTopFlush
        )
        if coordinator.isDragTargeted {
            shape.strokeBorder(
                LinearGradient(
                    colors: [Color(red: 0.56, green: 0.74, blue: 0.86).opacity(0.65), Color.white.opacity(0.18)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 1.4
            )
        } else if coordinator.isExpanded {
            // Keep the top edge 100% pure black so the hardware notch seam stays completely invisible.
            shape.strokeBorder(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .clear, location: isTopFlush ? 0.16 : 0.0),
                        .init(color: Color.white.opacity(0.085), location: 0.52),
                        .init(color: Color.white.opacity(0.045), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 0.8
            )
        } else if !isTopFlush {
            // Non-notched floating external pill keeps a subtle rim.
            shape.strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(0.08), Color.white.opacity(0.03)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 0.75
            )
        }
    }

    @ViewBuilder
    private func ambientDragGlow(width: CGFloat, height: CGFloat) -> some View {
        if coordinator.isDragTargeted {
            RadialGradient(
                colors: [Color(red: 0.56, green: 0.74, blue: 0.86).opacity(0.14), .clear],
                center: .bottom,
                startRadius: 10,
                endRadius: width * 0.58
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
    @ObservedObject private var hudService: SystemHUDService
    @ObservedObject private var utilities: UtilitiesManager
    @ObservedObject private var weatherService: WeatherService
    @ObservedObject private var calendarService: CalendarService
    @ObservedObject private var privacyMonitor: PrivacyMonitorService

    init(coordinator: NotchCoordinator) {
        self.coordinator = coordinator
        self.settings = coordinator.settings
        self.systemMonitor = coordinator.systemMonitor
        self.aiMonitor = coordinator.aiMonitor
        self.shelfStore = coordinator.shelfStore
        self.mediaController = coordinator.mediaController
        self.hudService = coordinator.hudService
        self.utilities = coordinator.utilities
        self.weatherService = coordinator.weatherService
        self.calendarService = coordinator.calendarService
        self.privacyMonitor = coordinator.privacyMonitor
    }

    var body: some View {
        let m = coordinator.metrics
        HStack(spacing: 0) {
            leftWing
                .frame(width: m.leftWingWidth, height: m.collapsedHeight, alignment: .leading)

            // Hardware camera housing / center spacer — strictly protected from overlap
            Color.clear
                .frame(width: m.cameraCoreWidth, height: m.collapsedHeight)

            HStack(spacing: 5) {
                privacyBadge
                rightWing
            }
            .frame(width: m.rightWingWidth, height: m.collapsedHeight, alignment: .trailing)
        }
        .frame(height: m.collapsedHeight)
    }

    @ViewBuilder
    private var leftWing: some View {
        if settings.enableSystemHUDs, let hud = hudService.activeHUD {
            HStack(spacing: 6) {
                Image(systemName: hud.symbolName)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(hudAccentColor(hud))
                Text(hud.title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
            }
            .padding(.leading, 4)
        } else if let activity = hudService.customLiveActivity {
            HStack(spacing: 5) {
                Image(systemName: activity.symbolName)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color(red: 0.56, green: 0.74, blue: 0.86))
                Text(activity.title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
            }
            .padding(.leading, 2)
        } else {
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
                let wideEnough = coordinator.metrics.leftWingWidth >= 146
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
                                HStack(spacing: 4) {
                                    Text(mediaController.state.artist)
                                        .font(.system(size: 9))
                                        .foregroundStyle(.white.opacity(0.54))
                                        .lineLimit(1)
                                    if wideEnough && mediaController.state.durationSeconds > 0 {
                                        Text("· \(TelemetryFormatter.formatCountdown(max(0, mediaController.state.durationSeconds - mediaController.state.elapsedSeconds)))")
                                            .font(.system(size: 8.5, weight: .medium))
                                            .monospacedDigit()
                                            .foregroundStyle(.white.opacity(0.42))
                                            .lineLimit(1)
                                    }
                                }
                            }
                        }
                        .padding(.leading, 2)
                    } else {
                        HStack(spacing: 5) {
                            Image(systemName: "cpu")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(Color(red: 0.56, green: 0.74, blue: 0.86))
                            Text(TelemetryFormatter.formatPercent(systemMonitor.snapshot.cpuPercent))
                                .font(.system(size: 10.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.92))
                            Text("MEM \(TelemetryFormatter.formatPercent(systemMonitor.snapshot.memoryPercent))")
                                .font(.system(size: 9.5, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.54))
                                .lineLimit(1)
                            if wideEnough {
                                if let bat = systemMonitor.snapshot.batteryPercent {
                                    HStack(spacing: 2.5) {
                                        Image(systemName: batterySymbol(percent: bat, isCharging: systemMonitor.snapshot.isCharging))
                                            .font(.system(size: 9.5, weight: .medium))
                                            .foregroundStyle(batteryTint(percent: bat, isCharging: systemMonitor.snapshot.isCharging))
                                        Text("\(bat)%")
                                            .font(.system(size: 9.5, weight: .medium))
                                            .monospacedDigit()
                                            .foregroundStyle(.white.opacity(0.72))
                                    }
                                    .lineLimit(1)
                                } else if systemMonitor.snapshot.diskFreeBytes > 0 {
                                    Text("· \(compactDiskFree(systemMonitor.snapshot.diskFreeBytes))")
                                        .font(.system(size: 9.5, weight: .medium))
                                        .monospacedDigit()
                                        .foregroundStyle(.white.opacity(0.52))
                                        .lineLimit(1)
                                }
                            }
                        }
                        .padding(.leading, 2)
                    }
                case .telemetry:
                    HStack(spacing: 5) {
                        Image(systemName: "cpu")
                            .font(.system(size: 10))
                            .foregroundStyle(Color(red: 0.56, green: 0.74, blue: 0.86))
                        Text(TelemetryFormatter.formatPercent(systemMonitor.snapshot.cpuPercent))
                            .font(.system(size: 10.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.92))
                        Text("·")
                            .foregroundStyle(.white.opacity(0.32))
                        Text("M \(TelemetryFormatter.formatPercent(systemMonitor.snapshot.memoryPercent))")
                            .font(.system(size: 10, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(Color(red: 0.52, green: 0.78, blue: 0.68))
                        if wideEnough {
                            if let watts = systemMonitor.snapshot.systemPowerWatts, watts > 0.5 {
                                Text("·")
                                    .foregroundStyle(.white.opacity(0.28))
                                Text(TelemetryFormatter.formatWatts(watts))
                                    .font(.system(size: 9.5, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(Color(red: 0.84, green: 0.68, blue: 0.44))
                            } else if let bat = systemMonitor.snapshot.batteryPercent {
                                Text("· \(bat)%")
                                    .font(.system(size: 9.5, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(.white.opacity(0.65))
                            }
                        }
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
                            .foregroundStyle(.white.opacity(0.92))
                            .lineLimit(1)
                        Text(TelemetryFormatter.formatTokenCount(aiMonitor.snapshot.totalTodayTokens))
                            .font(.system(size: 10.5, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.68))
                        if wideEnough {
                            Text("today")
                                .font(.system(size: 9))
                                .foregroundStyle(.white.opacity(0.42))
                                .lineLimit(1)
                        }
                    }
                    .padding(.leading, 2)
                case .minimal:
                    EmptyView()
                }
            }
        }
    }

    @ViewBuilder
    private var rightWing: some View {
        if settings.enableSystemHUDs, let hud = hudService.activeHUD {
            HStack(spacing: 6) {
                if let progress = hud.progressValue {
                    switch settings.osdStyle {
                    case .notchWings:
                        CapsuleProgressBar(value: progress, tint: hudAccentColor(hud), height: 4)
                            .frame(width: 58)
                    case .circular:
                        ZStack {
                            Circle()
                                .stroke(Color.white.opacity(0.14), lineWidth: 2.2)
                            Circle()
                                .trim(from: 0, to: CGFloat(progress))
                                .stroke(hudAccentColor(hud), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                        }
                        .frame(width: 15, height: 15)
                    case .vertical:
                        HStack(spacing: 2) {
                            ForEach(0..<6, id: \.self) { step in
                                let lit = Double(step + 1) / 6.0 <= progress + 0.05
                                RoundedRectangle(cornerRadius: 1, style: .continuous)
                                    .fill(lit ? hudAccentColor(hud) : Color.white.opacity(0.16))
                                    .frame(width: 2.5, height: CGFloat(6 + step * 2))
                            }
                        }
                    }
                }
                if let badge = hud.trailingBadgeText {
                    Text(badge)
                        .font(.system(size: 10.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.88))
                        .lineLimit(1)
                }
                if case .brightness = hud.kind, hudService.isBetterDisplayRunning {
                    Text("BD")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(Color(red: 0.84, green: 0.68, blue: 0.44))
                }
            }
            .padding(.trailing, 4)
        } else if hudService.isScreenRecording {
            Button {
                hudService.stopScreenRecordingIfPossible()
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(Color(red: 0.86, green: 0.40, blue: 0.40))
                        .frame(width: 6.5, height: 6.5)
                    Text("REC")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color(red: 0.88, green: 0.48, blue: 0.48))
                }
                .padding(.trailing, 4)
            }
            .buttonStyle(.plain)
            .help("Stop Screen Recording")
        } else if let activity = hudService.customLiveActivity {
            HStack(spacing: 5) {
                Text(activity.subtitle)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
            }
            .padding(.trailing, 4)
        } else if let countdown = utilities.activeWingCountdown {
            let wideRight = coordinator.metrics.rightWingWidth >= 146
            HStack(spacing: 6) {
                if wideRight, mediaController.state.hasTrack {
                    MiniEqualizerBars(isPlaying: mediaController.state.isPlaying, tint: Color(red: 0.52, green: 0.78, blue: 0.68), animate: !coordinator.isDemoMode)
                } else if wideRight, let weather = weatherService.snapshot {
                    HStack(spacing: 2.5) {
                        Image(systemName: weather.symbolName)
                            .font(.system(size: 9))
                            .foregroundStyle(.white.opacity(0.56))
                        Text(weather.formattedTemp(weather.currentTempC, useFahrenheit: settings.useFahrenheit))
                            .font(.system(size: 9.5, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.58))
                    }
                }
                HStack(spacing: 4) {
                    Image(systemName: countdown.isRunning ? (countdown.fromClockApp ? "clock.fill" : "timer") : "pause.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Color(red: 0.84, green: 0.68, blue: 0.44))
                    Text(TelemetryFormatter.formatCountdown(countdown.seconds))
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color(red: 0.86, green: 0.73, blue: 0.52))
                        .lineLimit(1)
                }
            }
            .padding(.trailing, 4)
        } else {
            let isMinimal = settings.layoutStyle == .minimalistic || settings.wingMode == .minimal
            if isMinimal {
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
                let wideRight = coordinator.metrics.rightWingWidth >= 146
                switch settings.wingMode {
                case .smart:
                    if mediaController.state.hasTrack {
                        HStack(spacing: 6) {
                            if wideRight, let bat = systemMonitor.snapshot.batteryPercent {
                                HStack(spacing: 2.5) {
                                    Image(systemName: batterySymbol(percent: bat, isCharging: systemMonitor.snapshot.isCharging))
                                        .font(.system(size: 9, weight: .medium))
                                        .foregroundStyle(batteryTint(percent: bat, isCharging: systemMonitor.snapshot.isCharging))
                                    Text("\(bat)%")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(.white.opacity(0.78))
                                }
                                .lineLimit(1)
                            } else if wideRight, let weather = weatherService.snapshot {
                                HStack(spacing: 2.5) {
                                    Image(systemName: weather.symbolName)
                                        .font(.system(size: 9))
                                        .foregroundStyle(.white.opacity(0.60))
                                    Text(weather.formattedTemp(weather.currentTempC, useFahrenheit: settings.useFahrenheit))
                                        .font(.system(size: 9.5, weight: .medium))
                                        .monospacedDigit()
                                        .foregroundStyle(.white.opacity(0.62))
                                }
                            }
                            if let reset = aiMonitor.snapshot.nextResetCountdown {
                                Text(TelemetryFormatter.formatCountdown(reset))
                                    .font(.system(size: 9.5, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(.white.opacity(0.52))
                                    .lineLimit(1)
                            } else if wideRight, aiMonitor.snapshot.totalFiveHourTokens > 0 {
                                Text(TelemetryFormatter.formatTokenCount(aiMonitor.snapshot.totalFiveHourTokens))
                                    .font(.system(size: 9.5, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(Color(red: 0.66, green: 0.64, blue: 0.84))
                                    .lineLimit(1)
                            }
                            MiniEqualizerBars(isPlaying: mediaController.state.isPlaying, tint: Color(red: 0.52, green: 0.78, blue: 0.68), animate: !coordinator.isDemoMode)
                        }
                        .padding(.trailing, 4)
                    } else if wideRight, let imminent = imminentCalendarEvent() {
                        HStack(spacing: 5) {
                            Image(systemName: "calendar")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(Color(red: 0.56, green: 0.74, blue: 0.86))
                            Text(imminent.startTimeString)
                                .font(.system(size: 9.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.86))
                            Text(imminent.title)
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.62))
                                .lineLimit(1)
                        }
                        .padding(.trailing, 4)
                    } else {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.down")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Color(red: 0.56, green: 0.74, blue: 0.86))
                            Text(TelemetryFormatter.formatCompactSpeed(systemMonitor.snapshot.downloadBytesPerSec))
                                .font(.system(size: 10, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.88))
                                .lineLimit(1)
                            if aiMonitor.snapshot.totalFiveHourTokens > 0 {
                                Text("·")
                                    .foregroundStyle(.white.opacity(0.32))
                                Image(systemName: "sparkles")
                                    .font(.system(size: 8.5))
                                    .foregroundStyle(Color(red: 0.66, green: 0.64, blue: 0.84))
                                Text(TelemetryFormatter.formatTokenCount(aiMonitor.snapshot.totalFiveHourTokens))
                                    .font(.system(size: 10, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(Color(red: 0.66, green: 0.64, blue: 0.84))
                                    .lineLimit(1)
                            }
                            if wideRight, let weather = weatherService.snapshot {
                                Text("·")
                                    .foregroundStyle(.white.opacity(0.32))
                                Image(systemName: weather.symbolName)
                                    .font(.system(size: 9))
                                    .foregroundStyle(.white.opacity(0.68))
                                Text(weather.formattedTemp(weather.currentTempC, useFahrenheit: settings.useFahrenheit))
                                    .font(.system(size: 10, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(.white.opacity(0.76))
                                    .lineLimit(1)
                            } else if wideRight, systemMonitor.snapshot.diskFreeBytes > 0 {
                                Text("· \(compactDiskFree(systemMonitor.snapshot.diskFreeBytes))")
                                    .font(.system(size: 9.5, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(.white.opacity(0.54))
                                    .lineLimit(1)
                            }
                        }
                        .padding(.trailing, 4)
                    }
                case .telemetry:
                    HStack(spacing: 5) {
                        Text("↓\(TelemetryFormatter.formatCompactSpeed(systemMonitor.snapshot.downloadBytesPerSec))")
                            .font(.system(size: 10, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(Color(red: 0.56, green: 0.74, blue: 0.86))
                        Text("↑\(TelemetryFormatter.formatCompactSpeed(systemMonitor.snapshot.uploadBytesPerSec))")
                            .font(.system(size: 10, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.60))
                        if wideRight, systemMonitor.snapshot.diskFreeBytes > 0 {
                            Text("· \(compactDiskFree(systemMonitor.snapshot.diskFreeBytes))")
                                .font(.system(size: 9.5, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.50))
                                .lineLimit(1)
                        }
                    }
                    .padding(.trailing, 4)
                case .aiFocus:
                    HStack(spacing: 5) {
                        Text("5h \(TelemetryFormatter.formatTokenCount(aiMonitor.snapshot.totalFiveHourTokens))")
                            .font(.system(size: 10, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.88))
                        if let reset = aiMonitor.snapshot.nextResetCountdown {
                            Text("·")
                                .foregroundStyle(.white.opacity(0.32))
                            Text(TelemetryFormatter.formatCountdown(reset))
                                .font(.system(size: 9.5, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(Color(red: 0.84, green: 0.68, blue: 0.44))
                        }
                        if wideRight && coordinator.metrics.rightWingWidth >= 190,
                           let weather = weatherService.snapshot {
                            Text("· \(weather.formattedTemp(weather.currentTempC, useFahrenheit: settings.useFahrenheit))")
                                .font(.system(size: 9.5, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.56))
                        }
                    }
                    .padding(.trailing, 4)
                case .minimal:
                    EmptyView()
                }
            }
        }
    }

    @ViewBuilder
    private var privacyBadge: some View {
        if settings.enablePrivacyIndicators && privacyMonitor.snapshot.isAnyActive {
            HStack(spacing: 3) {
                if privacyMonitor.snapshot.isCameraActive {
                    Circle()
                        .fill(Color(red: 0.34, green: 0.82, blue: 0.48))
                        .frame(width: 5.5, height: 5.5)
                        .help(privacyMonitor.snapshot.activeCameraNames.joined(separator: ", "))
                }
                if privacyMonitor.snapshot.isMicrophoneActive {
                    Circle()
                        .fill(Color(red: 0.92, green: 0.62, blue: 0.24))
                        .frame(width: 5.5, height: 5.5)
                        .help(privacyMonitor.snapshot.activeMicrophoneNames.joined(separator: ", "))
                }
            }
        }
    }

    private func hudAccentColor(_ hud: NotchHUDItem) -> Color {
        switch hud.kind {
        case .volume: return .white.opacity(0.88)
        case .brightness, .keyboardBacklight: return Color(red: 0.84, green: 0.68, blue: 0.44)
        case .wifi(let connected, _, _):
            return connected ? Color(red: 0.56, green: 0.74, blue: 0.86) : Color(red: 0.82, green: 0.46, blue: 0.46)
        case .charging: return Color(red: 0.52, green: 0.78, blue: 0.68)
        case .bluetooth: return Color(red: 0.56, green: 0.74, blue: 0.86)
        case .capsLock(let isOn): return isOn ? Color(red: 0.56, green: 0.74, blue: 0.86) : .white.opacity(0.6)
        case .focusMode(let on, _): return on ? Color(red: 0.66, green: 0.64, blue: 0.84) : .white.opacity(0.6)
        case .custom: return Color(red: 0.66, green: 0.64, blue: 0.84)
        }
    }

    private var statusDotColor: Color {
        if utilities.activeWingCountdown != nil { return Color(red: 0.84, green: 0.68, blue: 0.44) }
        if mediaController.state.isPlaying { return Color(red: 0.52, green: 0.78, blue: 0.68) }
        if utilities.isKeepAwakeActive { return Color(red: 0.82, green: 0.74, blue: 0.52) }
        return .white.opacity(0.42)
    }

    private func batterySymbol(percent: Int, isCharging: Bool) -> String {
        if isCharging { return "battery.100percent.bolt" }
        switch percent {
        case 85...: return "battery.100percent"
        case 60..<85: return "battery.75percent"
        case 35..<60: return "battery.50percent"
        case 15..<35: return "battery.25percent"
        default: return "battery.0percent"
        }
    }

    private func batteryTint(percent: Int, isCharging: Bool) -> Color {
        if isCharging { return Color(red: 0.52, green: 0.78, blue: 0.68) }
        if percent <= 20 { return Color(red: 0.84, green: 0.52, blue: 0.48) }
        return .white.opacity(0.72)
    }

    private func compactDiskFree(_ bytes: UInt64) -> String {
        let gb = Double(bytes) / 1_000_000_000
        if gb >= 1000 {
            return String(format: "%.1fT", gb / 1000.0)
        }
        return "\(Int(gb.rounded()))G"
    }

    private func imminentCalendarEvent() -> (title: String, startTimeString: String)? {
        guard let event = calendarService.nextUpcomingEvent, !event.isAllDay else { return nil }
        let delta = event.startDate.timeIntervalSinceNow
        guard delta <= 1800 && event.endDate > Date() else { return nil }
        let label = event.isOngoing(at: Date()) ? "Now" : event.startDate.formatted(date: .omitted, time: .shortened)
        return (event.title, label)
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

/// Floors animated notch dimensions at the hardware-matched collapsed dimensions so rapid
/// reversals or spring physics can never dip smaller than the physical Mac notch.
private struct ClampedNotchSizeModifier: Animatable, ViewModifier {
    var width: CGFloat
    var height: CGFloat
    let minWidth: CGFloat
    let minHeight: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(width, height) }
        set {
            width = newValue.first
            height = newValue.second
        }
    }

    func body(content: Content) -> some View {
        let clamped = NotchGeometryCalculator.clampAnimatedSize(
            CGSize(width: width, height: height),
            minimumSize: CGSize(width: minWidth, height: minHeight)
        )
        return content.frame(
            width: clamped.width,
            height: clamped.height,
            alignment: .top
        )
    }
}
