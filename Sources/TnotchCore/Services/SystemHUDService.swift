import AppKit
import AudioToolbox
import CoreAudio
import CoreGraphics
import CoreWLAN
import Foundation
import IOKit
import IOKit.ps
import Network

public enum NotchOSDStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case notchWings = "Notch Wings"
    case circular = "Circular Ring"
    case vertical = "Vertical Pill"

    public var id: String { rawValue }
}

public enum NotchHUDKind: Equatable, Sendable {
    case volume(level: Double, isMuted: Bool)
    case brightness(level: Double)
    case keyboardBacklight(level: Double)
    case wifi(connected: Bool, networkName: String, isHotspot: Bool)
    case charging(percent: Int, watts: Int?, isCharging: Bool)
    case bluetooth(deviceName: String, batteryPercent: Int?, leftBattery: Int?, rightBattery: Int?, caseBattery: Int?, symbolName: String, isConnected: Bool)
    case capsLock(isOn: Bool)
    case focusMode(isEnabled: Bool, name: String)
    case custom(title: String, subtitle: String?, symbolName: String)
}

public struct NotchHUDItem: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let kind: NotchHUDKind
    public let triggeredAt: Date

    public init(id: UUID = UUID(), kind: NotchHUDKind, triggeredAt: Date = Date()) {
        self.id = id
        self.kind = kind
        self.triggeredAt = triggeredAt
    }

    public var title: String {
        switch kind {
        case .volume(_, let muted):
            return muted ? "Muted" : "Volume"
        case .brightness:
            return "Brightness"
        case .keyboardBacklight:
            return "Keyboard"
        case .wifi(let connected, let name, let hotspot):
            if !connected { return "Offline" }
            return hotspot ? "Hotspot · \(name)" : name
        case .charging(_, let watts, let isCharging):
            if let watts, watts > 0 {
                return isCharging ? "Charging · \(watts)W" : "Power · \(watts)W"
            }
            return isCharging ? "Charging" : "AC Power"
        case .bluetooth(let name, _, _, _, _, _, let connected):
            return connected ? name : "\(name) Disconnected"
        case .capsLock(let isOn):
            return isOn ? "Caps Lock On" : "Caps Lock Off"
        case .focusMode(let isEnabled, let name):
            return isEnabled ? name : "Focus Off"
        case .custom(let title, _, _):
            return title
        }
    }

    public var symbolName: String {
        switch kind {
        case .volume(let level, let muted):
            if muted || level <= 0.01 { return "speaker.slash.fill" }
            if level < 0.33 { return "speaker.wave.1.fill" }
            if level < 0.66 { return "speaker.wave.2.fill" }
            return "speaker.wave.3.fill"
        case .brightness(let level):
            return level < 0.45 ? "sun.min.fill" : "sun.max.fill"
        case .keyboardBacklight:
            return "light.max"
        case .wifi(let connected, _, let hotspot):
            if !connected { return "wifi.slash" }
            return hotspot ? "personalhotspot" : "wifi"
        case .charging(_, _, let isCharging):
            return isCharging ? "bolt.fill" : "powerplug.fill"
        case .bluetooth(_, _, _, _, _, let symbol, _):
            return symbol
        case .capsLock(let isOn):
            return isOn ? "capslock.fill" : "capslock"
        case .focusMode(let isEnabled, _):
            return isEnabled ? "moon.fill" : "moon"
        case .custom(_, _, let symbol):
            return symbol
        }
    }

    public var progressValue: Double? {
        switch kind {
        case .volume(let level, let muted):
            return muted ? 0 : level
        case .brightness(let level):
            return min(1.0, max(0, level))
        case .keyboardBacklight(let level):
            return min(1.0, max(0, level))
        case .charging(let pct, _, _):
            return Double(max(0, min(100, pct))) / 100.0
        case .bluetooth(_, let pct, _, _, _, _, _):
            if let pct { return Double(max(0, min(100, pct))) / 100.0 }
            return nil
        default:
            return nil
        }
    }

    public var trailingBadgeText: String? {
        switch kind {
        case .volume(let level, let muted):
            return muted ? "0%" : "\(Int((level * 100).rounded()))%"
        case .brightness(let level):
            return "\(Int((level * 100).rounded()))%"
        case .keyboardBacklight(let level):
            return "\(Int((level * 100).rounded()))%"
        case .wifi(let connected, _, _):
            return connected ? "Online" : "No Net"
        case .charging(let pct, _, _):
            return "\(pct)%"
        case .bluetooth(_, let pct, let left, let right, _, _, let connected):
            guard connected else { return "Off" }
            if let left, let right {
                return "L\(left) R\(right)"
            }
            if let pct {
                return "\(pct)%"
            }
            return "Ready"
        case .capsLock(let isOn):
            return isOn ? "A" : "a"
        case .focusMode(let isEnabled, _):
            return isEnabled ? "DND" : "Off"
        case .custom(_, let subtitle, _):
            return subtitle
        }
    }
}

