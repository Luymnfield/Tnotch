import CoreGraphics
import Foundation
import XCTest
@testable import TnotchCore

final class NotchGeometryTests: XCTestCase {
    func testNotchedMacBookProGeometry() {
        let display = DisplayGeometryInput(
            displayID: 1,
            localizedName: "Built-in Liquid Retina XDR",
            screenFrame: CGRect(x: 0, y: 0, width: 1728, height: 1117),
            visibleFrame: CGRect(x: 0, y: 0, width: 1728, height: 1079),
            auxiliaryTopLeftArea: CGRect(x: 0, y: 1079, width: 764, height: 38),
            auxiliaryTopRightArea: CGRect(x: 964, y: 1079, width: 764, height: 38)
        )

        XCTAssertTrue(display.hasHardwareNotch)
        XCTAssertEqual(display.hardwareNotchWidth, 200, accuracy: 0.5)
        XCTAssertEqual(display.hardwareNotchHeight, 38, accuracy: 0.5)

        let metrics = NotchGeometryCalculator.calculate(
            for: display,
            style: .standard,
            leftWingContentWidth: 110,
            rightWingContentWidth: 110,
            externalTopMargin: 8
        )

        XCTAssertTrue(metrics.hasHardwareNotch)
        XCTAssertTrue(metrics.isTopFlush)
        XCTAssertEqual(metrics.topMargin, 0)
        XCTAssertEqual(metrics.cameraCoreWidth, 200, accuracy: 0.5)
        XCTAssertEqual(metrics.collapsedFrame.maxY, display.screenFrame.maxY, accuracy: 0.5)
        XCTAssertEqual(metrics.collapsedFrame.midX, display.screenFrame.midX, accuracy: 1.0)
        XCTAssertGreaterThan(metrics.collapsedWidth, metrics.cameraCoreWidth + 160)
        XCTAssertEqual(metrics.expandedFrame.maxY, display.screenFrame.maxY, accuracy: 0.5)
        XCTAssertTrue(metrics.containerWindowFrame.contains(metrics.expandedFrame))
    }

    func testNonNotchedExternalDisplayFallback() {
        let external = DisplayGeometryInput(
            displayID: 2,
            localizedName: "Studio Display",
            screenFrame: CGRect(x: 1728, y: 0, width: 2560, height: 1440),
            visibleFrame: CGRect(x: 1728, y: 0, width: 2560, height: 1415),
            auxiliaryTopLeftArea: nil,
            auxiliaryTopRightArea: nil
        )

        XCTAssertFalse(external.hasHardwareNotch)

        let metrics = NotchGeometryCalculator.calculate(
            for: external,
            style: .minimalistic,
            externalTopMargin: 6
        )

        XCTAssertFalse(metrics.hasHardwareNotch)
        XCTAssertFalse(metrics.isTopFlush)
        XCTAssertEqual(metrics.topMargin, 6)
        XCTAssertEqual(metrics.collapsedFrame.maxY, external.screenFrame.maxY - 6, accuracy: 0.5)
        XCTAssertEqual(metrics.collapsedFrame.midX, external.screenFrame.midX, accuracy: 1.0)
        XCTAssertEqual(metrics.collapsedHeight, 30)

        // Clamps negative or excessive top margin cleanly to [0, 12]
        let clampedZero = NotchGeometryCalculator.calculate(for: external, externalTopMargin: -10)
        XCTAssertEqual(clampedZero.topMargin, 0)
        XCTAssertTrue(clampedZero.isTopFlush)

        let clampedMax = NotchGeometryCalculator.calculate(for: external, externalTopMargin: 40)
        XCTAssertEqual(clampedMax.topMargin, 12)
    }

    func testNarrowScreenClampsExpandedWidth() {
        let narrow = DisplayGeometryInput(
            displayID: 3,
            localizedName: "Compact Display",
            screenFrame: CGRect(x: 0, y: 0, width: 520, height: 600),
            visibleFrame: CGRect(x: 0, y: 0, width: 520, height: 575),
            auxiliaryTopLeftArea: nil,
            auxiliaryTopRightArea: nil
        )

        let metrics = NotchGeometryCalculator.calculate(
            for: narrow,
            expandedSize: CGSize(width: 644, height: 234)
        )

        XCTAssertLessThanOrEqual(metrics.expandedWidth, 520 - 32)
    }

