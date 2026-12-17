import AppKit
import Foundation
import SwiftUI

enum BatteryIndicatorStyle {
    static var isLowPowerModeEnabled: Bool {
        ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    static func tint(
        percent: Int,
        isCharging: Bool,
        isPluggedIn: Bool,
        lowPowerMode: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled
    ) -> Color {
        if isCharging {
            return Color(nsColor: .systemGreen)
        }
        if percent <= 20 {
            return Color(nsColor: .systemRed)
        }
        if !isPluggedIn && lowPowerMode {
            return Color(nsColor: .systemYellow)
        }
        if percent >= 100 {
            return Color(nsColor: .systemGreen)
        }
        return Color(nsColor: .secondaryLabelColor)
    }
}

struct BatteryPercentageGlyph: View {
    let percent: Int
    let tint: Color

    var body: some View {
        HStack(spacing: 1.5) {
            ZStack {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.12), Color.black.opacity(0.12)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [tint.opacity(0.96), tint.opacity(0.72)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.9
                    )
                RoundedRectangle(cornerRadius: 2.4, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.55)
                    .padding(1.7)
                Text("\(percent)%")
                    .font(.system(size: 8, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .shadow(color: tint.opacity(0.18), radius: 1, y: 0)
            }
            .frame(width: 34, height: 15)

            RoundedRectangle(cornerRadius: 1.2, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [tint.opacity(0.96), tint.opacity(0.72)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 2, height: 5.2)
        }
        .frame(width: 37, height: 16)
        .accessibilityLabel("Battery \(percent) percent")
    }
}
