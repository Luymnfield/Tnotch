import AppKit
import Foundation
import SwiftUI

public enum DemoSnapshotRenderer {
    @MainActor
    public static func renderAll(to outputDirectory: URL) throws -> [URL] {
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

        let specs: [(filename: String, coordinator: NotchCoordinator, showMenuBarPreview: Bool)] = [
            ("demo-collapsed-standard.png", .demo(isExpanded: false, tab: .overview, layoutStyle: .standard, wingMode: .smart, hasNotch: true), true),
            ("demo-collapsed-hud.png", .demo(isExpanded: false, tab: .overview, layoutStyle: .standard, wingMode: .smart, hasNotch: true, hudKind: .bluetooth(deviceName: "AirPods Pro", batteryPercent: 88, leftBattery: 88, rightBattery: 86, caseBattery: 95, symbolName: "airpodspro", isConnected: true)), true),
            ("demo-collapsed-minimal.png", .demo(isExpanded: false, tab: .overview, layoutStyle: .minimalistic, wingMode: .minimal, hasNotch: true), true),
            ("demo-collapsed-external.png", .demo(isExpanded: false, tab: .overview, layoutStyle: .standard, wingMode: .telemetry, hasNotch: false), true),
            ("demo-expanded-overview.png", .demo(isExpanded: true, tab: .overview, layoutStyle: .standard, wingMode: .smart, hasNotch: true), true),
            ("demo-expanded-system.png", .demo(isExpanded: true, tab: .system, layoutStyle: .standard, wingMode: .smart, hasNotch: true), true),
            ("demo-expanded-ai.png", .demo(isExpanded: true, tab: .aiUsage, layoutStyle: .standard, wingMode: .aiFocus, hasNotch: true), true),
            ("demo-expanded-shelf.png", .demo(isExpanded: true, tab: .shelf, layoutStyle: .standard, wingMode: .smart, hasNotch: true), true),
            ("demo-expanded-media.png", .demo(isExpanded: true, tab: .media, layoutStyle: .standard, wingMode: .smart, hasNotch: true), true),
            ("demo-expanded-calendar.png", .demo(isExpanded: true, tab: .calendar, layoutStyle: .standard, wingMode: .smart, hasNotch: true), true),
            ("demo-expanded-clipboard.png", .demo(isExpanded: true, tab: .clipboard, layoutStyle: .standard, wingMode: .smart, hasNotch: true), true),
            ("demo-expanded-terminal.png", .demo(isExpanded: true, tab: .terminal, layoutStyle: .standard, wingMode: .smart, hasNotch: true), true),
            ("demo-expanded-timer.png", .demo(isExpanded: true, tab: .timer, layoutStyle: .standard, wingMode: .smart, hasNotch: true), true),
            ("demo-expanded-tools.png", .demo(isExpanded: true, tab: .tools, layoutStyle: .standard, wingMode: .smart, hasNotch: true), true)
        ]

        var written: [URL] = []
        for spec in specs {
            let canvas = DemoDesktopBackdrop(coordinator: spec.coordinator, showMenuBar: spec.showMenuBarPreview)
            let url = outputDirectory.appendingPathComponent(spec.filename)
            if try renderView(canvas, to: url) {
                written.append(url)
            }
        }
        return written
    }

    @MainActor
    private static func renderView<V: View>(_ view: V, to url: URL) throws -> Bool {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2.0
        guard let cgImage = renderer.cgImage else { return false }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        guard let pngData = rep.representation(using: .png, properties: [:]) else { return false }
        try pngData.write(to: url, options: .atomic)
        return true
    }
}

private struct DemoDesktopBackdrop: View {
    @ObservedObject var coordinator: NotchCoordinator
    let showMenuBar: Bool

    var body: some View {
        let width: CGFloat = 860
        let height: CGFloat = coordinator.isExpanded ? 310 : 110

        ZStack(alignment: .top) {
            // Subtle macOS Sequoia/Tahoe inspired desktop backdrop
            LinearGradient(
                colors: [
                    Color(red: 0.09, green: 0.14, blue: 0.24),
                    Color(red: 0.14, green: 0.19, blue: 0.30),
                    Color(red: 0.08, green: 0.10, blue: 0.17)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Simulated macOS menu bar strip
            if showMenuBar {
                HStack {
                    HStack(spacing: 12) {
                        Image(systemName: "apple.logo")
                        Text("Finder").fontWeight(.semibold)
                        Text("File")
                        Text("Edit")
                        Text("View")
                    }
                    Spacer()
                    HStack(spacing: 10) {
                        Image(systemName: "wifi")
                        Image(systemName: "battery.100")
                        Text("Wed 20:42")
                    }
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.86))
                .padding(.horizontal, 16)
                .frame(height: coordinator.metrics.hasHardwareNotch ? coordinator.metrics.collapsedHeight : 28)
                .background(Color.black.opacity(0.22))
            }

            // Notch view itself
            NotchRootView(coordinator: coordinator)

            // Simulated hardware notch silhouette on notched displays to verify 100% zero overlap
            if coordinator.metrics.hasHardwareNotch {
                ZStack(alignment: .center) {
                    NotchSilhouetteShape(topEarRadius: 6, bottomCornerRadius: 10, isTopFlush: true)
                        .fill(Color.black)
                        .overlay(
                            NotchSilhouetteShape(topEarRadius: 6, bottomCornerRadius: 10, isTopFlush: true)
                                .stroke(Color.white.opacity(0.12), lineWidth: 0.7)
                        )
                        .frame(width: coordinator.metrics.cameraCoreWidth, height: coordinator.metrics.collapsedHeight)

                    Circle()
                        .fill(Color(red: 0.05, green: 0.10, blue: 0.16))
                        .overlay(
                            Circle().stroke(Color.white.opacity(0.16), lineWidth: 0.8)
                        )
                        .frame(width: 8, height: 8)
                }
            }
        }
        .frame(width: width, height: height, alignment: .top)
    }
}
