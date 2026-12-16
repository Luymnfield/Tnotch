import AppKit
import CoreGraphics
import Foundation

/// Pure screen metrics extracted from `NSScreen` for deterministic geometry math and testing.
public struct DisplayGeometryInput: Sendable, Equatable {
    public let displayID: UInt32
    public let localizedName: String
    public let screenFrame: CGRect
    public let visibleFrame: CGRect
    public let auxiliaryTopLeftArea: CGRect?
    public let auxiliaryTopRightArea: CGRect?
    public let backingScaleFactor: CGFloat

    public init(
        displayID: UInt32,
        localizedName: String,
        screenFrame: CGRect,
        visibleFrame: CGRect,
        auxiliaryTopLeftArea: CGRect?,
        auxiliaryTopRightArea: CGRect?,
        backingScaleFactor: CGFloat = 2.0
    ) {
        self.displayID = displayID
        self.localizedName = localizedName
        self.screenFrame = screenFrame
        self.visibleFrame = visibleFrame
        self.auxiliaryTopLeftArea = auxiliaryTopLeftArea
        self.auxiliaryTopRightArea = auxiliaryTopRightArea
        self.backingScaleFactor = backingScaleFactor
    }

    @MainActor
    public init(screen: NSScreen) {
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        self.displayID = number?.uint32Value ?? 0
        self.localizedName = screen.localizedName
        self.screenFrame = screen.frame
        self.visibleFrame = screen.visibleFrame
        self.auxiliaryTopLeftArea = screen.auxiliaryTopLeftArea
        self.auxiliaryTopRightArea = screen.auxiliaryTopRightArea
        self.backingScaleFactor = screen.backingScaleFactor
    }

    /// True when macOS reports both top-left and top-right auxiliary menu areas flanking a hardware camera notch.
    public var hasHardwareNotch: Bool {
        guard let left = auxiliaryTopLeftArea, let right = auxiliaryTopRightArea else {
            return false
        }
        let gap = screenFrame.width - left.width - right.width
        return left.width > 0 && right.width > 0 && gap > 40 && gap < screenFrame.width * 0.5
    }

    /// Physical camera housing width on notched displays, or a compact pill core width on non-notched displays.
    public var hardwareNotchWidth: CGFloat {
        guard hasHardwareNotch,
              let left = auxiliaryTopLeftArea,
              let right = auxiliaryTopRightArea else {
            return 0
        }
        return max(120, screenFrame.width - left.width - right.width)
    }

    /// Menu bar / hardware notch height derived from auxiliary areas or visibleFrame delta.
    public var hardwareNotchHeight: CGFloat {
        if hasHardwareNotch,
           let left = auxiliaryTopLeftArea,
           let right = auxiliaryTopRightArea {
            let auxHeight = max(left.height, right.height)
            if auxHeight > 20 {
                return auxHeight
            }
        }
        let menuDelta = screenFrame.maxY - visibleFrame.maxY
        return menuDelta > 20 ? menuDelta : 34
    }
}

public enum NotchLayoutStyle: String, Codable, CaseIterable, Sendable {
    case standard
    case minimalistic
}

public struct NotchMetrics: Sendable, Equatable {
    public let hasHardwareNotch: Bool
    public let isTopFlush: Bool
    public let cameraCoreWidth: CGFloat
    public let collapsedHeight: CGFloat
    public let leftWingWidth: CGFloat
    public let rightWingWidth: CGFloat
    public let topMargin: CGFloat
    public let collapsedFrame: CGRect
    public let expandedFrame: CGRect
    public let containerWindowFrame: CGRect

    public var collapsedWidth: CGFloat {
        collapsedFrame.width
    }

    public var expandedWidth: CGFloat {
        expandedFrame.width
    }

    public var expandedHeight: CGFloat {
        expandedFrame.height
    }
}

public enum NotchGeometryCalculator {
    public static let defaultExpandedSize = CGSize(width: 632, height: 222)