    func testAutoAdaptsToMultipleMacBookNotchSizesAndScaledResolutions() {
        // 16" MBP scaled (185 x 32)
        let mbp16 = DisplayGeometryInput(
            displayID: 10,
            localizedName: "Built-in Retina Display",
            screenFrame: CGRect(x: 0, y: 0, width: 1728, height: 1117),
            visibleFrame: CGRect(x: 0, y: 0, width: 1728, height: 1085),
            auxiliaryTopLeftArea: CGRect(x: 0, y: 1085, width: 771.5, height: 32),
            auxiliaryTopRightArea: CGRect(x: 956.5, y: 1085, width: 771.5, height: 32)
        )
        let m16 = NotchGeometryCalculator.calculate(for: mbp16, leftWingContentWidth: 168, rightWingContentWidth: 172)
        XCTAssertEqual(m16.cameraCoreWidth, 185, accuracy: 0.5)
        XCTAssertEqual(m16.collapsedHeight, 32, accuracy: 0.5)
        XCTAssertEqual(m16.leftWingWidth, m16.rightWingWidth, accuracy: 0.5)
        XCTAssertEqual(m16.collapsedFrame.midX, 864, accuracy: 0.5)
        XCTAssertGreaterThan(m16.collapsedWidth, 185 + 320)

        // High-density "More Space" scaling where menu bar / notch height drops to 28pt
        let mbpScaledDense = DisplayGeometryInput(
            displayID: 11,
            localizedName: "Built-in Retina Display",
            screenFrame: CGRect(x: 0, y: 0, width: 2056, height: 1329),
            visibleFrame: CGRect(x: 0, y: 0, width: 2056, height: 1301),
            auxiliaryTopLeftArea: CGRect(x: 0, y: 1301, width: 940, height: 28),
            auxiliaryTopRightArea: CGRect(x: 1116, y: 1301, width: 940, height: 28)
        )
        let mDense = NotchGeometryCalculator.calculate(for: mbpScaledDense, leftWingContentWidth: 168, rightWingContentWidth: 168)
        XCTAssertEqual(mDense.cameraCoreWidth, 176, accuracy: 0.5)
        XCTAssertEqual(mDense.collapsedHeight, 28, accuracy: 0.5)

        // Narrow scaled notched display clamps wings safely inside auxiliary areas
        let narrowNotch = DisplayGeometryInput(
            displayID: 12,
            localizedName: "Scaled Narrow",
            screenFrame: CGRect(x: 0, y: 0, width: 1024, height: 665),
            visibleFrame: CGRect(x: 0, y: 0, width: 1024, height: 631),
            auxiliaryTopLeftArea: CGRect(x: 0, y: 631, width: 412, height: 34),
            auxiliaryTopRightArea: CGRect(x: 612, y: 631, width: 412, height: 34)
        )
        let mNarrow = NotchGeometryCalculator.calculate(for: narrowNotch, leftWingContentWidth: 260, rightWingContentWidth: 260)
        XCTAssertLessThanOrEqual(mNarrow.leftWingWidth, 412 - 28)
        XCTAssertLessThan(mNarrow.collapsedWidth, narrowNotch.screenFrame.width * 0.65)
    }

    @MainActor
    func testCollapsedWingSizeDefaultsWideForExtraInfo() {
        let suite = UserDefaults(suiteName: "com.toolula.tnotch.tests.wings.\(UUID().uuidString)")!
        let settings = TnotchSettings(defaults: suite)
        XCTAssertEqual(settings.collapsedWingSize, .balanced)

        let balancedCoordinator = NotchCoordinator(settings: settings)
        let balancedWidth = balancedCoordinator.metrics.collapsedWidth

        settings.collapsedWingSize = .compact
        balancedCoordinator.recomputeGeometry()
        let compactWidth = balancedCoordinator.metrics.collapsedWidth

        settings.collapsedWingSize = .extended
        balancedCoordinator.recomputeGeometry()
        let extendedWidth = balancedCoordinator.metrics.collapsedWidth

        XCTAssertGreaterThan(balancedWidth, compactWidth)
        XCTAssertGreaterThan(extendedWidth, balancedWidth)
    }

    func testCollapseAnimatedSizeClampNeverUndershootsHardwareNotch() {
        let minimum = CGSize(width: 553, height: 32)
        let undershot = CGSize(width: 540, height: 24)
        let clamped = NotchGeometryCalculator.clampAnimatedSize(undershot, minimumSize: minimum)
        XCTAssertEqual(clamped.width, 553)
        XCTAssertEqual(clamped.height, 32)

        let normal = CGSize(width: 640, height: 140)
        XCTAssertEqual(NotchGeometryCalculator.clampAnimatedSize(normal, minimumSize: minimum), normal)
    }
}

