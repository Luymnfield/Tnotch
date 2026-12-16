import AppKit
import Foundation

public enum MediaPlayerSource: String, Sendable {
    case appleMusic = "Apple Music"
    case spotify = "Spotify"
    case none = "No Player Active"
}

public struct MediaPlaybackState: Sendable, Equatable {
    public var source: MediaPlayerSource
    public var isPlaying: Bool
    public var title: String
    public var artist: String
    public var album: String
    public var elapsedSeconds: Double
    public var durationSeconds: Double
    public var artworkData: Data?

    public var hasTrack: Bool {
        source != .none && !title.isEmpty
    }

    public var progress: Double {
        guard durationSeconds > 0 else { return 0 }
        return max(0, min(1, elapsedSeconds / durationSeconds))
    }

    public init(
        source: MediaPlayerSource = .none,
        isPlaying: Bool = false,
        title: String = "",
        artist: String = "",
        album: String = "",
        elapsedSeconds: Double = 0,
        durationSeconds: Double = 0,
        artworkData: Data? = nil
    ) {
        self.source = source
        self.isPlaying = isPlaying
        self.title = title
        self.artist = artist
        self.album = album
        self.elapsedSeconds = elapsedSeconds
        self.durationSeconds = durationSeconds
        self.artworkData = artworkData
    }

    public static func samplePlaying() -> MediaPlaybackState {
        MediaPlaybackState(
            source: .appleMusic,
            isPlaying: true,
            title: "Midnight City (Studio Mix)",
            artist: "M83",
            album: "Hurry Up, We're Dreaming",
            elapsedSeconds: 94,
            durationSeconds: 243,
            artworkData: nil
        )
    }
}

@MainActor
public final class MediaController: ObservableObject {
    @Published public private(set) var state: MediaPlaybackState

    private var pollTimer: Timer?
    private var isQuerying = false
    private var lastTrackKey = ""

    public init(state: MediaPlaybackState = MediaPlaybackState()) {
        self.state = state
    }

    public static func demo() -> MediaController {
        MediaController(state: .samplePlaying())
    }

    public func start(interval: TimeInterval = 2.0) {
        stop()
        refresh()
        pollTimer = Timer.scheduledTimer(withTimeInterval: max(1.0, interval), repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
    }

    public func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    public func refresh() {
        guard !isQuerying else { return }
        let runningBundles = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let musicRunning = runningBundles.contains("com.apple.Music")
        let spotifyRunning = runningBundles.contains("com.spotify.client")

        guard musicRunning || spotifyRunning else {
            if state.source != .none {
                state = MediaPlaybackState()
                lastTrackKey = ""
            }
            return
        }

        isQuerying = true
        let currentArtwork = state.artworkData
        let currentKey = lastTrackKey

        Task.detached(priority: .utility) {
            let fetched = Self.fetchPlaybackState(
                musicRunning: musicRunning,
                spotifyRunning: spotifyRunning,
                cachedTrackKey: currentKey,
                cachedArtwork: currentArtwork
            )
            await MainActor.run {
                self.state = fetched
                self.lastTrackKey = "\(fetched.source.rawValue)|\(fetched.title)|\(fetched.artist)|\(fetched.album)"
                self.isQuerying = false
            }
        }
    }

    public func togglePlayPause() {
        sendCommand(action: "playpause")
    }

    public func nextTrack() {
        sendCommand(action: "next track")
    }

    public func previousTrack() {
        sendCommand(action: "previous track")
    }

    public func launchAppleMusic() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Music") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    private func sendCommand(action: String) {
        let targetApp: String?
        switch state.source {
        case .appleMusic:
            targetApp = "Music"
        case .spotify:
            targetApp = "Spotify"
        case .none:
            let runningBundles = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
            if runningBundles.contains("com.apple.Music") {
                targetApp = "Music"
            } else if runningBundles.contains("com.spotify.client") {
                targetApp = "Spotify"
            } else {
                targetApp = nil
            }
        }

        guard let targetApp else { return }
        if action == "playpause" {
            state.isPlaying.toggle()
        }

        Task.detached(priority: .userInitiated) {
            let scriptSource = "tell application \"\(targetApp)\" to \(action)"
            _ = Self.runAppleScript(scriptSource)
            try? await Task.sleep(nanoseconds: 180_000_000)
            await MainActor.run {
                self.refresh()
            }
        }
    }

