import AppKit
import SwiftUI

public enum SettingsSection: String, CaseIterable, Identifiable {
    case general = "General"
    case appearance = "Appearance"
    case modules = "Modules"
    case about = "About"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .general: return "gearshape.fill"
        case .appearance: return "sparkles.rectangle.stack"
        case .modules: return "square.grid.2x2.fill"
        case .about: return "info.circle.fill"
        }
    }

    public var tint: Color {
        switch self {
        case .general: return .gray
        case .appearance: return .blue
        case .modules: return .purple
        case .about: return .cyan
        }
    }
}

public struct SettingsView: View {
    @ObservedObject var coordinator: NotchCoordinator
    @ObservedObject private var settings: TnotchSettings
    @ObservedObject private var updateService: UpdateService
    @State private var selection: SettingsSection = .general

    public init(coordinator: NotchCoordinator) {
        self.coordinator = coordinator
        self.settings = coordinator.settings
        self.updateService = coordinator.updateService
    }

    public var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: $selection) { section in
                Label {
                    Text(section.rawValue)
                        .font(.system(size: 13, weight: .medium))
                } icon: {
                    Image(systemName: section.iconName)
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(section.tint.gradient, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .tag(section)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 170, ideal: 185, max: 210)
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch selection {
                    case .general:
                        generalSection
                    case .appearance:
                        appearanceSection
                    case .modules:
                        modulesSection
                    case .about:
                        aboutSection
                    }
                }
                .padding(22)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(width: 640, height: 430)
    }

    private var generalSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("General")
                .font(.title2.weight(.semibold))

            GroupBox {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("Open notch on", selection: $settings.interactionMode) {
                        ForEach(NotchInteractionMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    if settings.interactionMode == .hoverAndClick {
                        HStack {
                            Text("Hover open delay")
                            Spacer()
                            Slider(value: $settings.hoverOpenDelay, in: 0.05...0.50, step: 0.01)
                                .frame(width: 180)
                            Text(String(format: "%.2fs", settings.hoverOpenDelay))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 44, alignment: .trailing)
                        }
                    }

                    Divider()

                    Toggle("Show menu bar icon", isOn: $settings.showMenuBarExtra)

                    Divider()

                    Picker("Target display", selection: displaySelectionBinding) {
                        Text("Automatic (Notched Display First)").tag(UInt32(0))
                        ForEach(NSScreen.screens.map(DisplayGeometryInput.init(screen:)), id: \.displayID) { disp in
                            Text("\(disp.localizedName)\(disp.hasHardwareNotch ? " · Notch" : "")")
                                .tag(disp.displayID)
                        }
                    }
                }
                .padding(6)
            }

            HStack {
                Button("Re-open Welcome Guide") {
                    coordinator.onOpenOnboarding?()
                }
                Spacer()
                Button("Quit Tnotch", role: .destructive) {
                    coordinator.onQuit?()
                }
            }
            .padding(.top, 6)
        }
    }

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Appearance")
                .font(.title2.weight(.semibold))

            GroupBox {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("Closed layout", selection: $settings.layoutStyle) {
                        Text("Standard").tag(NotchLayoutStyle.standard)
                        Text("Minimalistic").tag(NotchLayoutStyle.minimalistic)
                    }
                    .pickerStyle(.segmented)

                    Divider()

                    Picker("Wing telemetry", selection: $settings.wingMode) {
                        ForEach(NotchWingMode.allCases) { mode in
                            VStack(alignment: .leading) {
                                Text(mode.title)
                            }
                            .tag(mode)
                        }
                    }

                    Text(settings.wingMode.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Picker("Collapsed wing width", selection: $settings.collapsedWingSize) {
                        ForEach(NotchCollapsedWingSize.allCases) { size in
                            Text(size.title).tag(size)
                        }
                    }
                    .pickerStyle(.segmented)

                    Divider()

                    HStack {
                        Text("External display top margin")
                        Spacer()
                        Slider(value: $settings.externalIslandTopMargin, in: 0...12, step: 1)
                            .frame(width: 180)
                        Text("\(Int(settings.externalIslandTopMargin)) pt")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 44, alignment: .trailing)
                    }

                    HStack {
                        Text("Animation speed")
                        Spacer()
                        Slider(value: $settings.animationSpeed, in: 0.7...2.0, step: 0.1)
                            .frame(width: 180)
                        Text(String(format: "%.1f×", settings.animationSpeed))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
                .padding(6)
            }
        }
    }

    private var modulesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Modules")
                .font(.title2.weight(.semibold))

            GroupBox("Notch Window Tabs & Order") {
                VStack(alignment: .leading, spacing: 8) {
                    Picker("Open notch to", selection: defaultOpenTabBinding) {
                        Text("Remember Last Tab").tag("last")
                        ForEach(settings.enabledTabs) { tab in
                            Text(tab.title).tag(tab.rawValue)
                        }
                    }

                    Divider()

                    ForEach(orderedAllTabs) { tab in
                        let enabled = settings.isTabEnabled(tab)
                        let enabledIdx = settings.enabledTabs.firstIndex(of: tab)
                        HStack(spacing: 10) {
                            Image(systemName: tab.symbolName)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(enabled ? .primary : .secondary)
                                .frame(width: 22, height: 22)
                                .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                            VStack(alignment: .leading, spacing: 1) {
                                Text(tab.title)
                                    .font(.system(size: 12.5, weight: .semibold))
                                Text(tab.summaryDescription)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            if let idx = enabledIdx {
                                Button {
                                    settings.moveTab(tab, offset: -1)
                                } label: {
                                    Image(systemName: "chevron.up")
                                        .font(.system(size: 10, weight: .semibold))
                                }
                                .buttonStyle(.borderless)
                                .disabled(idx == 0)

                                Button {
                                    settings.moveTab(tab, offset: 1)
                                } label: {
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 10, weight: .semibold))
                                }
                                .buttonStyle(.borderless)
                                .disabled(idx == settings.enabledTabs.count - 1)
                            }

                            Toggle("", isOn: Binding(
                                get: { enabled },
                                set: { settings.setTab(tab, enabled: $0) }
                            ))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .disabled(enabled && settings.enabledTabs.count <= 1)
                        }
                        .padding(.vertical, 2)
                    }

                    Divider()

                    HStack {
                        Toggle("Show upcoming event card on Home tab", isOn: $settings.showCalendarInOverview)
                        Spacer()
                        Button("Reset Modules") {
                            settings.resetModulesToDefault()
                        }
                        .font(.caption)
                    }
                }
                .padding(6)
            }

            GroupBox("Media, Lyrics & HUDs") {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("Music source", selection: $settings.mediaSourcePreference) {
                        ForEach(MediaSourcePreference.allCases) { src in
                            Text(src.rawValue).tag(src)
                        }
                    }

                    if settings.mediaSourcePreference == .cider || settings.mediaSourcePreference == .auto {
                        HStack {
                            Text("Cider API token")
                            Spacer()
                            SecureField("Optional token", text: $settings.ciderAPIToken)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 190)
                        }
                    }

                    Toggle("Show synced lyrics beside player", isOn: $settings.enableLyrics)
                    Toggle("Pin active lyric line beneath closed notch", isOn: $settings.pinLyricsUnderNotch)
                    Toggle("Use NetEase Cloud Music lyrics fallback", isOn: $settings.allowNetEaseLyricsFallback)

                    Divider()

                    Toggle("System HUDs (Volume, Brightness, Wi-Fi, Charging)", isOn: $settings.enableSystemHUDs)
                    Toggle("Bluetooth & AirPods connection HUD", isOn: $settings.enableBluetoothHUD)
                }
                .padding(6)
            }

            GroupBox("Lock Screen & Weather") {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Show Lock Screen player & widgets on lock", isOn: $settings.enableLockScreenPlayer)
                    Toggle("Hide while screensaver is active", isOn: $settings.hideLockScreenOnScreensaver)

                    Picker("Lock indicator", selection: $settings.lockScreenStyle) {
                        ForEach(LockScreenStyle.allCases) { style in
                            Text(style.rawValue).tag(style)
                        }
                    }
                    .pickerStyle(.segmented)

                    HStack {
                        Text("Weather city")
                        Spacer()
                        TextField("City name", text: $settings.weatherCity)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 180)
                    }

                    Toggle("Use Fahrenheit (°F)", isOn: $settings.useFahrenheit)

                    HStack {
                        Button("Preview Lock Screen Overlay") {
                            coordinator.lockScreenManager.showPreviewOverlay()
                        }
                        Spacer()
                        Button("Refresh Weather") {
                            coordinator.weatherService.refresh()
                        }
                    }
                }
                .padding(6)
            }

            GroupBox("Calendar, AI & Local RPC") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("macOS Calendar Access")
                                .font(.subheadline.weight(.medium))
                            Text(calendarStatusLabel)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if coordinator.calendarService.authorizationState != .authorized {
                            Button("Grant Calendar Access") {
                                coordinator.calendarService.requestAccess()
                            }
                        } else {
                            Button("Refresh Events") {
                                coordinator.calendarService.refresh()
                            }
                        }
                    }

                    Divider()

                    Stepper(
                        "5-Hour AI Budget: \(TelemetryFormatter.formatTokenCount(settings.aiFiveHourTokenBudget)) tokens",
                        value: $settings.aiFiveHourTokenBudget,
                        in: 500_000...25_000_000,
                        step: 500_000
                    )
                    Text("Parses local logs from Claude Code (~/.claude), Codex (~/.codex), Orca / Antigravity, and Gemini CLI.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Divider()

                    Toggle("Enable Local JSON-RPC Server (127.0.0.1:49210)", isOn: $settings.enableLocalRPC)
                    Text(coordinator.rpcServer.isListening ? "Listening on 127.0.0.1:\(coordinator.rpcServer.port) for external Live Activities" : "Allows local scripts to trigger HUDs, Live Activities, and timers.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(6)
            }

            GroupBox("Quick Actions") {
                HStack(spacing: 10) {
                    Button("Refresh AI Logs Now") {
                        coordinator.aiMonitor.refresh()
                    }
                    Button("Clear Lyrics Cache") {
                        coordinator.mediaController.lyricsService.clearCache()
                    }
                    Button("Clear File Shelf (\(coordinator.shelfStore.items.count))") {
                        coordinator.shelfStore.clear()
                    }
                    .disabled(coordinator.shelfStore.items.isEmpty)
                }
                .padding(6)
            }
        }
    }

    private var orderedAllTabs: [NotchTab] {
        let enabled = settings.enabledTabs
        let disabled = NotchTab.allCases.filter { !enabled.contains($0) }
        return enabled + disabled
    }

    private var defaultOpenTabBinding: Binding<String> {
        Binding(
            get: { settings.defaultOpenTab?.rawValue ?? "last" },
            set: { newVal in
                settings.defaultOpenTab = (newVal == "last") ? nil : NotchTab(rawValue: newVal)
            }
        )
    }

    private var calendarStatusLabel: String {
        switch coordinator.calendarService.authorizationState {
        case .authorized: return "Connected to Apple Calendar"
        case .notDetermined: return "Permission not requested yet"
        case .denied: return "Denied in System Settings › Privacy & Security › Calendars"
        }
    }

    private var aboutSection: some View {
        VStack(alignment: .center, spacing: 14) {
            if let icon = Self.loadAppIconImage() {
                Image(nsImage: icon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 96, height: 96)
            }

            Text("Tnotch")
                .font(.title.bold())
            Text("Version 1.0.0 · Native macOS Dynamic Island Utility")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if let url = URL(string: "https://toolula.com/") {
                Link("toolula.com · https://toolula.com/", destination: url)
                    .font(.callout)
            }

            Text("100% original clean-room Swift & SwiftUI implementation licensed under Apache-2.0. Built for effortless notch telemetry, AI usage tracking, file staging, media & synced lyrics, clipboard, calendar, terminal, and focus utilities.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 400)

            HStack(spacing: 10) {
                Button("Check for Updates") {
                    updateService.checkForUpdates()
                }
                .disabled(updateService.status == .checking)

                updateStatusView
            }

            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
    }

    @ViewBuilder
    private var updateStatusView: some View {
        switch updateService.status {
        case .idle:
            EmptyView()
        case .checking:
            Text("Checking…")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .upToDate(let current):
            Text("Up to date (v\(current))")
                .font(.caption)
                .foregroundStyle(.green)
        case .updateAvailable(let latest, let url):
            HStack(spacing: 6) {
                Text("v\(latest) available")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.blue)
                if let url {
                    Button("Download") {
                        NSWorkspace.shared.open(url)
                    }
                    .font(.caption)
                }
            }
        case .failed(let msg):
            Text(msg)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var displaySelectionBinding: Binding<UInt32> {
        Binding(
            get: { settings.selectedDisplayID ?? 0 },
            set: { newVal in
                settings.selectedDisplayID = newVal == 0 ? nil : newVal
                coordinator.recomputeGeometry()
            }
        )
    }

    public static func loadAppIconImage() -> NSImage? {
        if let url = Bundle.main.url(forResource: "AppIcon_1024", withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            return img
        }
        if let url = Bundle.main.resourceURL?.appendingPathComponent("Tnotch_TnotchCore.bundle"),
           let subBundle = Bundle(url: url),
           let iconURL = subBundle.url(forResource: "AppIcon_1024", withExtension: "png"),
           let img = NSImage(contentsOf: iconURL) {
            return img
        }
        if let url = Bundle.module.url(forResource: "AppIcon_1024", withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            return img
        }
        return NSApp?.applicationIconImage
    }
}