final class TelemetryFormatterTests: XCTestCase {
    func testPercentagesAndRates() {
        XCTAssertEqual(TelemetryFormatter.formatPercent(28.6), "29%")
        XCTAssertEqual(TelemetryFormatter.formatPercent(-4), "0%")
        XCTAssertEqual(TelemetryFormatter.formatPercent(120), "100%")

        XCTAssertEqual(TelemetryFormatter.formatBytesPerSecond(512), "512 B/s")
        XCTAssertEqual(TelemetryFormatter.formatBytesPerSecond(15_360), "15 KB/s")
        XCTAssertEqual(TelemetryFormatter.formatBytesPerSecond(4_820_000), "4.6 MB/s")
        XCTAssertEqual(TelemetryFormatter.formatCompactSpeed(4_820_000), "4.6M")
    }

    func testTokensStorageAndCountdowns() {
        XCTAssertEqual(TelemetryFormatter.formatTokenCount(850), "850")
        XCTAssertEqual(TelemetryFormatter.formatTokenCount(145_000), "145.0K")
        XCTAssertEqual(TelemetryFormatter.formatTokenCount(1_650_000), "1.65M")

        XCTAssertEqual(TelemetryFormatter.formatGigabytes(500_000_000_000), "500 GB")
        XCTAssertEqual(TelemetryFormatter.formatGigabytes(1_500_000_000_000), "1.50 TB")

        XCTAssertEqual(TelemetryFormatter.formatCountdown(45), "00:45")
        XCTAssertEqual(TelemetryFormatter.formatCountdown(14 * 60 + 28), "14:28")
        XCTAssertEqual(TelemetryFormatter.formatCountdown(3 * 3600 + 42 * 60), "3h 42m")
        XCTAssertEqual(TelemetryFormatter.formatWatts(18.4), "18W")
        XCTAssertEqual(TelemetryFormatter.formatWatts(6.4), "6.4W")
    }
}

@MainActor
final class FileShelfStoreTests: XCTestCase {
    func testAddDeduplicateRemoveClearAndPersist() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("TnotchShelfTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileA = tempDir.appendingPathComponent("alpha.txt")
        let fileB = tempDir.appendingPathComponent("beta.png")
        try Data("hello world".utf8).write(to: fileA)
        try Data(repeating: 0xAA, count: 2048).write(to: fileB)

        let storeURL = tempDir.appendingPathComponent("shelf.json")
        let store = FileShelfStore(storageURL: storeURL, loadExisting: false)

        XCTAssertEqual(store.addFiles([fileA, fileB, fileA]), 2)
        XCTAssertEqual(store.items.count, 2)
        XCTAssertEqual(store.items.first?.name, "beta.png")
        XCTAssertEqual(store.items.first?.fileSizeBytes, 2048)

        // Reload from disk
        let reloaded = FileShelfStore(storageURL: storeURL, loadExisting: true)
        XCTAssertEqual(reloaded.items.count, 2)

        if let first = reloaded.items.first {
            reloaded.remove(first)
        }
        XCTAssertEqual(reloaded.items.count, 1)

        reloaded.clear()
        XCTAssertTrue(reloaded.items.isEmpty)

        let afterClear = FileShelfStore(storageURL: storeURL, loadExisting: true)
        XCTAssertTrue(afterClear.items.isEmpty)
    }
}

final class AIUsageParserTests: XCTestCase {
    func testParseClaudeCodexOrcaGeminiAndAggregateFiveHourWindow() {
        let now = AIUsageLogParser.parseDate("2026-12-16T20:00:00Z")!

        let claudeJSONL = """
        {"timestamp":"2026-12-16T18:00:00.000Z","message":{"model":"claude-opus-5-5","usage":{"input_tokens":100,"output_tokens":400,"cache_creation_input_tokens":1000,"cache_read_input_tokens":2500}}}
        {"timestamp":"2026-12-16T10:00:00.000Z","message":{"model":"claude-opus-5-5","usage":{"input_tokens":50,"output_tokens":150}}}
        """
        let claudeEvents = AIUsageLogParser.parseClaudeJSONL(claudeJSONL)
        XCTAssertEqual(claudeEvents.count, 2)
        XCTAssertEqual(claudeEvents[0].totalTokens, 4000)
        XCTAssertEqual(claudeEvents[1].totalTokens, 200)

        let codexJSONL = """
        {"timestamp":"2026-12-16T19:00:00Z","type":"session_meta","payload":{"model":"gpt-5.3-codex"}}
        {"timestamp":"2026-12-16T19:05:00Z","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":200,"cached_input_tokens":800,"output_tokens":150,"total_tokens":1150}}}}
        """
        let codexEvents = AIUsageLogParser.parseCodexJSONL(codexJSONL)
        XCTAssertEqual(codexEvents.count, 1)
        XCTAssertEqual(codexEvents[0].model, "gpt-5.3-codex")
        XCTAssertEqual(codexEvents[0].totalTokens, 1150)

        let orcaJSONL = """
        {"step_index":1,"source":"MODEL","type":"PLANNER_RESPONSE","created_at":"2026-12-16T19:30:00Z","model":"gemini-4-hydrogen-high","input_tokens":5000,"cache_read_tokens":2000,"output_tokens":500}
        """
        let orcaEvents = AIUsageLogParser.parseOrcaTranscriptJSONL(orcaJSONL)
        XCTAssertEqual(orcaEvents.count, 1)
        XCTAssertEqual(orcaEvents[0].totalTokens, 7500)

        let geminiJSON = """
        {"timestamp":"2026-12-16T17:00:00Z","model":"gemini-3-pro","usageMetadata":{"promptTokenCount":300,"candidatesTokenCount":120,"cachedContentTokenCount":80}}
        """.data(using: .utf8)!
        let geminiEvents = AIUsageLogParser.parseGeminiSessionJSON(geminiJSON)
        XCTAssertEqual(geminiEvents.count, 1)
        XCTAssertEqual(geminiEvents[0].totalTokens, 500)

        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0)!
        let allEvents = claudeEvents + codexEvents + orcaEvents + geminiEvents
        let snapshot = AIUsageLogParser.aggregate(events: allEvents, now: now, calendar: utcCal, fiveHourBudget: 100_000)

