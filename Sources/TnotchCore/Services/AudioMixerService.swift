import AppKit
import CoreAudio
import Foundation

public struct AppAudioChannel: Identifiable, Equatable, Sendable {
    public let id: String
    public let bundleID: String
    public let appName: String
    public let pid: pid_t
    public var volume: Double // 0...1
    public var isMuted: Bool
    public let supportsDirectControl: Bool

    public init(
        id: String? = nil,
        bundleID: String,
        appName: String,
        pid: pid_t,
        volume: Double = 1.0,
        isMuted: Bool = false,
        supportsDirectControl: Bool = true
    ) {
        self.id = id ?? "\(bundleID)-\(pid)"
        self.bundleID = bundleID
        self.appName = appName
        self.pid = pid
        self.volume = volume
        self.isMuted = isMuted
        self.supportsDirectControl = supportsDirectControl
    }
}

@MainActor
public final class AudioMixerService: ObservableObject {
    @Published public private(set) var channels: [AppAudioChannel] = []

    private var savedLevels: [String: (volume: Double, muted: Bool)] = [:]
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public static func demo() -> AudioMixerService {
        let svc = AudioMixerService()
        svc.channels = [
            AppAudioChannel(bundleID: "com.apple.Music", appName: "Music", pid: 101, volume: 0.82, isMuted: false, supportsDirectControl: true),
            AppAudioChannel(bundleID: "com.google.Chrome", appName: "Chrome", pid: 102, volume: 0.65, isMuted: false, supportsDirectControl: true),
            AppAudioChannel(bundleID: "us.zoom.xos", appName: "zoom.us", pid: 103, volume: 1.0, isMuted: true, supportsDirectControl: false)
        ]
        return svc
    }

    public func refreshActiveAudioApps() {
        let active = Self.queryActiveCoreAudioProcesses()
        var merged: [AppAudioChannel] = []
        for proc in active {
            let stored = savedLevels[proc.bundleID]
            let vol = stored?.volume ?? proc.volume
            let muted = stored?.muted ?? proc.isMuted
            merged.append(
                AppAudioChannel(
                    bundleID: proc.bundleID,
                    appName: proc.appName,
                    pid: proc.pid,
                    volume: vol,
                    isMuted: muted,
                    supportsDirectControl: proc.supportsDirectControl
                )
            )
        }
        channels = merged
    }

    public func setVolume(_ volume: Double, for channel: AppAudioChannel) {
        let clamped = max(0, min(1, volume))
        savedLevels[channel.bundleID] = (clamped, clamped <= 0.001)
        if let idx = channels.firstIndex(where: { $0.id == channel.id }) {
            channels[idx].volume = clamped
            channels[idx].isMuted = clamped <= 0.001
        }
        applyAppVolume(bundleID: channel.bundleID, volume: clamped)
    }

    public func toggleMute(for channel: AppAudioChannel) {
        let nextMuted = !channel.isMuted
        let nextVol = nextMuted ? 0.0 : max(0.35, channel.volume == 0 ? 0.75 : channel.volume)
        savedLevels[channel.bundleID] = (channel.volume > 0 ? channel.volume : 0.75, nextMuted)
        if let idx = channels.firstIndex(where: { $0.id == channel.id }) {
            channels[idx].isMuted = nextMuted
            if !nextMuted && channels[idx].volume == 0 {
                channels[idx].volume = 0.75
            }
        }
        applyAppVolume(bundleID: channel.bundleID, volume: nextMuted ? 0 : nextVol)
    }

    private func applyAppVolume(bundleID: String, volume: Double) {
        let pct = Int((volume * 100).rounded())
        Task.detached(priority: .userInitiated) {
            switch bundleID {
            case "com.apple.Music":
                _ = Self.runAppleScript("tell application \"Music\" to set sound volume to \(pct)")
            case "com.spotify.client":
                _ = Self.runAppleScript("tell application \"Spotify\" to set sound volume to \(pct)")
            case "org.videolan.vlc":
                let vlcVol = Int((volume * 256).rounded())
                _ = Self.runAppleScript("tell application \"VLC\" to set audio volume to \(vlcVol)")
            default:
                break
            }
        }
    }

    nonisolated private static func queryActiveCoreAudioProcesses() -> [AppAudioChannel] {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr,
              size > 0 else {
            return []
        }

        let count = Int(size) / MemoryLayout<AudioObjectID>.size
        var processIDs = [AudioObjectID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &processIDs) == noErr else {
            return []
        }

        var results: [AppAudioChannel] = []
        var seenBundles = Set<String>()

        for objID in processIDs {
            var running: UInt32 = 0
            var runSize = UInt32(MemoryLayout<UInt32>.size)
            var runAddr = AudioObjectPropertyAddress(
                mSelector: kAudioProcessPropertyIsRunningOutput,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            _ = AudioObjectGetPropertyData(objID, &runAddr, 0, nil, &runSize, &running)
            guard running != 0 else { continue }

            var pid: pid_t = 0
            var pidSize = UInt32(MemoryLayout<pid_t>.size)
            var pidAddr = AudioObjectPropertyAddress(
                mSelector: kAudioProcessPropertyPID,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            _ = AudioObjectGetPropertyData(objID, &pidAddr, 0, nil, &pidSize, &pid)

            var bundleID = ""
            var cfBundle: Unmanaged<CFString>?
            var bundleSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            var bundleAddr = AudioObjectPropertyAddress(
                mSelector: kAudioProcessPropertyBundleID,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            if AudioObjectGetPropertyData(objID, &bundleAddr, 0, nil, &bundleSize, &cfBundle) == noErr,
               let str = cfBundle?.takeRetainedValue() as String? {
                bundleID = str
            }

            let app = NSRunningApplication(processIdentifier: pid)
            let resolvedBundle = bundleID.isEmpty ? (app?.bundleIdentifier ?? "pid.\(pid)") : bundleID
            guard seenBundles.insert(resolvedBundle).inserted else { continue }
            let name = app?.localizedName ?? resolvedBundle.split(separator: ".").last.map(String.init) ?? "Audio App"
            let controllable = ["com.apple.Music", "com.spotify.client", "org.videolan.vlc"].contains(resolvedBundle)

            var vol = 1.0
            if resolvedBundle == "com.apple.Music",
               let out = runAppleScript("tell application \"Music\" to return sound volume")?.int32Value {
                vol = max(0, min(1, Double(out) / 100.0))
            } else if resolvedBundle == "com.spotify.client",
                      let out = runAppleScript("tell application \"Spotify\" to return sound volume")?.int32Value {
                vol = max(0, min(1, Double(out) / 100.0))
            }

            results.append(
                AppAudioChannel(
                    bundleID: resolvedBundle,
                    appName: name,
                    pid: pid,
                    volume: vol,
                    isMuted: vol <= 0.001,
                    supportsDirectControl: controllable
                )
            )
        }
        return results
    }

    nonisolated private static func runAppleScript(_ source: String) -> NSAppleEventDescriptor? {
        var err: NSDictionary?
        return NSAppleScript(source: source)?.executeAndReturnError(&err)
    }
}
