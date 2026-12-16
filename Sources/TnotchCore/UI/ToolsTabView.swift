import AppKit
import SwiftUI

public enum ToolsSubPanel: String, CaseIterable, Identifiable, Sendable {
    case assistant = "Assistant"
    case colorPicker = "Color"
    case webcam = "Mirror"
    case extensions = "Extensions"

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .assistant: return "sparkle.magnifyingglass"
        case .colorPicker: return "eyedropper.halffull"
        case .webcam: return "video.fill"
        case .extensions: return "puzzlepiece.extension.fill"
        }
    }
}

struct ToolsTabView: View {
    @ObservedObject var coordinator: NotchCoordinator
    @ObservedObject private var colorPicker: ColorPickerService
    @ObservedObject private var webcamMirror: WebcamMirrorService
    @ObservedObject private var screenAssistant: ScreenAssistantService
    @ObservedObject private var extensionHost: ExtensionHostService
    @ObservedObject private var calendarService: CalendarService
    @ObservedObject private var settings: TnotchSettings

    @State private var selectedPanel: ToolsSubPanel = .assistant
    @State private var assistantPrompt: String = ""

    init(coordinator: NotchCoordinator) {
        self.coordinator = coordinator
        self.colorPicker = coordinator.colorPicker
        self.webcamMirror = coordinator.webcamMirror
        self.screenAssistant = coordinator.screenAssistant
        self.extensionHost = coordinator.extensionHost
        self.calendarService = coordinator.calendarService
        self.settings = coordinator.settings
    }