        XCTAssertEqual(snapshot.totalTodayTokens, 4000 + 200 + 1150 + 7500 + 500)
        // 10:00Z Claude event (200) is outside 5h window (15:00Z..20:00Z)
        XCTAssertEqual(snapshot.totalFiveHourTokens, 4000 + 1150 + 7500 + 500)

        let claudeSummary = snapshot.providers.first { $0.provider == .claude }
        XCTAssertEqual(claudeSummary?.todayTokens, 4200)
        XCTAssertEqual(claudeSummary?.fiveHourTokens, 4000)
        // Earliest in-window Claude event is at 18:00Z -> resets at 23:00Z (3h from 20:00Z)
        XCTAssertEqual(claudeSummary?.fiveHourWindowResetIn ?? -1, 3 * 3600, accuracy: 1.0)
    }
}

final class SpotifyPlaybackTests: XCTestCase {
    func testParsesSpotifyPlaybackWithoutFavoriteField() {
        let state = SpotifyPlaybackOutputParser.parse(
            "playing||I Will Wait For You||The Chainsmokers||I Will Wait For You||214,022||17,4"
        )

        XCTAssertEqual(state?.source, .spotify)
        XCTAssertTrue(state?.isPlaying == true)
        XCTAssertEqual(state?.title, "I Will Wait For You")
        XCTAssertEqual(state?.artist, "The Chainsmokers")
        XCTAssertEqual(state?.album, "I Will Wait For You")
        XCTAssertEqual(state?.durationSeconds ?? 0, 214.022, accuracy: 0.001)
        XCTAssertEqual(state?.elapsedSeconds ?? 0, 17.4, accuracy: 0.001)
        XCTAssertFalse(state?.isFavorited ?? true)
    }

    func testParsesSpotifyPlaybackWithArtworkURLAndPausedState() {
        let parsed = SpotifyPlaybackOutputParser.parseWithArtwork(
            "paused||Heavenly - With Løve Remix||Said The Sky||Heavenly (With Løve Remix)||165,8||23,25||https://i.scdn.co/image/ab67616d0000b273afcb24064ff4766be7e3a62e"
        )

        XCTAssertEqual(parsed?.state.source, .spotify)
        XCTAssertFalse(parsed?.state.isPlaying ?? true)
        XCTAssertEqual(parsed?.state.title, "Heavenly - With Løve Remix")
        XCTAssertEqual(parsed?.state.artist, "Said The Sky")
        XCTAssertEqual(parsed?.state.album, "Heavenly (With Løve Remix)")
        XCTAssertEqual(parsed?.state.durationSeconds ?? 0, 165.8, accuracy: 0.001)
        XCTAssertEqual(parsed?.state.elapsedSeconds ?? 0, 23.25, accuracy: 0.001)
        XCTAssertFalse(parsed?.state.isFavorited ?? true)
        XCTAssertEqual(
            parsed?.artworkURL?.absoluteString,
            "https://i.scdn.co/image/ab67616d0000b273afcb24064ff4766be7e3a62e"
        )
    }

    func testRejectsStoppedEmptyTitleOrMalformedSpotifyOutput() {
        XCTAssertNil(SpotifyPlaybackOutputParser.parse("STOPPED"))
        XCTAssertNil(SpotifyPlaybackOutputParser.parse("playing||only a title"))
        XCTAssertNil(SpotifyPlaybackOutputParser.parse("playing||||Artist||Album||180||10"))
    }

