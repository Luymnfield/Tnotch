import AppKit
import Foundation
import IOKit.pwr_mgt

public struct TimerPreset: Identifiable, Hashable, Sendable {
    public let id: String
    public let label: String
    public let durationSeconds: TimeInterval

    public static let defaults: [TimerPreset] = [
        TimerPreset(id: "5m", label: "5m", durationSeconds: 5 * 60),
        TimerPreset(id: "15m", label: "15m", durationSeconds: 15 * 60),
        TimerPreset(id: "25m", label: "25m Focus", durationSeconds: 25 * 60),
        TimerPreset(id: "45m", label: "45m", durationSeconds: 45 * 60)
    ]
}

public enum KeepAwakeDuration: String, CaseIterable, Identifiable, Sendable {
    case indefinite = "Indefinite"
    case thirtyMinutes = "30m"
    case oneHour = "1h"
    case twoHours = "2h"

    public var id: String { rawValue }

    public var seconds: TimeInterval? {
        switch self {
        case .indefinite: return nil
        case .thirtyMinutes: return 30 * 60
        case .oneHour: return 60 * 60
        case .twoHours: return 2 * 60 * 60
        }
    }
}

@MainActor
public final class UtilitiesManager: ObservableObject {
    @Published public private(set) var timerTotalSeconds: TimeInterval = 25 * 60
    @Published public private(set) var timerRemainingSeconds: TimeInterval = 25 * 60
    @Published public private(set) var isTimerRunning = false
    @Published public private(set) var isTimerActive = false
    @Published public private(set) var timerLabel = "Focus"
    @Published public private(set) var isTimerCompleted = false

    @Published public private(set) var isKeepAwakeActive = false
    @Published public private(set) var keepAwakeDuration: KeepAwakeDuration = .indefinite
    @Published public private(set) var keepAwakeRemainingSeconds: TimeInterval?

    @Published public private(set) var isScreenCleanActive = false

    private var ticker: Timer?
    private var assertionID: IOPMAssertionID = 0
    private var hasAssertion = false
    private var cleanWindows: [NSWindow] = []

    public init() {}

    public static func demo() -> UtilitiesManager {
        let mgr = UtilitiesManager()
        mgr.timerTotalSeconds = 25 * 60
        mgr.timerRemainingSeconds = 14 * 60 + 28
        mgr.isTimerRunning = true
        mgr.isTimerActive = true
        mgr.isKeepAwakeActive = true
        mgr.keepAwakeDuration = .oneHour
        mgr.keepAwakeRemainingSeconds = 42 * 60
        return mgr
    }

    public var timerProgress: Double {
        guard timerTotalSeconds > 0 else { return 0 }
        return max(0, min(1, 1.0 - (timerRemainingSeconds / timerTotalSeconds)))
    }

    public func startTimer(seconds: TimeInterval, label: String = "Focus") {
        let clamped = max(10, seconds)
        timerTotalSeconds = clamped
        timerRemainingSeconds = clamped
        timerLabel = label
        isTimerCompleted = false
        isTimerActive = true
        isTimerRunning = true
        ensureTicker()
    }

    public func toggleTimerPause() {
        guard isTimerActive else {
            startTimer(seconds: timerTotalSeconds, label: timerLabel)
            return
        }
        isTimerRunning.toggle()
        if isTimerRunning {
            ensureTicker()
        }
    }

    public func addMinute() {
        timerTotalSeconds += 60
        timerRemainingSeconds += 60
        isTimerCompleted = false
    }

    public func resetTimer() {
        isTimerRunning = false
        isTimerActive = false
        isTimerCompleted = false
        timerRemainingSeconds = timerTotalSeconds
    }

    public func toggleKeepAwake(duration: KeepAwakeDuration? = nil) {
        if let duration {
            keepAwakeDuration = duration
        }
        if isKeepAwakeActive && duration == nil {
            disableKeepAwake()
        } else {
            enableKeepAwake(duration: keepAwakeDuration)
        }
    }

    public func enableKeepAwake(duration: KeepAwakeDuration) {
        disableKeepAwake()
        let reason = "Tnotch Keep Awake" as CFString
        var newID: IOPMAssertionID = 0
        let status = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason,
            &newID
        )
        if status == kIOReturnSuccess {
            assertionID = newID
            hasAssertion = true
        }
        keepAwakeDuration = duration
        keepAwakeRemainingSeconds = duration.seconds
        isKeepAwakeActive = true
        ensureTicker()
    }

    public func disableKeepAwake() {
        if hasAssertion {
            IOPMAssertionRelease(assertionID)
            hasAssertion = false
            assertionID = 0
        }
        isKeepAwakeActive = false
        keepAwakeRemainingSeconds = nil
    }

    public func activateCleanScreen() {
        deactivateCleanScreen()
        isScreenCleanActive = true

        for screen in NSScreen.screens {
            let win = CleanScreenOverlayWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            win.level = .screenSaver
            win.backgroundColor = .black
            win.isOpaque = true
            win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            win.onDismiss = { [weak self] in
                Task { @MainActor in
                    self?.deactivateCleanScreen()
                }
            }
            win.makeKeyAndOrderFront(nil)
            cleanWindows.append(win)
        }
    }

    public func deactivateCleanScreen() {
        for win in cleanWindows {
            win.orderOut(nil)
        }
        cleanWindows.removeAll()
        isScreenCleanActive = false
    }

    public func tick(elapsed: TimeInterval = 1.0) {
        if isTimerRunning && isTimerActive {
            timerRemainingSeconds = max(0, timerRemainingSeconds - elapsed)
            if timerRemainingSeconds <= 0 {
                isTimerRunning = false
                isTimerCompleted = true
                NSSound(named: "Glass")?.play()
            }
        }

        if isKeepAwakeActive, let remaining = keepAwakeRemainingSeconds {
            let next = remaining - elapsed
            if next <= 0 {
                disableKeepAwake()
            } else {
                keepAwakeRemainingSeconds = next
            }
        }
    }

    private func ensureTicker() {
        guard ticker == nil else { return }
        ticker = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.tick(elapsed: 1.0)
                if !self.isTimerRunning && self.keepAwakeRemainingSeconds == nil {
                    self.ticker?.invalidate()
                    self.ticker = nil
                }
            }
        }
    }
}

private final class CleanScreenOverlayWindow: NSWindow {
    var onDismiss: (() -> Void)?

    override var canBecomeKey: Bool { true }

    override func mouseDown(with event: NSEvent) {
        onDismiss?()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Esc
            onDismiss?()
        }
    }
}
