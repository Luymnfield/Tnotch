import AppKit
import Foundation
import SwiftUI

@MainActor
public final class LockScreenManager: ObservableObject {
    @Published public private(set) var isShowing = false
    @Published public private(set) var isScreenLocked = false

    private weak var coordinator: NotchCoordinator?
    private var overlayWindows: [NSWindow] = []
    private var observers: [NSObjectProtocol] = []

    public init(coordinator: NotchCoordinator? = nil) {
        self.coordinator = coordinator
    }

    public func attach(coordinator: NotchCoordinator) {
        self.coordinator = coordinator
        stopObserving()

        let dist = DistributedNotificationCenter.default()
        observers.append(
            dist.addObserver(forName: NSNotification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.handleScreenLocked()
                }
            }
        )
        observers.append(
            dist.addObserver(forName: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.handleScreenUnlocked()
                }
            }
        )
        observers.append(
            dist.addObserver(forName: NSNotification.Name("com.apple.screensaver.didstart"), object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self, let coord = self.coordinator else { return }
                    if coord.settings.enableLockScreenPlayer && !coord.settings.hideLockScreenOnScreensaver {
                        self.showOverlay()
                    }
                }
            }
        )
        observers.append(
            dist.addObserver(forName: NSNotification.Name("com.apple.screensaver.didstop"), object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    if self?.isScreenLocked == false {
                        self?.hideOverlay()
                    }
                }
            }
        )
    }

    public func stopObserving() {
        let dist = DistributedNotificationCenter.default()
        for token in observers {
            dist.removeObserver(token)
        }
        observers.removeAll()
    }

    public func showPreviewOverlay() {
        showOverlay()
    }

    public func hideOverlay() {
        for win in overlayWindows {
            win.orderOut(nil)
        }
        overlayWindows.removeAll()
        isShowing = false
    }

    private func handleScreenLocked() {
        isScreenLocked = true
        guard let coord = coordinator, coord.settings.enableLockScreenPlayer else { return }
        showOverlay()
    }

    private func handleScreenUnlocked() {
        isScreenLocked = false
        hideOverlay()
    }

    private func showOverlay() {
        hideOverlay()
        guard let coordinator, let screen = NSScreen.main ?? NSScreen.screens.first else { return }

        let view = LockScreenOverlayView(coordinator: coordinator) { [weak self] in
            self?.hideOverlay()
        }
        let hosting = NSHostingController(rootView: view)
        let win = LockScreenOverlayWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        win.contentViewController = hosting
        win.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)) - 1)
        win.isOpaque = false
        win.backgroundColor = .clear
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        win.onDismiss = { [weak self] in
            Task { @MainActor in
                self?.hideOverlay()
            }
        }
        win.makeKeyAndOrderFront(nil)
        overlayWindows = [win]
        isShowing = true
    }
}

private final class LockScreenOverlayWindow: NSWindow {
    var onDismiss: (() -> Void)?

    override var canBecomeKey: Bool { true }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Esc
            onDismiss?()
        }
    }
}

public struct LockScreenOverlayView: View {
    @ObservedObject var coordinator: NotchCoordinator
    @ObservedObject private var settings: TnotchSettings
    @ObservedObject private var systemMonitor: SystemMonitorService
    @ObservedObject private var mediaController: MediaController
    @ObservedObject private var lyricsService: LyricsService
    @ObservedObject private var weatherService: WeatherService
    @ObservedObject private var hudService: SystemHUDService
    public var onDismiss: () -> Void

    public init(coordinator: NotchCoordinator, onDismiss: @escaping () -> Void) {
        self.coordinator = coordinator
        self.settings = coordinator.settings
        self.systemMonitor = coordinator.systemMonitor
        self.mediaController = coordinator.mediaController
        self.lyricsService = coordinator.mediaController.lyricsService
        self.weatherService = coordinator.weatherService
        self.hudService = coordinator.hudService
        self.onDismiss = onDismiss
    }

