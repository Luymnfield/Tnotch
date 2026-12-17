import AppKit
import CoreGraphics
import Foundation

public enum FullscreenHidePolicy: String, CaseIterable, Codable, Identifiable, Sendable {
    case never = "Always Show"
    case alwaysInFullscreen = "Hide in Fullscreen"
    case fullscreenMediaOnly = "Hide in Fullscreen Video"

    public var id: String { rawValue }
}

/// Detects fullscreen applications (including fullscreen video/games) on the active screen.
@MainActor
public final class FullscreenMonitorService: ObservableObject {
    @Published public private(set) var isFullscreenAppActive = false

    private var timer: Timer?
    private let isDemo: Bool

    public init(isDemo: Bool = false) {
        self.isDemo = isDemo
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

    public func refresh(targetScreenFrame: CGRect? = nil) {
        guard !isDemo else { return }
        let screenFrame = targetScreenFrame ?? NSScreen.main?.frame ?? CGRect(x: 0, y: 0, width: 1728, height: 1117)
        isFullscreenAppActive = Self.detectFullscreenWindow(on: screenFrame)
    }

    public static func detectFullscreenWindow(on screenFrame: CGRect) -> Bool {
        guard let windowList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return false
        }

        let ownPID = ProcessInfo.processInfo.processIdentifier
        for win in windowList {
            guard let pid = win[kCGWindowOwnerPID as String] as? pid_t, pid != ownPID else { continue }
            guard let layer = win[kCGWindowLayer as String] as? Int, layer == 0 else { continue }
            guard let owner = win[kCGWindowOwnerName as String] as? String,
                  owner != "Window Server",
                  owner != "Dock",
                  owner != "Finder" else {
                continue
            }
            guard let boundsDict = win[kCGWindowBounds as String] as? [String: Any],
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else {
                continue
            }
            let widthMatch = abs(bounds.width - screenFrame.width) <= 4
            let heightMatch = abs(bounds.height - screenFrame.height) <= 4
            if widthMatch && heightMatch {
                return true
            }
        }
        return false
    }
}