    var body: some View {
        HStack(spacing: 10) {
            // Compact vertical tool switcher
            VStack(spacing: 5) {
                ForEach(ToolsSubPanel.allCases) { panel in
                    let active = selectedPanel == panel
                    Button {
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.85)) {
                            selectedPanel = panel
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: panel.symbolName)
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(panel.rawValue)
                                .font(.system(size: 11, weight: active ? .semibold : .medium))
                                .lineLimit(1)
                            Spacer()
                        }
                        .foregroundStyle(active ? .white : .white.opacity(0.62))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(active ? Color.white.opacity(0.14) : Color.white.opacity(0.03))
                        )
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .frame(width: 118)

            // Active tool workspace
            Group {
                switch selectedPanel {
                case .assistant:
                    assistantPanel
                case .colorPicker:
                    colorPickerPanel
                case .webcam:
                    webcamPanel
                case .extensions:
                    extensionsAndNotesPanel
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(10)
            .notchGlassCard(cornerRadius: 13)
        }
    }

    private var assistantPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("Screen Assistant")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                Spacer()
                Button {
                    screenAssistant.captureInteractiveRegion()
                } label: {
                    Label("Area", systemImage: "crop")
                }
                .buttonStyle(TnotchSpringButtonStyle())
                .font(.system(size: 10.5, weight: .medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.10), in: Capsule())

                Button {
                    screenAssistant.captureFullMainDisplay()
                } label: {
                    Label("Screen", systemImage: "macwindow")
                }
                .buttonStyle(TnotchSpringButtonStyle())
                .font(.system(size: 10.5, weight: .medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.08), in: Capsule())

                if screenAssistant.capturedImageData != nil {
                    Button {
                        screenAssistant.clearCapture()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                }
            }
            .foregroundStyle(.white.opacity(0.86))

            if let latest = screenAssistant.messages.first {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(latest.prompt)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color(red: 0.56, green: 0.74, blue: 0.86))
                        Text(latest.response)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.86))
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else if let err = screenAssistant.errorMessage {
                Text(err)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color(red: 0.86, green: 0.50, blue: 0.48))
                Spacer()
            } else {
                Text(screenAssistant.capturedImageData == nil ? "Capture an area or type a question using your OpenAI-compatible key." : "Screenshot attached — ask anything below.")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.52))
                Spacer()
            }

            HStack(spacing: 6) {
                if coordinator.isDemoMode {
                    Text(assistantPrompt.isEmpty ? "Ask about your screen…" : assistantPrompt)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.42))
                    Spacer()
                } else {
                    TextField("Ask about your screen…", text: $assistantPrompt)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white)
                        .onSubmit { submitPrompt() }
                }

                Button {
                    submitPrompt()
                } label: {
                    Image(systemName: screenAssistant.isAsking ? "hourglass" : "arrow.up.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Color(red: 0.56, green: 0.74, blue: 0.86))
                }
                .buttonStyle(.plain)
                .disabled(screenAssistant.isAsking)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    private func submitPrompt() {
        let p = assistantPrompt
        assistantPrompt = ""
        screenAssistant.ask(
            prompt: p,
            baseURLString: settings.screenAssistantBaseURL,
            model: settings.screenAssistantModel
        )
    }

    private var colorPickerPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Screen Color Picker")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                if let copied = colorPicker.lastCopiedLabel {
                    Text("Copied \(copied)")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color(red: 0.52, green: 0.78, blue: 0.68))
                }
                Spacer()
                Button {
                    colorPicker.sampleFromScreen()
                } label: {
                    Label("Pick Color", systemImage: "eyedropper")
                        .font(.system(size: 10.5, weight: .semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color(red: 0.56, green: 0.74, blue: 0.86).opacity(0.22), in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }

            if colorPicker.history.isEmpty {
                Spacer()
                Text("Click Pick Color (or ⌥⇧C) to sample any pixel on screen.")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                Spacer()
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                        ForEach(colorPicker.history) { swatch in
                            HStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color(red: swatch.red, green: swatch.green, blue: swatch.blue))
                                    .frame(width: 24, height: 24)
                                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.white.opacity(0.18), lineWidth: 0.6))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(swatch.hexString)
                                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.92))
                                    Text(swatch.rgbString)
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.52))
                                }
                                Spacer()
                                Menu {
                                    Button("Copy HEX (\(swatch.hexString))") { colorPicker.copyFormatted(swatch.hexString) }
                                    Button("Copy RGB (\(swatch.rgbString))") { colorPicker.copyFormatted(swatch.rgbString) }
                                    Button("Copy HSL (\(swatch.hslString))") { colorPicker.copyFormatted(swatch.hslString) }
                                    Button("Copy SwiftUI") { colorPicker.copyFormatted(swatch.swiftColorString) }
                                } label: {
                                    Image(systemName: "doc.on.doc")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.white.opacity(0.62))
                                }
                                .menuStyle(.borderlessButton)
                                .frame(width: 20)
                            }
                            .padding(6)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .onTapGesture {
                                colorPicker.copyFormatted(swatch.hexString)
                            }
                        }
                    }
                }
            }
        }
    }

    private var webcamPanel: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.black.opacity(0.85))
                if coordinator.isDemoMode {
                    VStack(spacing: 6) {
                        Image(systemName: "person.crop.rectangle")
                            .font(.system(size: 28))
                            .foregroundStyle(Color(red: 0.56, green: 0.74, blue: 0.86))
                        Text("Webcam Mirror Preview")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                } else if webcamMirror.isRunning {
                    WebcamPreviewRepresentable(session: webcamMirror.session, isMirrored: webcamMirror.isMirrored)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: "video.slash")
                            .font(.system(size: 24))
                            .foregroundStyle(.white.opacity(0.45))
                        Text(webcamMirror.statusNote)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.7))

            VStack(alignment: .leading, spacing: 8) {
                Text("Mirror")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Quick camera check before joining a call.")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.55))

                Spacer()

                Button {
                    webcamMirror.toggleMirrorPreview()
                } label: {
                    Label(webcamMirror.isRunning ? "Stop" : "Start Camera", systemImage: webcamMirror.isRunning ? "stop.fill" : "video.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(Color(red: 0.52, green: 0.78, blue: 0.68).opacity(0.24), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)

                Button {
                    webcamMirror.toggleHorizontalFlip()
                } label: {
                    Label(webcamMirror.isMirrored ? "Mirrored" : "Normal", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right.fill")
                        .font(.system(size: 10.5, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .buttonStyle(.plain)
            }
            .frame(width: 125)
        }
    }

    private var extensionsAndNotesPanel: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("RPC Extensions")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                    Spacer()
                    Button {
                        extensionHost.reloadDiskManifests()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .buttonStyle(.plain)
                }

                if extensionHost.extensions.isEmpty {
                    Text("No active extension cards. Send `tnotch.registerExtension` over port 49210.")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.48))
                    Spacer()
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 6) {
                            ForEach(extensionHost.extensions) { ext in
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Image(systemName: ext.symbolName)
                                            .font(.system(size: 10))
                                            .foregroundStyle(Color(red: 0.56, green: 0.74, blue: 0.86))
                                        Text(ext.title)
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(.white)
                                        Spacer()
                                        if let badge = ext.badgeText {
                                            Text(badge)
                                                .font(.system(size: 9, weight: .semibold))
                                                .foregroundStyle(Color(red: 0.52, green: 0.78, blue: 0.68))
                                        }
                                    }
                                    ForEach(ext.contentLines, id: \.self) { line in
                                        Text(line)
                                            .font(.system(size: 10))
                                            .foregroundStyle(.white.opacity(0.62))
                                            .lineLimit(1)
                                    }
                                }
                                .padding(7)
                                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)

            Divider().overlay(Color.white.opacity(0.08))

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Apple Notes")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                    Spacer()
                    Button {
                        calendarService.refreshAppleNotesIfAuthorized()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .buttonStyle(.plain)
                }

                if calendarService.recentNotes.isEmpty {
                    Text("Click refresh to pull recent Notes titles.")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.48))
                    Spacer()
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 5) {
                            ForEach(calendarService.recentNotes) { note in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(note.title)
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.9))
                                        .lineLimit(1)
                                    Text(note.snippet)
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(.white.opacity(0.55))
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(6)
                                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}