public struct CustomLiveActivity: Equatable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let symbolName: String
    public let progress: Double?
}

@MainActor
public final class SystemHUDService: ObservableObject {
    @Published public private(set) var activeHUD: NotchHUDItem?
    @Published public private(set) var isScreenRecording = false
    @Published public private(set) var isOnline = true
    @Published public private(set) var wifiName = "Wi-Fi"
    @Published public private(set) var customLiveActivity: CustomLiveActivity?
    @Published public private(set) var currentVolume: Double = 0.5
    @Published public private(set) var isMuted: Bool = false
    @Published public private(set) var isCapsLockOn: Bool = false
    @Published public private(set) var isFocusActive: Bool = false
    @Published public private(set) var isBetterDisplayRunning: Bool = false

    private var dismissTask: Task<Void, Never>?
    private var pollTimer: Timer?
    private var pathMonitor: NWPathMonitor?
    private var flagsMonitor: Any?

    private var observedOutputDeviceID: AudioObjectID = kAudioObjectUnknown
    private var lastBrightness: Float?
    private var lastPluggedIn: Bool?
    private var lastLowBatteryWarned: Bool = false
    private var suppressInitialEvents = true

    private let displayServicesHandle: UnsafeMutableRawPointer?
    private typealias GetBrightnessFn = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightnessFn = @convention(c) (UInt32, Float) -> Int32
    private let getBrightnessFn: GetBrightnessFn?
    private let setBrightnessFn: SetBrightnessFn?

    public init() {
        let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
        self.displayServicesHandle = handle
        if let handle, let getSym = dlsym(handle, "DisplayServicesGetBrightness") {
            self.getBrightnessFn = unsafeBitCast(getSym, to: GetBrightnessFn.self)
        } else {
            self.getBrightnessFn = nil
        }
        if let handle, let setSym = dlsym(handle, "DisplayServicesSetBrightness") {
            self.setBrightnessFn = unsafeBitCast(setSym, to: SetBrightnessFn.self)
        } else {
            self.setBrightnessFn = nil
        }
    }

    public static func demo(hud: NotchHUDKind? = nil) -> SystemHUDService {
        let svc = SystemHUDService()
        if let hud {
            svc.activeHUD = NotchHUDItem(kind: hud)
        }
        return svc
    }

    public func start(pollInterval: TimeInterval = 2.5) {
        stop()
        suppressInitialEvents = true
        refreshVolumeState(showHUD: false)
        lastBrightness = readDisplayBrightness()
        lastPluggedIn = readPowerPluggedState().plugged
        isCapsLockOn = CGEventSource.flagsState(.combinedSessionState).contains(.maskAlphaShift)
        isFocusActive = readFocusAssertionsActive()
        isBetterDisplayRunning = detectBetterDisplayOrLunar()

        installCoreAudioListeners()
        installCapsLockMonitor()
        startNetworkMonitor()

        pollTimer = Timer.scheduledTimer(withTimeInterval: max(1.0, pollInterval), repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollHardwareChanges()
            }
        }