    func testSpotifyDisablesUnsupportedAppleScriptHeartAction() {
        XCTAssertFalse(MediaPlayerSource.spotify.supportsHeart)
        XCTAssertTrue(MediaPlayerSource.appleMusic.supportsHeart)
        XCTAssertTrue(MediaPlayerSource.cider.supportsHeart)
    }

    func testWindowTitleFallbackParsesSpotifyArtistFirst() {
        let spotify = WindowTitleTrackParser.parse(
            windowTitle: "Said The Sky - Heavenly - With Løve Remix",
            source: .spotify
        )
        XCTAssertEqual(spotify?.source, .spotify)
        XCTAssertEqual(spotify?.artist, "Said The Sky")
        XCTAssertEqual(spotify?.title, "Heavenly - With Løve Remix")

        let tidal = WindowTitleTrackParser.parse(
            windowTitle: "Midnight City - M83",
            source: .tidal
        )
        XCTAssertEqual(tidal?.source, .tidal)
        XCTAssertEqual(tidal?.title, "Midnight City")
        XCTAssertEqual(tidal?.artist, "M83")

        XCTAssertNil(WindowTitleTrackParser.parse(windowTitle: "Spotify", source: .spotify))
    }
}

@MainActor
final class UtilitiesManagerTests: XCTestCase {
    func testTimerLifecycle() {
        let mgr = UtilitiesManager()
        mgr.startTimer(seconds: 120, label: "Sprint")
        XCTAssertTrue(mgr.isTimerActive)
        XCTAssertTrue(mgr.isTimerRunning)
        XCTAssertEqual(mgr.timerRemainingSeconds, 120)

        mgr.tick(elapsed: 30)
        XCTAssertEqual(mgr.timerRemainingSeconds, 90)

        mgr.addMinute()
        XCTAssertEqual(mgr.timerRemainingSeconds, 150)

        mgr.toggleTimerPause()
        XCTAssertFalse(mgr.isTimerRunning)

        mgr.tick(elapsed: 10)
        XCTAssertEqual(mgr.timerRemainingSeconds, 150)

        mgr.toggleTimerPause()
        mgr.tick(elapsed: 150)
        XCTAssertEqual(mgr.timerRemainingSeconds, 0)
        XCTAssertTrue(mgr.isTimerCompleted)
        XCTAssertFalse(mgr.isTimerRunning)

        mgr.resetTimer()
        XCTAssertFalse(mgr.isTimerActive)
        XCTAssertFalse(mgr.isTimerCompleted)
    }
}

final class TerminalEngineTests: XCTestCase {
    func testANSISGRColorsOSC7AndControlHandling() {
        var buffer = TerminalBuffer(maxLines: 50)
        buffer.feed("\u{1B}]7;file:///Users/yy/Projects/Tnotch\u{07}")
        XCTAssertEqual(buffer.latestTitle, "/Users/yy/Projects/Tnotch")

        buffer.feed("\u{1B}[36;1mHello\u{1B}[0m \u{1B}[32mWorld\u{1B}[0m\n")
        XCTAssertEqual(buffer.lines[0].plainText, "Hello World")
        XCTAssertEqual(buffer.lines[0].spans.first?.color, .cyan)
        XCTAssertEqual(buffer.lines[0].spans.first?.isBold, true)
        XCTAssertEqual(buffer.lines[0].spans.last?.color, .green)

        // Backspace & carriage return overwrite
        buffer.feed("ab\u{08}c\rXYZ")
        XCTAssertEqual(buffer.lines[1].plainText, "XYZ")

        // Clear screen CSI 2J
        buffer.feed("\u{1B}[2JFresh")
        XCTAssertEqual(buffer.lines.count, 1)
        XCTAssertEqual(buffer.lines[0].plainText, "Fresh")
    }

    @MainActor
    func testTerminalHistoryAndDisplayDirectory() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let svc = TerminalSessionService(initialDirectory: home + "/Desktop")
        XCTAssertEqual(svc.displayDirectory, "~/Desktop")

