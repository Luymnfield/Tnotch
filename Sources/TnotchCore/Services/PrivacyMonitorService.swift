import CoreAudio
import CoreMediaIO
import Foundation

public struct PrivacyStatusSnapshot: Equatable, Sendable {
    public var isCameraActive: Bool
    public var isMicrophoneActive: Bool
    public var activeCameraNames: [String]
    public var activeMicrophoneNames: [String]

    public var isAnyActive: Bool {
        isCameraActive || isMicrophoneActive
    }

    public init(
        isCameraActive: Bool = false,
        isMicrophoneActive: Bool = false,
        activeCameraNames: [String] = [],
        activeMicrophoneNames: [String] = []
    ) {
        self.isCameraActive = isCameraActive
        self.isMicrophoneActive = isMicrophoneActive
        self.activeCameraNames = activeCameraNames
        self.activeMicrophoneNames = activeMicrophoneNames
    }

    public static func sample() -> PrivacyStatusSnapshot {
        PrivacyStatusSnapshot(
            isCameraActive: false,
            isMicrophoneActive: false,
            activeCameraNames: [],
            activeMicrophoneNames: []
        )
    }
}

/// Polls CoreMediaIO and CoreAudio hardware devices to detect active camera or microphone usage.
@MainActor
public final class PrivacyMonitorService: ObservableObject {
    @Published public private(set) var snapshot = PrivacyStatusSnapshot()

    private var timer: Timer?
    private let isDemo: Bool

    public init(isDemo: Bool = false) {
        self.isDemo = isDemo
    }

    public static func demo(cameraActive: Bool = false, micActive: Bool = false) -> PrivacyMonitorService {
        let svc = PrivacyMonitorService(isDemo: true)
        svc.snapshot = PrivacyStatusSnapshot(
            isCameraActive: cameraActive,
            isMicrophoneActive: micActive,
            activeCameraNames: cameraActive ? ["FaceTime HD Camera"] : [],
            activeMicrophoneNames: micActive ? ["MacBook Pro Microphone"] : []
        )
        return svc
    }

    public func start(interval: TimeInterval = 5.0) {
        guard !isDemo else { return }
        stop()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    public func refresh() {
        guard !isDemo else { return }
        let camNames = Self.activeCameraDevices()
        let micNames = Self.activeMicrophoneDevices()
        let next = PrivacyStatusSnapshot(
            isCameraActive: !camNames.isEmpty,
            isMicrophoneActive: !micNames.isEmpty,
            activeCameraNames: camNames,
            activeMicrophoneNames: micNames
        )
        if next != snapshot {
            snapshot = next
        }
    }

    private static func activeCameraDevices() -> [String] {
        var addr = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        var dataSize: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &addr, 0, nil, &dataSize) == noErr,
              dataSize > 0 else {
            return []
        }

        let count = Int(dataSize) / MemoryLayout<CMIODeviceID>.size
        var devices = [CMIODeviceID](repeating: 0, count: count)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &addr, 0, nil, dataSize, &used, &devices) == noErr else {
            return []
        }

        var active: [String] = []
        for device in devices {
            var runningAddr = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
            )
            var isRunning: UInt32 = 0
            let size = UInt32(MemoryLayout<UInt32>.size)
            var usedRunning: UInt32 = 0
            if CMIOObjectGetPropertyData(device, &runningAddr, 0, nil, size, &usedRunning, &isRunning) == noErr,
               isRunning != 0 {
                active.append(cameraDeviceName(device) ?? "Camera")
            }
        }
        return active
    }

    private static func cameraDeviceName(_ device: CMIODeviceID) -> String? {
        var nameAddr = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOObjectPropertyName),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        var cfName: CFString?
        let size = UInt32(MemoryLayout<CFString?>.size)
        var used: UInt32 = 0
        let status = withUnsafeMutablePointer(to: &cfName) { ptr in
            CMIOObjectGetPropertyData(device, &nameAddr, 0, nil, size, &used, ptr)
        }
        guard status == noErr, let cfName else { return nil }
        return cfName as String
    }

    private static func activeMicrophoneDevices() -> [String] {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &dataSize) == noErr,
              dataSize > 0 else {
            return []
        }

        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var devices = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &dataSize, &devices) == noErr else {
            return []
        }

        var active: [String] = []
        for device in devices {
            guard hasInputStreams(device) else { continue }
            var runningAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                mScope: kAudioObjectPropertyScopeInput,
                mElement: kAudioObjectPropertyElementMain
            )
            var isRunning: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(device, &runningAddr, 0, nil, &size, &isRunning) == noErr,
               isRunning != 0 {
                active.append(audioDeviceName(device) ?? "Microphone")
            }
        }
        return active
    }

    private static func hasInputStreams(_ device: AudioDeviceID) -> Bool {
        var streamAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(device, &streamAddr, 0, nil, &size) == noErr && size > 0
    }

    private static func audioDeviceName(_ device: AudioDeviceID) -> String? {
        var nameAddr = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfName: CFString?
        var size = UInt32(MemoryLayout<CFString?>.size)
        let status = withUnsafeMutablePointer(to: &cfName) { ptr in
            AudioObjectGetPropertyData(device, &nameAddr, 0, nil, &size, ptr)
        }
        guard status == noErr, let cfName else { return nil }
        return cfName as String
    }
}