    public var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Color.black.opacity(0.62))
                .ignoresSafeArea()
                .onTapGesture {
                    onDismiss()
                }

            VStack(spacing: 28) {
                // Top lock badge + Clock + Inline widgets
                VStack(spacing: 10) {
                    Image(systemName: settings.lockScreenStyle == .fingerprint ? "touchid" : "lock.fill")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(.white.opacity(0.82))

                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        VStack(spacing: 4) {
                            Text(dateString(context.date))
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(.white.opacity(0.76))
                            Text(timeString(context.date))
                                .font(.system(size: 68, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                        }
                    }

                    // Inline Widgets (Weather Range + Battery + AI)
                    HStack(spacing: 14) {
                        if let wx = weatherService.snapshot {
                            HStack(spacing: 8) {
                                Image(systemName: wx.symbolName)
                                    .foregroundStyle(Color(red: 0.56, green: 0.74, blue: 0.86))
                                Text("\(wx.cityName) \(wx.formattedTemp(wx.currentTempC, useFahrenheit: settings.useFahrenheit))")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .monospacedDigit()
                                // Temperature day-range gauge
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(
                                            LinearGradient(
                                                colors: [Color(red: 0.48, green: 0.68, blue: 0.88), Color(red: 0.84, green: 0.68, blue: 0.44)],
                                                startPoint: .leading,
                                                endPoint: .trailing
                                            )
                                        )
                                        .frame(width: 46, height: 4)
                                    Circle()
                                        .fill(.white)
                                        .frame(width: 7, height: 7)
                                        .offset(x: CGFloat(wx.rangeProgress) * 39)
                                }
                                Text("\(wx.formattedTemp(wx.minTempC, useFahrenheit: settings.useFahrenheit))/\(wx.formattedTemp(wx.maxTempC, useFahrenheit: settings.useFahrenheit))")
                                    .font(.system(size: 11))
                                    .monospacedDigit()
                                    .foregroundStyle(.white.opacity(0.60))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.08), in: Capsule())
                        }

                        if let bat = systemMonitor.snapshot.batteryPercent {
                            HStack(spacing: 6) {
                                Image(systemName: systemMonitor.snapshot.isCharging ? "bolt.fill" : "battery.100")
                                    .foregroundStyle(systemMonitor.snapshot.isCharging ? Color(red: 0.52, green: 0.78, blue: 0.68) : .white.opacity(0.8))
                                Text("\(bat)%")
                                    .monospacedDigit()
                                if let w = systemMonitor.snapshot.systemPowerWatts {
                                    Text("· \(TelemetryFormatter.formatWatts(w))")
                                        .monospacedDigit()
                                        .foregroundStyle(.white.opacity(0.6))
                                }
                            }
                            .font(.system(size: 12.5, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.08), in: Capsule())
                        }
                    }
                    .foregroundStyle(.white.opacity(0.92))
                }

                // Music Player + Optional Lyrics Column
                if mediaController.state.hasTrack {
                    HStack(spacing: 24) {
                        VStack(spacing: 14) {
                            AlbumArtThumb(data: mediaController.state.artworkData, size: 170)
                            VStack(spacing: 3) {
                                Text(mediaController.state.title)
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(mediaController.state.artist)
                                    .font(.system(size: 13))
                                    .foregroundStyle(.white.opacity(0.65))
                                    .lineLimit(1)
                            }
                            CapsuleProgressBar(value: mediaController.state.progress, tint: .white, height: 4)
                                .frame(width: 240)

                            HStack(spacing: 26) {
                                Button { mediaController.previousTrack() } label: {
                                    Image(systemName: "backward.fill").font(.system(size: 18))
                                }
                                .buttonStyle(.plain)
                                Button { mediaController.togglePlayPause() } label: {
                                    Image(systemName: mediaController.state.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                        .font(.system(size: 38))
                                }
                                .buttonStyle(.plain)
                                Button { mediaController.nextTrack() } label: {
                                    Image(systemName: "forward.fill").font(.system(size: 18))
                                }
                                .buttonStyle(.plain)
                            }
                            .foregroundStyle(.white)

                            // Volume slider under playback controls
                            HStack(spacing: 8) {
                                Image(systemName: "speaker.fill").font(.system(size: 10))
                                Slider(
                                    value: Binding(
                                        get: { hudService.currentVolume },
                                        set: { hudService.setSystemVolume($0) }
                                    ),
                                    in: 0...1
                                )
                                .frame(width: 170)
                                Image(systemName: "speaker.wave.3.fill").font(.system(size: 10))
                            }
                            .foregroundStyle(.white.opacity(0.68))
                        }
                        .padding(22)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 24, style: .continuous))

                        if !lyricsService.lines.isEmpty {
                            LockScreenLyricsColumn(
                                lines: lyricsService.lines,
                                activeIndex: lyricsService.activeLineIndex(at: mediaController.state.elapsedSeconds) ?? 0
                            )
                            .frame(width: 300, height: 320)
                            .padding(18)
                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                        }
                    }
                }

                Button("Dismiss Preview (Esc)") {
                    onDismiss()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.07), in: Capsule())
            }
            .padding(36)
        }
    }

    private func timeString(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    private func dateString(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "EEEE, MMMM d"
        return f.string(from: date)
    }
}

private struct LockScreenLyricsColumn: View {
    let lines: [LyricLine]
    let activeIndex: Int

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(lines.enumerated()), id: \.element.id) { idx, line in
                        let isActive = idx == activeIndex
                        Text(line.isInstrumental ? "♪ ♪ ♪" : line.text)
                            .font(.system(size: isActive ? 16 : 13.5, weight: isActive ? .bold : .medium))
                            .foregroundStyle(isActive ? .white : .white.opacity(0.42))
                            .id(line.id)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: activeIndex) { _, newIdx in
                if newIdx >= 0, newIdx < lines.count {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        proxy.scrollTo(lines[newIdx].id, anchor: .center)
                    }
                }
            }
        }
    }
}
