import AppKit
import ApplicationServices
import CoreGraphics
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

public struct MirroredClockTimer: Equatable, Sendable {
    public let id: String
    public let title: String
    public let duration: TimeInterval
    public let remainingSeconds: TimeInterval
    public let isRunning: Bool
}

@MainActor
public final class UtilitiesManager: ObservableObject {
    @Published public private(set) var timerTotalSeconds: TimeInterval = 25 * 60
    @Published public private(set) var timerRemainingSeconds: TimeInterval = 25 * 60
    @Published public private(set) var isTimerRunning = false
    @Published public private(set) var isTimerActive = false
    @Published public private(set) var timerLabel = "Focus"
    @Published public private(set) var isTimerCompleted = false

    @Published public private(set) var mirroredClockTimer: MirroredClockTimer?

    @Published public private(set) var isKeepAwakeActive = false
    @Published public private(set) var keepAwakeDuration: KeepAwakeDuration = .indefinite
    @Published public private(set) var keepAwakeRemainingSeconds: TimeInterval?

    @Published public private(set) var isScreenCleanActive = false
    @Published public private(set) var isKeyboardCleanActive = false
    @Published public private(set) var keyboardCleanNeedsAccessibility = false

    private var ticker: Timer?
    private var clockPollTimer: Timer?
    private var assertionID: IOPMAssertionID = 0
    private var hasAssertion = false
    private var cleanWindows: [NSWindow] = []
    private var keyboardBannerWindow: NSWindow?
    private var keyboardEventTap: CFMachPort?
    private var keyboardTapRunLoopSource: CFRunLoopSource?
    private let isDemo: Bool

    public init(isDemo: Bool = false) {
        self.isDemo = isDemo
    }

    public static func demo() -> UtilitiesManager {
        let mgr = UtilitiesManager(isDemo: true)
        mgr.timerTotalSeconds = 25 * 60
        mgr.timerRemainingSeconds = 14 * 60 + 28
        mgr.isTimerRunning = true
        mgr.isTimerActive = true
        mgr.isKeepAwakeActive = true
        mgr.keepAwakeDuration = .oneHour
        mgr.keepAwakeRemainingSeconds = 42 * 60
        return mgr
    }

    /// Best active countdown to display in closed notch wing (built-in timer or mirrored Clock.app timer).
    public var activeWingCountdown: (seconds: TimeInterval, isRunning: Bool, fromClockApp: Bool)? {
        if isTimerActive {
            return (timerRemainingSeconds, isTimerRunning, false)
        }
        if let mirrored = mirroredClockTimer, mirrored.remainingSeconds > 0 {
            return (mirrored.remainingSeconds, mirrored.isRunning, true)
        }
        return nil
    }

    public var timerProgress: Double {
        guard timerTotalSeconds > 0 else { return 0 }
        return max(0, min(1, 1.0 - (timerRemainingSeconds / timerTotalSeconds)))
    }