        svc.commandDraft = "echo first"
        // Recall works on recorded history
        let demo = TerminalSessionService.demo()
        XCTAssertTrue(demo.lines.count >= 4)
        XCTAssertTrue(demo.allOutputText().contains("Tnotch.app"))
    }

    @MainActor
    func testPasteFromClipboardAppendsToDraftWithoutTrailingNewline() {
        let pb = NSPasteboard(name: NSPasteboard.Name("tnotch-test-\(UUID().uuidString)"))
        defer { pb.releaseGlobally() }
        pb.clearContents()
        pb.setString("ls -la\n", forType: .string)

        let svc = TerminalSessionService(initialDirectory: NSTemporaryDirectory())
        svc.commandDraft = "cd /tmp && "
        svc.pasteFromClipboard(pb)
        XCTAssertEqual(svc.commandDraft, "cd /tmp && ls -la")

        pb.clearContents()
        svc.pasteFromClipboard(pb)
        XCTAssertEqual(svc.commandDraft, "cd /tmp && ls -la")
    }

    @MainActor
    func testEditMenuProvidesPasteShortcut() {
        _ = NSApplication.shared
        StandardEditMenu.install()
        let paste = NSApp.mainMenu?.items
            .compactMap(\.submenu)
            .flatMap(\.items)
            .first { $0.action == #selector(NSText.paste(_:)) }
        XCTAssertEqual(paste?.keyEquivalent, "v")
        XCTAssertEqual(paste?.keyEquivalentModifierMask, [.command])
    }
}

final class CalendarAndSettingsTests: XCTestCase {
    func testMonthGridMarksTodayAndEventDates() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let dec16 = cal.date(from: DateComponents(year: 2026, month: 12, day: 16))!
        let dec20Comps = DateComponents(year: 2026, month: 12, day: 20)

        let days = CalendarGridBuilder.buildMonthGrid(
            for: dec16,
            today: dec16,
            eventDates: [dec20Comps],
            calendar: cal
        )

        XCTAssertTrue(days.count == 35 || days.count == 42)
        let todayCells = days.filter(\.isToday)
        XCTAssertEqual(todayCells.count, 1)
        XCTAssertEqual(todayCells.first?.dayNumber, 16)

        let eventCells = days.filter(\.hasEvents)
        XCTAssertEqual(eventCells.count, 1)
        XCTAssertEqual(eventCells.first?.dayNumber, 20)
    }

    @MainActor
    func testCustomizableNotchModulesSettings() {
        let suite = "com.toolula.tnotch.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let settings = TnotchSettings(defaults: defaults)

        XCTAssertEqual(settings.enabledTabs, NotchTab.allCases)
        XCTAssertTrue(settings.isTabEnabled(.calendar))

        // Disable terminal & verify persistence
        settings.setTab(.terminal, enabled: false)
        XCTAssertFalse(settings.isTabEnabled(.terminal))

        let reloaded = TnotchSettings(defaults: defaults)
        XCTAssertFalse(reloaded.isTabEnabled(.terminal))

        // Reorder Calendar earlier
        let calIndexBefore = settings.enabledTabs.firstIndex(of: .calendar)!
        settings.moveTab(.calendar, offset: -1)
        XCTAssertEqual(settings.enabledTabs.firstIndex(of: .calendar), calIndexBefore - 1)

        // Cannot disable the very last remaining tab
        for tab in NotchTab.allCases where tab != .overview {
            settings.setTab(tab, enabled: false)
        }
        XCTAssertEqual(settings.enabledTabs, [.overview])
        settings.setTab(.overview, enabled: false)
        XCTAssertEqual(settings.enabledTabs, [.overview])

        settings.resetModulesToDefault()
        XCTAssertEqual(settings.enabledTabs, NotchTab.allCases)
    }
}