        Task {
            try? await Task.sleep(nanoseconds: 800_000_000)
            self.suppressInitialEvents = false
        }
    }

    public func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        pathMonitor?.cancel()
        pathMonitor = nil
        dismissTask?.cancel()
        dismissTask = nil
        if let flagsMonitor {
            NSEvent.removeMonitor(flagsMonitor)
            self.flagsMonitor = nil
        }
    }

    public func triggerHUD(_ kind: NotchHUDKind, duration: TimeInterval = 2.3) {
        dismissTask?.cancel()
        activeHUD = NotchHUDItem(kind: kind)
        dismissTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(max(0.8, duration) * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self.activeHUD = nil
        }
    }

    public func dismissHUD() {
        dismissTask?.cancel()
        activeHUD = nil
    }

    public func setLiveActivity(_ activity: CustomLiveActivity?) {
        customLiveActivity = activity
    }

    public func setSystemVolume(_ scalar: Double) {
        let clamped = Float(max(0, min(1, scalar)))
        let devID = defaultOutputDeviceID()
        guard devID != kAudioObjectUnknown else { return }

        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var vol = clamped
        let status = AudioObjectSetPropertyData(devID, &addr, 0, nil, UInt32(MemoryLayout<Float>.size), &vol)
        if status == noErr {
            currentVolume = Double(clamped)
            isMuted = clamped <= 0.001
        }
    }

    public func setSystemBrightness(_ scalar: Double) {
        let clamped = Float(max(0.05, min(1.0, scalar)))
        if let setBrightnessFn {
            _ = setBrightnessFn(CGMainDisplayID(), clamped)
            lastBrightness = clamped
        }
    }

    public func stopScreenRecordingIfPossible() {
        for app in NSWorkspace.shared.runningApplications {
            if app.bundleIdentifier == "com.apple.screencaptureui" {
                app.terminate()
            }
        }
        isScreenRecording = false
    }

    // MARK: - CoreAudio Volume & Mute

    private func defaultOutputDeviceID() -> AudioObjectID {
        var devID: AudioObjectID = kAudioObjectUnknown
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &devID)
        return status == noErr ? devID : kAudioObjectUnknown
    }

    private func installCoreAudioListeners() {
        var defaultAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &defaultAddr, DispatchQueue.main) { [weak self] _, _ in
            Task { @MainActor in
                self?.attachOutputDeviceListeners()
            }
        }
        attachOutputDeviceListeners()
    }

    private func attachOutputDeviceListeners() {
        let devID = defaultOutputDeviceID()
        guard devID != kAudioObjectUnknown, devID != observedOutputDeviceID else { return }
        observedOutputDeviceID = devID

        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectAddPropertyListenerBlock(devID, &volAddr, DispatchQueue.main) { [weak self] _, _ in
            Task { @MainActor in
                self?.refreshVolumeState(showHUD: true)
            }
        }

        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectAddPropertyListenerBlock(devID, &muteAddr, DispatchQueue.main) { [weak self] _, _ in
            Task { @MainActor in
                self?.refreshVolumeState(showHUD: true)
            }
        }
    }

    private func refreshVolumeState(showHUD: Bool) {
        let devID = defaultOutputDeviceID()
        guard devID != kAudioObjectUnknown else { return }

        var vol: Float = Float(currentVolume)
        var volSize = UInt32(MemoryLayout<Float>.size)
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectGetPropertyData(devID, &volAddr, 0, nil, &volSize, &vol) == noErr {
            currentVolume = Double(max(0, min(1, vol)))
        }

        var muteVal: UInt32 = 0
        var muteSize = UInt32(MemoryLayout<UInt32>.size)
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectGetPropertyData(devID, &muteAddr, 0, nil, &muteSize, &muteVal) == noErr {
            isMuted = (muteVal != 0)
        }

        if showHUD && !suppressInitialEvents {
            triggerHUD(.volume(level: currentVolume, isMuted: isMuted))
        }
    }

    // MARK: - Network Monitor

    private func startNetworkMonitor() {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            let hotspot = path.isExpensive && path.usesInterfaceType(.wifi)
            let interfaceSSID = CWWiFiClient.shared().interface()?.ssid()
            let label = interfaceSSID ?? (path.usesInterfaceType(.wiredEthernet) ? "Ethernet" : "Wi-Fi")

            Task { @MainActor in
                guard let self else { return }
                let changed = (self.isOnline != online) || (online && self.wifiName != label)
                self.isOnline = online
                self.wifiName = label
                if changed && !self.suppressInitialEvents {
                    self.triggerHUD(.wifi(connected: online, networkName: label, isHotspot: hotspot), duration: 2.6)
                }
            }
        }
        monitor.start(queue: DispatchQueue(label: "com.toolula.tnotch.nwmonitor"))
        pathMonitor = monitor
    }

    // MARK: - Brightness, Power & Screen Recording Poll

    private func pollHardwareChanges() {
        // 1. Brightness delta
        if let currentB = readDisplayBrightness() {
            if let prev = lastBrightness, abs(currentB - prev) > 0.012, !suppressInitialEvents {
                triggerHUD(.brightness(level: Double(currentB)))
            }
            lastBrightness = currentB
        }

        // 2. Charging attach/detach delta & low-battery chime
        let power = readPowerPluggedState()
        if let prevPlug = lastPluggedIn, prevPlug != power.plugged, !suppressInitialEvents {
            if power.plugged {
                triggerHUD(.charging(percent: power.percent ?? 100, watts: power.watts, isCharging: power.charging), duration: 2.8)
            }
        }
        if let pct = power.percent, !power.plugged, pct <= 15, !lastLowBatteryWarned, !suppressInitialEvents {
            lastLowBatteryWarned = true
            SoundFeedbackService.shared.play(.lowBattery)
            triggerHUD(.charging(percent: pct, watts: nil, isCharging: false), duration: 2.8)
        } else if (power.percent ?? 100) > 20 || power.plugged {
            lastLowBatteryWarned = false
        }
        lastPluggedIn = power.plugged

        // 3. Focus / DND & BetterDisplay detection
        isBetterDisplayRunning = detectBetterDisplayOrLunar()
        let focusNow = readFocusAssertionsActive()
        if focusNow != isFocusActive {
            isFocusActive = focusNow
            if !suppressInitialEvents {
                triggerHUD(.focusMode(isEnabled: focusNow, name: "Do Not Disturb"), duration: 2.2)
            }
        }

        // 4. Screen recording indicator
        let recordingActive = detectScreenRecording()
        if recordingActive != isScreenRecording {
            isScreenRecording = recordingActive
        }
    }

    private func installCapsLockMonitor() {
        if let flagsMonitor {
            NSEvent.removeMonitor(flagsMonitor)
        }
        flagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let capsOn = event.modifierFlags.contains(.capsLock)
            Task { @MainActor in
                guard let self, capsOn != self.isCapsLockOn else { return }
                self.isCapsLockOn = capsOn
                self.triggerHUD(.capsLock(isOn: capsOn), duration: 1.6)
            }
        }
    }

    private func detectBetterDisplayOrLunar() -> Bool {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        return running.contains("pro.betterdisplay.BetterDisplay") || running.contains("fyi.lunar.Lunar")
    }

    private func readFocusAssertionsActive() -> Bool {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/DoNotDisturb/DB/Assertions.json")
        guard let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let records = json["data"] as? [[String: Any]] else {
            return false
        }
        for rec in records {
            if let store = rec["storeAssertionRecords"] as? [[String: Any]], !store.isEmpty {
                return true
            }
        }
        return false
    }

    public func readDisplayBrightness() -> Float? {
        guard let getBrightnessFn else { return nil }
        var value: Float = 0
        let status = getBrightnessFn(CGMainDisplayID(), &value)
        return status == 0 ? value : nil
    }

    private func readPowerPluggedState() -> (plugged: Bool, charging: Bool, percent: Int?, watts: Int?) {
        var plugged = false
        var charging = false
        var pct: Int?
        var watts: Int?

        if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] {
            for ps in list {
                if let desc = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any] {
                    if let cur = desc[kIOPSCurrentCapacityKey] as? Int,
                       let maxCap = desc[kIOPSMaxCapacityKey] as? Int, maxCap > 0 {
                        pct = Int((Double(cur) / Double(maxCap) * 100.0).rounded())
                    }
                    charging = (desc[kIOPSIsChargingKey] as? Bool) ?? false
                    if let state = desc[kIOPSPowerSourceStateKey] as? String {
                        plugged = (state == kIOPSACPowerValue)
                    }
                }
            }
        }

        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        if service != 0 {
            defer { IOObjectRelease(service) }
            if let props = IORegistryEntryCreateCFProperty(service, "AdapterDetails" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any],
               let w = props["Watts"] as? Int {
                watts = w
            }
        }
        return (plugged, charging, pct, watts)
    }

    private func detectScreenRecording() -> Bool {
        let runningBundles = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        if runningBundles.contains("com.apple.screencaptureui") {
            // Confirm active screencapture recording HUD window exists (not just screenshot selection)
            if let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] {
                for win in list {
                    let owner = (win[kCGWindowOwnerName as String] as? String) ?? ""
                    let name = (win[kCGWindowName as String] as? String) ?? ""
                    if owner.localizedCaseInsensitiveContains("screencapture") && name.localizedCaseInsensitiveContains("Stop") {
                        return true
                    }
                }
            }
        }
        return false
    }
}
