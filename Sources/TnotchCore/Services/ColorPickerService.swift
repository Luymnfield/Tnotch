import AppKit
import Foundation

public struct PickedColorSwatch: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public let red: Double
    public let green: Double
    public let blue: Double
    public let pickedAt: Date

    public init(id: UUID = UUID(), red: Double, green: Double, blue: Double, pickedAt: Date = Date()) {
        self.id = id
        self.red = max(0, min(1, red))
        self.green = max(0, min(1, green))
        self.blue = max(0, min(1, blue))
        self.pickedAt = pickedAt
    }

    public var hexString: String {
        let r = Int((red * 255).rounded())
        let g = Int((green * 255).rounded())
        let b = Int((blue * 255).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    public var rgbString: String {
        let r = Int((red * 255).rounded())
        let g = Int((green * 255).rounded())
        let b = Int((blue * 255).rounded())
        return "rgb(\(r), \(g), \(b))"
    }

    public var swiftColorString: String {
        String(format: "Color(red: %.3f, green: %.3f, blue: %.3f)", red, green, blue)
    }

    public var hslString: String {
        let maxC = max(red, green, blue)
        let minC = min(red, green, blue)
        let delta = maxC - minC
        let l = (maxC + minC) / 2.0
        var h: Double = 0
        var s: Double = 0
        if delta > 0.0001 {
            s = delta / (1.0 - abs(2.0 * l - 1.0))
            if maxC == red {
                h = ((green - blue) / delta).truncatingRemainder(dividingBy: 6.0)
            } else if maxC == green {
                h = (blue - red) / delta + 2.0
            } else {
                h = (red - green) / delta + 4.0
            }
            h *= 60.0
            if h < 0 { h += 360.0 }
        }
        return String(format: "hsl(%.0f, %.0f%%, %.0f%%)", h, s * 100.0, l * 100.0)
    }
}

@MainActor
public final class ColorPickerService: ObservableObject {
    @Published public private(set) var history: [PickedColorSwatch] = []
    @Published public private(set) var lastCopiedLabel: String?
    @Published public var isSampling = false

    private let maxCount = 12

    public init() {}

    public static func demo() -> ColorPickerService {
        let svc = ColorPickerService()
        svc.history = [
            PickedColorSwatch(red: 0.56, green: 0.74, blue: 0.86),
            PickedColorSwatch(red: 0.52, green: 0.78, blue: 0.68),
            PickedColorSwatch(red: 0.84, green: 0.68, blue: 0.44),
            PickedColorSwatch(red: 0.66, green: 0.64, blue: 0.84)
        ]
        return svc
    }

    public func sampleFromScreen(completion: (() -> Void)? = nil) {
        isSampling = true
        NSColorSampler().show { [weak self] selectedColor in
            Task { @MainActor in
                guard let self else { return }
                self.isSampling = false
                if let color = selectedColor?.usingColorSpace(.sRGB) {
                    let swatch = PickedColorSwatch(
                        red: Double(color.redComponent),
                        green: Double(color.greenComponent),
                        blue: Double(color.blueComponent)
                    )
                    self.recordSwatch(swatch)
                    self.copyFormatted(swatch.hexString)
                }
                completion?()
            }
        }
    }

    public func recordSwatch(_ swatch: PickedColorSwatch) {
        history.removeAll { $0.hexString == swatch.hexString }
        history.insert(swatch, at: 0)
        if history.count > maxCount {
            history = Array(history.prefix(maxCount))
        }
    }

    public func copyFormatted(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        lastCopiedLabel = text
    }

    public func clear() {
        history.removeAll()
        lastCopiedLabel = nil
    }
}