final class ExtendedFeaturesTests: XCTestCase {
    func testLRCParserStandardAndWordByWord() {
        let lrc = """
        [ti:Midnight City]
        [00:10.50]<00:10.50>Waiting <00:11.20>in <00:11.60>a <00:12.00>car
        [00:15.00]Simple line
        """
        let lines = LRCParser.parse(lrc)
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines[0].time, 10.5, accuracy: 0.01)
        XCTAssertEqual(lines[0].words.count, 4)
        XCTAssertEqual(lines[0].words[1].startTime, 11.2, accuracy: 0.01)
        XCTAssertEqual(lines[1].text, "Simple line")
    }

    @MainActor
    func testClipboardManagerFilterAndNavigation() {
        let mgr = ClipboardManager(storageURL: nil, loadExisting: false, isDemo: true)
        mgr.addEntry(ClipboardEntry(kind: .text, text: "first item", appName: "Notes"))
        mgr.addEntry(ClipboardEntry(kind: .link, text: "https://apple.com", appName: "Safari"))
        mgr.addEntry(ClipboardEntry(kind: .text, text: "swift test", appName: "Terminal"))

        XCTAssertEqual(mgr.items.count, 3)
        XCTAssertEqual(mgr.selectedIndex, 0)

        mgr.moveSelection(delta: 1)
        XCTAssertEqual(mgr.selectedIndex, 1)

        mgr.searchQuery = "apple"
        XCTAssertEqual(mgr.filteredItems.count, 1)
        XCTAssertEqual(mgr.filteredItems.first?.kind, .link)
    }

    func testClockAppTimerMirroringParser() {
        let suite = "com.toolula.tnotch.clocktest.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let now = Date()
        let fireDate = now.addingTimeInterval(420)
        defaults.set([
            "MTTimers": [
                [
                    "$MTTimer": [
                        "MTTimerID": "t-1",
                        "MTTimerState": 3,
                        "MTTimerDuration": 600.0,
                        "MTTimerTitle": "Tea",
                        "MTTimerFireTime": [
                            "$MTTimerDate": ["MTTimerDate": fireDate]
                        ]
                    ]
                ]
            ]
        ], forKey: "MTTimers")

        let timers = UtilitiesManager.readClockAppTimers(defaults: defaults, now: now)
        XCTAssertEqual(timers.count, 1)
        XCTAssertEqual(timers[0].title, "Tea")
        XCTAssertTrue(timers[0].isRunning)
        XCTAssertEqual(timers[0].remainingSeconds, 420, accuracy: 1.0)
        defaults.removePersistentDomain(forName: suite)
    }

    @MainActor
    func testJSONRPCDispatcherAndHelpers() throws {
        let coord = NotchCoordinator.demo()
        let rpc = TnotchRPCServer(coordinator: coord)

        let pingData = Data("{\"jsonrpc\":\"2.0\",\"method\":\"tnotch.ping\",\"id\":1}".utf8)
        let pingResp = try JSONSerialization.jsonObject(with: rpc.handleRPCData(pingData)) as? [String: Any]
        let pingResult = pingResp?["result"] as? [String: Any]
        XCTAssertEqual(pingResult?["app"] as? String, "Tnotch")

        let hudReq = Data("{\"jsonrpc\":\"2.0\",\"method\":\"tnotch.showHUD\",\"params\":{\"title\":\"Build OK\"},\"id\":2}".utf8)
        _ = rpc.handleRPCData(hudReq)
        XCTAssertEqual(coord.hudService.activeHUD?.title, "Build OK")

        let actReq = Data("{\"jsonrpc\":\"2.0\",\"method\":\"tnotch.setLiveActivity\",\"params\":{\"title\":\"CI\",\"subtitle\":\"Passing\"},\"id\":3}".utf8)
        _ = rpc.handleRPCData(actReq)
        XCTAssertEqual(coord.hudService.customLiveActivity?.title, "CI")

        XCTAssertEqual(BluetoothDeviceMonitor.symbolForDevice(name: "AirPods Pro"), "airpodspro")
        XCTAssertTrue(UpdateService.compareVersions("1.2.0", isGreaterThan: "1.0.9"))
        XCTAssertFalse(UpdateService.compareVersions("1.0.0", isGreaterThan: "1.0.0"))
    }
}

final class AtollParityFeaturesTests: XCTestCase {
    func testColorSwatchFormatting() {
        let swatch = PickedColorSwatch(red: 1.0, green: 0.5, blue: 0.0)
        XCTAssertEqual(swatch.hexString, "#FF8000")
        XCTAssertEqual(swatch.rgbString, "rgb(255, 128, 0)")
        XCTAssertTrue(swatch.hslString.contains("hsl(30"))
        XCTAssertTrue(swatch.swiftColorString.contains("Color(red: 1.000"))
    }

    func testDownloadMonitorScanDetectsBrowserArtifactsAndSpeed() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tnotch-dl-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let chromeFile = dir.appendingPathComponent("Xcode.xip.crdownload")
        try Data(repeating: 0xAA, count: 1024).write(to: chromeFile)

        let t0 = Date(timeIntervalSince1970: 1000)
        var prev: [String: (bytes: UInt64, date: Date)] = [:]
        let first = DownloadMonitorService.scanDirectory(dir, previousSizes: &prev, now: t0)
        XCTAssertEqual(first.count, 1)
        XCTAssertEqual(first[0].fileName, "Xcode.xip")
        XCTAssertEqual(first[0].browserLabel, "Chrome")
        XCTAssertEqual(first[0].bytesPerSecond, 0)

