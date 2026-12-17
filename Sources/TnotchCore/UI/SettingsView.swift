import AppKit
import SwiftUI
import UniformTypeIdentifiers

public enum SettingsSection: String, CaseIterable, Identifiable {
    case general = "General"
    case appearance = "Appearance"
    case modules = "Modules"
    case shortcuts = "Shortcuts"
    case integrations = "Integrations"
    case about = "About"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .general: return "gearshape.fill"
        case .appearance: return "sparkles.rectangle.stack"
        case .modules: return "square.grid.2x2.fill"
        case .shortcuts: return "command.square.fill"
        case .integrations: return "cloud.fill"
        case .about: return "info.circle.fill"
        }
    }

    public var tint: Color {
        switch self {
        case .general: return .gray
        case .appearance: return .blue
        case .modules: return .purple
        case .shortcuts: return .orange
        case .integrations: return .teal
        case .about: return .cyan
        }
    }
}

public struct SettingsView: View {
    @ObservedObject var coordinator: NotchCoordinator
    @ObservedObject private var settings: TnotchSettings
    @ObservedObject private var updateService: UpdateService
    @State private var selection: SettingsSection = .general
    @State private var copilotTokenDraft: String = ""
    @State private var openRouterKeyDraft: String = ""
    @State private var deepSeekKeyDraft: String = ""
    @State private var assistantKeyDraft: String = ""
    @State private var porterStatus: String?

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
                    case .shortcuts:
                        shortcutsSection
                    case .integrations:
                        integrationsSection
                    case .about:
                        aboutSection
                    }
                }
                .padding(22)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(width: 670, height: 470)
        .onAppear {
            copilotTokenDraft = AIKeychainStore.load(account: CloudAIQuotaService.copilotKeyAccount) ?? ""
            openRouterKeyDraft = AIKeychainStore.load(account: CloudAIQuotaService.openRouterKeyAccount) ?? ""
            deepSeekKeyDraft = AIKeychainStore.load(account: CloudAIQuotaService.deepSeekKeyAccount) ?? ""
            assistantKeyDraft = coordinator.screenAssistant.loadAPIKey()
        }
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

                    Picker("Tab navigation", selection: $settings.tabNavigationStyle) {
                        ForEach(TabNavigationStyle.allCases) { style in
                            Text(style.title).tag(style)
                        }
                    }
                    .pickerStyle(.segmented)
                    Toggle("Switch tabs when hovering", isOn: $settings.hoverSwitchesTabs)
                    Text("Swipe horizontally across the panel to move between tabs.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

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

                    Picker("Language", selection: $settings.appLanguage) {
                        ForEach(TnotchLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    }

                    Picker("Fullscreen behavior", selection: $settings.fullscreenHidePolicy) {
                        ForEach(FullscreenHidePolicy.allCases) { policy in
                            Text(policy.rawValue).tag(policy)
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

                    Picker("Battery position", selection: $settings.batteryDisplaySide) {
                        ForEach(BatteryDisplaySide.allCases) { side in
                            Text(side.title).tag(side)
                        }
                    }
                    .pickerStyle(.segmented)
                    Toggle("Show battery when collapsed", isOn: $settings.showBatteryWhenCollapsed)

                    Picker("HUD presentation", selection: $settings.osdStyle) {
                        ForEach(NotchOSDStyle.allCases) { style in
                            Text(style.rawValue).tag(style)
                        }
                    }
                    .pickerStyle(.segmented)

                    Toggle("Show floating mini media pill when collapsed", isOn: $settings.enableFloatingMediaControls)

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

                    Toggle("System HUDs (Volume, Brightness, Caps Lock, DND)", isOn: $settings.enableSystemHUDs)
                    Toggle("Bluetooth & AirPods connection HUD", isOn: $settings.enableBluetoothHUD)
                    Toggle("Privacy camera & mic active indicators", isOn: $settings.enablePrivacyIndicators)
                    Toggle("Browser download live activity", isOn: $settings.enableDownloadActivity)
                    Toggle("Play subtle native sound chimes", isOn: $settings.enableSoundFeedback)
                }
                .padding(6)
            }

            GroupBox("Shelf, Clipboard & Terminal") {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Allow moving files when dragging out of Shelf", isOn: $settings.shelfMoveOnDragOut)
                    Toggle("Save Clipboard history across restarts", isOn: $settings.saveClipboardAcrossRestarts)
                    Toggle("Use Maccy as external clipboard app", isOn: $settings.useMaccyClipboard)
                    Toggle("Auto-focus Terminal tab when shell session runs", isOn: $settings.terminalAutoFocusOnRun)
                }
                .padding(6)
            }

            GroupBox("Calendar & Reminders") {
                VStack(alignment: .leading, spacing: 8) {
                    Picker("Calendar view", selection: $settings.calendarViewMode) {
                        ForEach(CalendarViewMode.allCases) { m in
                            Text(m.rawValue).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)

                    Toggle("Show date picker sidebar", isOn: $settings.showCalendarDatePicker)
                    Toggle("Hide Calendar on Home while music plays", isOn: $settings.hideCalendarWhenMusicPlays)

                    Picker("Open day on double-click in", selection: $settings.calendarExternalApp) {
                        ForEach(CalendarExternalApp.allCases) { app in
                            Text(app.rawValue).tag(app)
                        }
                    }

                    if coordinator.calendarService.reminderAuthState != .authorized {
                        Button("Grant Reminders Access") {
                            coordinator.calendarService.requestRemindersAccess()
                        }
                    }
                }
                .padding(6)
            }

            GroupBox("Lock Screen & Weather") {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Show Lock Screen player & widgets on lock", isOn: $settings.enableLockScreenPlayer)
                    Toggle("Hide while screensaver is active", isOn: $settings.hideLockScreenOnScreensaver)
                    Toggle("Dark Lock Screen widget backdrop", isOn: $settings.lockScreenDarkAppearance)
                    Toggle("Colored weather, battery & timer gauges", isOn: $settings.lockScreenColoredGauges)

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

    private var shortcutsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Global Shortcuts")
                .font(.title2.weight(.semibold))

            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(TnotchHotkeyAction.allCases) { action in
                        let binding = settings.hotkeyBindings[action] ?? HotkeyBinding(keyCode: 0, modifiers: 0, enabled: false)
                        HStack {
                            Text(action.rawValue)
                            Spacer()
                            Text(binding.displayString)
                                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            Toggle("", isOn: Binding(
                                get: { binding.enabled },
                                set: { enabled in
                                    var updated = binding
                                    updated.enabled = enabled
                                    settings.hotkeyBindings[action] = updated
                                }
                            ))
                            .labelsHidden()
                        }
                    }
                    Divider()
                    Button("Restore Default Shortcuts") {
                        settings.hotkeyBindings = HotkeyBinding.defaultBindings()
                    }
                }
                .padding(6)
            }
        }
    }

    private var integrationsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("AI, Cloud Quotas & Screen Assistant")
                .font(.title2.weight(.semibold))

            GroupBox("Screen Assistant (OpenAI-Compatible)") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Base URL")
                        Spacer()
                        TextField("https://api.openai.com/v1", text: $settings.screenAssistantBaseURL)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 240)
                    }
                    HStack {
                        Text("Model")
                        Spacer()
                        TextField("gpt-4o-mini", text: $settings.screenAssistantModel)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 240)
                    }
                    HStack {
                        Text("API Key (Keychain)")
                        Spacer()
                        SecureField("sk-…", text: $assistantKeyDraft)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 240)
                            .onChange(of: assistantKeyDraft) { _, newVal in
                                coordinator.screenAssistant.saveAPIKey(newVal)
                            }
                    }
                }
                .padding(6)
            }

            GroupBox("Cloud AI Quotas (Keychain-backed)") {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Show remaining quota instead of used quota", isOn: $settings.aiShowRemainingQuota)
                    Divider()
                    Toggle("GitHub Copilot Quota", isOn: $settings.enableCopilotQuota)
                    if settings.enableCopilotQuota {
                        HStack {
                            Text("Host / Token")
                            Spacer()
                            TextField("github.com", text: $settings.copilotEnterpriseHost)
                                .textFieldStyle(.roundedBorder).frame(width: 120)
                            SecureField("ghp_…", text: $copilotTokenDraft)
                                .textFieldStyle(.roundedBorder).frame(width: 150)
                                .onChange(of: copilotTokenDraft) { _, v in
                                    AIKeychainStore.save(account: CloudAIQuotaService.copilotKeyAccount, secret: v)
                                }
                        }
                    }
                    Toggle("OpenRouter Credits", isOn: $settings.enableOpenRouterQuota)
                    if settings.enableOpenRouterQuota {
                        HStack {
                            Text("API Key")
                            Spacer()
                            SecureField("sk-or-…", text: $openRouterKeyDraft)
                                .textFieldStyle(.roundedBorder).frame(width: 220)
                                .onChange(of: openRouterKeyDraft) { _, v in
                                    AIKeychainStore.save(account: CloudAIQuotaService.openRouterKeyAccount, secret: v)
                                }
                        }
                    }
                    Toggle("DeepSeek Prepaid Balance", isOn: $settings.enableDeepSeekQuota)
                    if settings.enableDeepSeekQuota {
                        HStack {
                            Text("API Key")
                            Spacer()
                            SecureField("sk-…", text: $deepSeekKeyDraft)
                                .textFieldStyle(.roundedBorder).frame(width: 220)
                                .onChange(of: deepSeekKeyDraft) { _, v in
                                    AIKeychainStore.save(account: CloudAIQuotaService.deepSeekKeyAccount, secret: v)
                                }
                        }
                    }
                    Button("Refresh Cloud Quotas Now") {
                        coordinator.refreshCloudAIQuotas()
                    }
                }
                .padding(6)
            }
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
            Text("Version 1.3.1 · Native macOS Dynamic Island Utility")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if let url = URL(string: "https://toolula.com/") {
                Link("toolula.com", destination: url)
                    .font(.callout.weight(.medium))
                    .focusEffectDisabled()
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

                Button("Export Settings…") {
                    exportSettingsJSON()
                }

                Button("Import Settings…") {
                    importSettingsJSON()
                }

                updateStatusView
            }

            if let porterStatus {
                Text(porterStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)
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

    private func exportSettingsJSON() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "tnotch-settings.json"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try SettingsPorter.exportData(from: settings)
                try data.write(to: url, options: .atomic)
                porterStatus = "Exported settings to \(url.lastPathComponent)"
            } catch {
                porterStatus = error.localizedDescription
            }
        }
    }

    private func importSettingsJSON() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try Data(contentsOf: url)
                try SettingsPorter.importData(data, into: settings)
                porterStatus = "Imported settings from \(url.lastPathComponent)"
            } catch {
                porterStatus = error.localizedDescription
            }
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