    nonisolated private static func fetchPlaybackState(
        musicRunning: Bool,
        spotifyRunning: Bool,
        cachedTrackKey: String,
        cachedArtwork: Data?
    ) -> MediaPlaybackState {
        if musicRunning, let music = queryAppleMusic(cachedTrackKey: cachedTrackKey, cachedArtwork: cachedArtwork) {
            if music.isPlaying || !spotifyRunning {
                return music
            }
        }
        if spotifyRunning, let spotify = querySpotify() {
            return spotify
        }
        return MediaPlaybackState()
    }

    nonisolated private static func queryAppleMusic(cachedTrackKey: String, cachedArtwork: Data?) -> MediaPlaybackState? {
        let script = """
        tell application "Music"
            set pState to (player state as string)
            if pState is "stopped" then return "STOPPED"
            try
                set tName to name of current track
                set tArtist to artist of current track
                set tAlbum to album of current track
                set tDur to duration of current track
                set tPos to player position
                return pState & "||" & tName & "||" & tArtist & "||" & tAlbum & "||" & (tDur as string) & "||" & (tPos as string)
            on error
                return "STOPPED"
            end try
        end tell
        """
        guard let output = runAppleScript(script)?.stringValue, output != "STOPPED" else {
            return nil
        }
        let parts = output.components(separatedBy: "||")
        guard parts.count >= 6 else { return nil }

        let title = parts[1]
        let artist = parts[2]
        let album = parts[3]
        let duration = Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 0
        let elapsed = Double(parts[5].replacingOccurrences(of: ",", with: ".")) ?? 0
        let isPlaying = parts[0].lowercased() == "playing"
        let key = "\(MediaPlayerSource.appleMusic.rawValue)|\(title)|\(artist)|\(album)"

        let artwork: Data?
        if key == cachedTrackKey, let cachedArtwork {
            artwork = cachedArtwork
        } else {
            artwork = fetchAppleMusicArtworkData()
        }

        return MediaPlaybackState(
            source: .appleMusic,
            isPlaying: isPlaying,
            title: title,
            artist: artist,
            album: album,
            elapsedSeconds: elapsed,
            durationSeconds: duration,
            artworkData: artwork
        )
    }

    nonisolated private static func fetchAppleMusicArtworkData() -> Data? {
        let script = """
        tell application "Music"
            try
                return raw data of artwork 1 of current track
            on error
                return ""
            end try
        end tell
        """
        guard let descriptor = runAppleScript(script) else { return nil }
        let data = descriptor.data
        return data.isEmpty ? nil : data
    }

    nonisolated private static func querySpotify() -> MediaPlaybackState? {
        let script = """
        tell application "Spotify"
            set pState to (player state as string)
            if pState is "stopped" then return "STOPPED"
            try
                set tName to name of current track
                set tArtist to artist of current track
                set tAlbum to album of current track
                set tDur to (duration of current track) / 1000.0
                set tPos to player position
                return pState & "||" & tName & "||" & tArtist & "||" & tAlbum & "||" & (tDur as string) & "||" & (tPos as string)
            on error
                return "STOPPED"
            end try
        end tell
        """
        guard let output = runAppleScript(script)?.stringValue, output != "STOPPED" else {
            return nil
        }
        let parts = output.components(separatedBy: "||")
        guard parts.count >= 6 else { return nil }
        return MediaPlaybackState(
            source: .spotify,
            isPlaying: parts[0].lowercased() == "playing",
            title: parts[1],
            artist: parts[2],
            album: parts[3],
            elapsedSeconds: Double(parts[5].replacingOccurrences(of: ",", with: ".")) ?? 0,
            durationSeconds: Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 0,
            artworkData: nil
        )
    }

    nonisolated private static func runAppleScript(_ source: String) -> NSAppleEventDescriptor? {
        var errorDict: NSDictionary?
        let script = NSAppleScript(source: source)
        let result = script?.executeAndReturnError(&errorDict)
        return result
    }
}