        try Data(repeating: 0xBB, count: 5120).write(to: chromeFile)
        let second = DownloadMonitorService.scanDirectory(dir, previousSizes: &prev, now: t0.addingTimeInterval(2.0))
        XCTAssertEqual(second.count, 1)
        XCTAssertEqual(second[0].bytesDownloaded, 5120)
        XCTAssertEqual(second[0].bytesPerSecond, 2048, accuracy: 1.0)
    }

    func testFileConverterAvailableTargetsAndTextConversion() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tnotch-conv-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let txt = dir.appendingPathComponent("notes.txt")
        try "Hello Tnotch".write(to: txt, atomically: true, encoding: .utf8)

        let targets = FileConverterService.availableTargets(for: txt)
        XCTAssertTrue(targets.contains(.rtf))
        XCTAssertTrue(targets.contains(.html))

        let out = try await FileConverterService.convert(sourceURL: txt, to: .html)
        XCTAssertTrue(FileManager.default.fileExists(atPath: out.path))
        let html = try String(contentsOf: out, encoding: .utf8)
        XCTAssertTrue(html.contains("Hello Tnotch"))
    }

    func testLocalSendAnnouncementParsing() throws {
        let payload: [String: Any] = [
            "alias": "Mac Studio",
            "fingerprint": "fp-123",
            "deviceModel": "Mac14,13",
            "deviceType": "desktop",
            "port": 53317,
            "protocol": "https"
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        let peer = LocalSendService.parseAnnouncement(data: data, senderIP: "192.168.1.50")
        XCTAssertEqual(peer?.alias, "Mac Studio")
        XCTAssertEqual(peer?.id, "fp-123")
        XCTAssertEqual(peer?.useHTTPS, true)
    }

    func testCalendarPeriodDaysForThreeDayAndWeekModes() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let wed = cal.date(from: DateComponents(year: 2026, month: 12, day: 16))!
        XCTAssertEqual(CalendarService.periodDays(for: .threeDays, referenceDate: wed, calendar: cal).count, 3)
        XCTAssertEqual(CalendarService.periodDays(for: .week, referenceDate: wed, calendar: cal).count, 7)
    }

    @MainActor
    func testSettingsPorterRoundTripOmitsSecretsAndRestoresPreferences() throws {
        let suiteA = "com.toolula.tnotch.porterA.\(UUID().uuidString)"
        let suiteB = "com.toolula.tnotch.porterB.\(UUID().uuidString)"
        let defA = UserDefaults(suiteName: suiteA)!
        let defB = UserDefaults(suiteName: suiteB)!
        defer {
            defA.removePersistentDomain(forName: suiteA)
            defB.removePersistentDomain(forName: suiteB)
        }

        let s1 = TnotchSettings(defaults: defA)
        s1.ciderAPIToken = "secret-cider-token"
        s1.weatherCity = "Zurich"
        s1.appLanguage = .chineseSimplified
        s1.osdStyle = .circular
        s1.calendarViewMode = .threeDays
        s1.shelfMoveOnDragOut = true

        let exported = try SettingsPorter.exportData(from: s1)
        let rawString = String(data: exported, encoding: .utf8) ?? ""
        XCTAssertFalse(rawString.contains("secret-cider-token"))

        let s2 = TnotchSettings(defaults: defB)
        try SettingsPorter.importData(exported, into: s2)
        XCTAssertEqual(s2.weatherCity, "Zurich")
        XCTAssertEqual(s2.appLanguage, .chineseSimplified)
        XCTAssertEqual(s2.osdStyle, .circular)
        XCTAssertEqual(s2.calendarViewMode, .threeDays)
        XCTAssertTrue(s2.shelfMoveOnDragOut)
        XCTAssertEqual(L10n.string("tab.tools", language: s2.appLanguage), "工具")
    }

    @MainActor
    func testExtensionRegistrationAndCloudCostEstimation() throws {
        let coord = NotchCoordinator.demo()
        let rpc = TnotchRPCServer(coordinator: coord)
        let req = Data("{\"jsonrpc\":\"2.0\",\"method\":\"tnotch.registerExtension\",\"params\":{\"id\":\"ext-1\",\"title\":\"Deploy\",\"lines\":[\"OK\"]},\"id\":9}".utf8)
        _ = rpc.handleRPCData(req)
        XCTAssertTrue(coord.extensionHost.extensions.contains(where: { $0.id == "ext-1" && $0.title == "Deploy" }))

        let cost = AIUsageCostEstimator.estimateUSD(inputTokens: 1_000_000, outputTokens: 100_000, cachedTokens: 1_000_000, model: "claude-sonnet")
        XCTAssertGreaterThan(cost, 4.0)
    }

    @MainActor
    func testBluetoothMonitorAndBatterySummary() {
        let hud = SystemHUDService()
        let bt = BluetoothDeviceMonitor.demo(hudService: hud)
        XCTAssertTrue(bt.isBluetoothPoweredOn)
        XCTAssertEqual(bt.connectedDevicesCount, 2)
        XCTAssertEqual(bt.devices.first?.batterySummary, "L 88% · R 86% · C 95%")

        bt.toggleBluetoothPower()
        XCTAssertFalse(bt.isBluetoothPoweredOn)
        XCTAssertEqual(hud.activeHUD?.title, "Bluetooth Off")
    }
}
