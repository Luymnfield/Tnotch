import SwiftUI

public struct OnboardingView: View {
    @ObservedObject var coordinator: NotchCoordinator
    @ObservedObject private var settings: TnotchSettings
    public var onFinish: () -> Void

    public init(coordinator: NotchCoordinator, onFinish: @escaping () -> Void) {
        self.coordinator = coordinator
        self.settings = coordinator.settings
        self.onFinish = onFinish
    }

    public var body: some View {
        VStack(spacing: 18) {
            if let icon = SettingsView.loadAppIconImage() {
                Image(nsImage: icon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 78, height: 78)
            }

            VStack(spacing: 5) {
                Text("Welcome to Tnotch")
                    .font(.title2.bold())
                Text("Your MacBook notch, transformed into a quiet native control surface.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if let url = URL(string: "https://toolula.com/") {
                    Link(destination: url) {
                        HStack(spacing: 4) {
                            Text("toolula.com")
                                .fontWeight(.medium)
                            Text("·")
                                .foregroundStyle(.tertiary)
                            Text("https://toolula.com/")
                                .foregroundStyle(.secondary)
                        }
                        .font(.caption)
                    }
                    .padding(.top, 2)
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                FeatureHintRow(icon: "cursorarrow.motionlines", tint: .cyan, title: "Hover or Drag Files", detail: "Rest your pointer over the notch to expand, or drag files directly in to stage and AirDrop them.")
                FeatureHintRow(icon: "cpu", tint: .mint, title: "System & AI Telemetry", detail: "Watch CPU, memory, network speed, wattage, and local Claude, Codex, Orca & Gemini usage.")
                FeatureHintRow(icon: "music.note", tint: .indigo, title: "Media, Calendar, Terminal & Focus", detail: "Control music with synced lyrics, view Calendar, run zsh commands, clipboard & timers.")
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 8) {
                Text("Closed Notch Style")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Picker("Closed Style", selection: $settings.layoutStyle) {
                    Text("Standard Wings").tag(NotchLayoutStyle.standard)
                    Text("Minimalistic").tag(NotchLayoutStyle.minimalistic)
                }
                .pickerStyle(.segmented)
            }

            HStack {
                if let url = URL(string: "https://toolula.com/") {
                    Link("toolula.com", destination: url)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Start Using Tnotch") {
                    settings.hasCompletedOnboarding = true
                    onFinish()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 492)
    }
}

private struct FeatureHintRow: View {
    let icon: String
    let tint: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 24, height: 24)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