    public func startClockMirroring(interval: TimeInterval = 5.0) {
        guard !isDemo else { return }
        clockPollTimer?.invalidate()
        refreshMirroredClockTimer()
        clockPollTimer = Timer.scheduledTimer(withTimeInterval: max(3.0, interval), repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshMirroredClockTimer()
            }
        }
    }

    public func stopClockMirroring() {
        clockPollTimer?.invalidate()
        clockPollTimer = nil
    }

    public func refreshMirroredClockTimer() {
        let timers = Self.readClockAppTimers(now: Date())
        mirroredClockTimer = timers.first(where: { $0.isRunning && $0.remainingSeconds > 0 })
            ?? timers.first(where: { $0.remainingSeconds > 0 })
    }

    nonisolated public static func readClockAppTimers(
        defaults: UserDefaults? = UserDefaults(suiteName: "com.apple.mobiletimerd"),
        now: Date = Date()
    ) -> [MirroredClockTimer] {
        guard let root = defaults?.dictionary(forKey: "MTTimers"),
              let list = root["MTTimers"] as? [[String: Any]] else {
            return []
        }

        var results: [MirroredClockTimer] = []
        for entry in list {
            guard let inner = entry["$MTTimer"] as? [String: Any] else { continue }
            let state = (inner["MTTimerState"] as? Int) ?? 1
            // Apple MobileTimer: 3 == running, 2 == paused, 1 == stopped
            guard state == 3 || state == 2 else { continue }
            let duration = (inner["MTTimerDuration"] as? Double) ?? 0
            let id = (inner["MTTimerID"] as? String) ?? UUID().uuidString
            let rawTitle = (inner["MTTimerTitle"] as? String) ?? "Timer"
            let title = rawTitle == "CURRENT_TIMER" ? "Clock Timer" : rawTitle

            var remaining: Double = 0
            if let fireTime = inner["MTTimerFireTime"] as? [String: Any] {
                if let dateDict = fireTime["$MTTimerDate"] as? [String: Any],
                   let fireDate = dateDict["MTTimerDate"] as? Date {
                    remaining = max(0, fireDate.timeIntervalSince(now))
                } else if let intervalDict = fireTime["$MTTimerTimeInterval"] as? [String: Any],
                          let interval = intervalDict["MTTimerTimeInterval"] as? Double {
                    remaining = max(0, interval)
                }
            }

            if remaining > 0 {
                results.append(
                    MirroredClockTimer(
                        id: id,
                        title: title,
                        duration: duration,
                        remainingSeconds: remaining,
                        isRunning: state == 3
                    )
                )
            }
        }
        return results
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

    // MARK: - Clean Keyboard Lock

    public func toggleCleanKeyboard() {
        if isKeyboardCleanActive {
            deactivateCleanKeyboard()
        } else {
            activateCleanKeyboard()
        }
    }

    public func activateCleanKeyboard() {
        deactivateCleanKeyboard()
        let trusted = AXIsProcessTrusted()
        guard trusted else {
            keyboardCleanNeedsAccessibility = true
            let opts = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(opts)
            return
        }
        keyboardCleanNeedsAccessibility = false

        let mask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)

        let callback: CGEventTapCallBack = { _, type, event, _ in
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                return Unmanaged.passUnretained(event)
            }
            return nil // Swallow key presses while wiping keyboard
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: callback,
            userInfo: nil
        ) else {
            keyboardCleanNeedsAccessibility = true
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        keyboardEventTap = tap
        keyboardTapRunLoopSource = source
        isKeyboardCleanActive = true
        showKeyboardUnlockBanner()
    }

    public func deactivateCleanKeyboard() {
        if let tap = keyboardEventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = keyboardTapRunLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        keyboardEventTap = nil
        keyboardTapRunLoopSource = nil
        keyboardBannerWindow?.orderOut(nil)
        keyboardBannerWindow = nil
        isKeyboardCleanActive = false
    }

    private func showKeyboardUnlockBanner() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let width: CGFloat = 320
        let height: CGFloat = 54
        let rect = NSRect(
            x: screen.frame.midX - width / 2,
            y: screen.frame.midY - height / 2,
            width: width,
            height: height
        )
        let win = CleanKeyboardUnlockWindow(
            contentRect: rect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        win.level = .screenSaver
        win.isOpaque = false
        win.backgroundColor = .clear
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        win.onUnlock = { [weak self] in
            Task { @MainActor in
                self?.deactivateCleanKeyboard()
            }
        }
        win.makeKeyAndOrderFront(nil)
        keyboardBannerWindow = win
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

private final class CleanKeyboardUnlockWindow: NSWindow {
    var onUnlock: (() -> Void)?

    override init(contentRect: NSRect, styleMask style: NSWindow.StyleMask, backing backingStoreType: NSWindow.BackingStoreType, defer flag: Bool) {
        super.init(contentRect: contentRect, styleMask: style, backing: backingStoreType, defer: flag)
        let box = NSVisualEffectView(frame: NSRect(origin: .zero, size: contentRect.size))
        box.material = .hudWindow
        box.state = .active
        box.wantsLayer = true
        box.layer?.cornerRadius = 16

        let label = NSTextField(labelWithString: "Keyboard Locked for Cleaning · Click Here to Unlock")
        label.font = .systemFont(ofSize: 12.5, weight: .semibold)
        label.textColor = .white
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: box.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: box.centerYAnchor)
        ])
        contentView = box
    }

    override func mouseDown(with event: NSEvent) {
        onUnlock?()
    }
}