    public static func calculate(
        for display: DisplayGeometryInput,
        style: NotchLayoutStyle = .standard,
        leftWingContentWidth: CGFloat = 112,
        rightWingContentWidth: CGFloat = 112,
        externalTopMargin: CGFloat = 6,
        expandedSize: CGSize = defaultExpandedSize
    ) -> NotchMetrics {
        let hasNotch = display.hasHardwareNotch
        let topMargin: CGFloat = hasNotch ? 0 : max(0, min(12, externalTopMargin))
        let isTopFlush = hasNotch || topMargin == 0

        let baseHeight: CGFloat
        if hasNotch {
            baseHeight = max(32, min(42, display.hardwareNotchHeight))
        } else {
            baseHeight = style == .minimalistic ? 30 : 34
        }

        let coreWidth: CGFloat
        if hasNotch {
            coreWidth = display.hardwareNotchWidth
        } else {
            coreWidth = style == .minimalistic ? 92 : 112
        }

        let maxAllowedWing: CGFloat
        if hasNotch,
           let leftAux = display.auxiliaryTopLeftArea,
           let rightAux = display.auxiliaryTopRightArea {
            let safeAux = min(leftAux.width, rightAux.width) - 24
            maxAllowedWing = max(56, min(180, safeAux))
        } else {
            maxAllowedWing = max(56, min(180, (display.screenFrame.width - coreWidth) * 0.25))
        }

        let minWing: CGFloat = style == .minimalistic ? 44 : 68
        let clampedLeft = max(minWing, min(maxAllowedWing, leftWingContentWidth))
        let clampedRight = max(minWing, min(maxAllowedWing, rightWingContentWidth))

        let earPadding: CGFloat = isTopFlush ? 24 : 8
        let collapsedWidth = coreWidth + clampedLeft + clampedRight + earPadding

        let centerX = display.screenFrame.midX
        let collapsedX = (centerX - collapsedWidth / 2.0).rounded()
        let collapsedY = (display.screenFrame.maxY - topMargin - baseHeight).rounded()
        let collapsedFrame = CGRect(
            x: collapsedX,
            y: collapsedY,
            width: collapsedWidth,
            height: baseHeight
        )

        let maxExpandedWidth = max(360, display.screenFrame.width - 32)
        let expW = min(expandedSize.width, maxExpandedWidth)
        let expH = max(180, min(expandedSize.height, display.screenFrame.height - 80))

        let expX = (centerX - expW / 2.0).rounded()
        let expY = (display.screenFrame.maxY - topMargin - expH).rounded()
        let expandedFrame = CGRect(
            x: expX,
            y: expY,
            width: expW,
            height: expH
        )

        // Window frame encompasses expanded footprint + shadow/glow breathing room so animations never clip.
        let horizontalPad: CGFloat = 28
        let bottomPad: CGFloat = 34
        let containerWidth = max(collapsedWidth, expW) + horizontalPad * 2
        let containerHeight = expH + topMargin + bottomPad
        let containerFrame = CGRect(
            x: (centerX - containerWidth / 2.0).rounded(),
            y: (display.screenFrame.maxY - containerHeight).rounded(),
            width: containerWidth,
            height: containerHeight
        )

        return NotchMetrics(
            hasHardwareNotch: hasNotch,
            isTopFlush: isTopFlush,
            cameraCoreWidth: coreWidth,
            collapsedHeight: baseHeight,
            leftWingWidth: clampedLeft,
            rightWingWidth: clampedRight,
            topMargin: topMargin,
            collapsedFrame: collapsedFrame,
            expandedFrame: expandedFrame,
            containerWindowFrame: containerFrame
        )
    }

    /// Selects the preferred screen (matching user choice, or built-in notched display, or main screen).
    @MainActor
    public static func preferredScreen(selectedDisplayID: UInt32?) -> NSScreen? {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return nil }

        if let id = selectedDisplayID,
           let matched = screens.first(where: { DisplayGeometryInput(screen: $0).displayID == id }) {
            return matched
        }
        if let notched = screens.first(where: { DisplayGeometryInput(screen: $0).hasHardwareNotch }) {
            return notched
        }
        return NSScreen.main ?? screens.first
    }
}
