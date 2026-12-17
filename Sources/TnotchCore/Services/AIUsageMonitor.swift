import Foundation

public enum AIProviderKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case claude = "Claude Code"
    case codex = "Codex"
    case orca = "Orca"
    case gemini = "Gemini CLI"

    public var id: String { rawValue }

    public var shortName: String {
        switch self {
        case .claude: return "Claude"
        case .codex: return "Codex"
        case .orca: return "Orca"
        case .gemini: return "Gemini"
        }
    }

    public var symbolName: String {
        switch self {
        case .claude: return "sparkles"
        case .codex: return "chevron.left.forwardslash.chevron.right"
        case .orca: return "waveform.path.ecg"
        case .gemini: return "diamond.fill"
        }
    }
}

public struct AIUsageEvent: Sendable, Equatable {
    public let provider: AIProviderKind
    public let timestamp: Date
    public let model: String
    public let inputTokens: Int
    public let outputTokens: Int
    public let cachedTokens: Int

    public var totalTokens: Int {
        inputTokens + outputTokens + cachedTokens
    }

    public init(
        provider: AIProviderKind,
        timestamp: Date,
        model: String,
        inputTokens: Int,
        outputTokens: Int,
        cachedTokens: Int = 0
    ) {
        self.provider = provider
        self.timestamp = timestamp
        self.model = model
        self.inputTokens = max(0, inputTokens)
        self.outputTokens = max(0, outputTokens)
        self.cachedTokens = max(0, cachedTokens)
    }
}

struct CodexUsageParserState {
    var activeModel = "codex"
    var lastCumulativeTotal = 0
}

public struct AIProviderUsageSummary: Identifiable, Codable, Sendable, Equatable {
    public var id: AIProviderKind { provider }
    public let provider: AIProviderKind
    public let todayTokens: Int
    public let fiveHourTokens: Int
    public let latestModel: String?
    public let lastActiveAt: Date?
    public let fiveHourWindowResetIn: TimeInterval?
    public let eventCountToday: Int
    public let cachedTokensToday: Int
    public let estimatedTodayCostUSD: Double

    public init(
        provider: AIProviderKind,
        timestampProvider: Never? = nil,
        todayTokens: Int,
        fiveHourTokens: Int,
        latestModel: String?,
        lastActiveAt: Date?,
        fiveHourWindowResetIn: TimeInterval?,
        eventCountToday: Int,
        cachedTokensToday: Int = 0,
        estimatedTodayCostUSD: Double = 0
    ) {
        self.provider = provider
        self.todayTokens = todayTokens
        self.fiveHourTokens = fiveHourTokens
        self.latestModel = latestModel
        self.lastActiveAt = lastActiveAt
        self.fiveHourWindowResetIn = fiveHourWindowResetIn
        self.eventCountToday = eventCountToday
        self.cachedTokensToday = cachedTokensToday
        self.estimatedTodayCostUSD = estimatedTodayCostUSD
    }

    public var isActiveRecently: Bool {
        guard let last = lastActiveAt else { return false }
        return Date().timeIntervalSince(last) < 60 * 30
    }
}

public struct AIUsageSnapshot: Codable, Sendable, Equatable {
    public let providers: [AIProviderUsageSummary]
    public let updatedAt: Date
    public let fiveHourBudget: Int

    public init(providers: [AIProviderUsageSummary], updatedAt: Date, fiveHourBudget: Int) {
        self.providers = providers
        self.updatedAt = updatedAt
        self.fiveHourBudget = fiveHourBudget
    }

    public var totalTodayTokens: Int {
        providers.reduce(0) { $0 + $1.todayTokens }
    }

    public var totalFiveHourTokens: Int {
        providers.reduce(0) { $0 + $1.fiveHourTokens }
    }

    public var primaryActiveProvider: AIProviderUsageSummary? {
        providers
            .filter { $0.fiveHourTokens > 0 || $0.todayTokens > 0 }
            .sorted { ($0.lastActiveAt ?? .distantPast) > ($1.lastActiveAt ?? .distantPast) }
            .first
    }

    public var nextResetCountdown: TimeInterval? {
        providers.compactMap(\.fiveHourWindowResetIn).min()
    }

    public var fiveHourProgress: Double {
        guard fiveHourBudget > 0 else { return 0 }
        return min(1.0, Double(totalFiveHourTokens) / Double(fiveHourBudget))
    }

    public static func sample(now: Date = Date()) -> AIUsageSnapshot {
        AIUsageSnapshot(
            providers: [
                AIProviderUsageSummary(
                    provider: .claude,
                    todayTokens: 1_842_000,
                    fiveHourTokens: 742_500,
                    latestModel: "claude-opus-5-5",
                    lastActiveAt: now.addingTimeInterval(-420),
                    fiveHourWindowResetIn: 3 * 3600 + 42 * 60,
                    eventCountToday: 46
                ),
                AIProviderUsageSummary(
                    provider: .orca,
                    todayTokens: 1_128_400,
                    fiveHourTokens: 615_200,
                    latestModel: "gemini-4-hydrogen",
                    lastActiveAt: now.addingTimeInterval(-45),
                    fiveHourWindowResetIn: 4 * 3600 + 18 * 60,
                    eventCountToday: 31
                ),
                AIProviderUsageSummary(
                    provider: .codex,
                    todayTokens: 620_900,
                    fiveHourTokens: 294_100,
                    latestModel: "gpt-5.3-codex",
                    lastActiveAt: now.addingTimeInterval(-1900),
                    fiveHourWindowResetIn: 2 * 3600 + 55 * 60,
                    eventCountToday: 18
                ),
                AIProviderUsageSummary(
                    provider: .gemini,
                    todayTokens: 145_000,
                    fiveHourTokens: 0,
                    latestModel: "gemini-3-pro",
                    lastActiveAt: now.addingTimeInterval(-22000),
                    fiveHourWindowResetIn: nil,
                    eventCountToday: 5
                )
            ],
            updatedAt: now,
            fiveHourBudget: 5_000_000
        )
    }
}

public enum AIUsageLogParser {
    private static let isoFormatterFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoFormatterStandard: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    public static func parseDate(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        return isoFormatterFractional.date(from: raw) ?? isoFormatterStandard.date(from: raw)
    }

    /// Parses Claude Code `~/.claude/projects/**/*.jsonl` lines.
    public static func parseClaudeJSONL(_ content: String) -> [AIUsageEvent] {
        var events: [AIUsageEvent] = []
        content.enumerateLines { line, _ in
            autoreleasepool {
                guard line.contains("\"usage\"") else { return }
                let json = AIJSONLine(line)
                guard let timestamp = parseDate(json.string("timestamp")),
                      let usageRange = json.objectRange("usage") else {
                    return
                }

                let model = json.string("model")
                    ?? json.string("requestedModel")
                    ?? "claude"
                let input = json.int("input_tokens", within: usageRange) ?? 0
                let output = json.int("output_tokens", within: usageRange) ?? 0
                let cacheCreate = json.int("cache_creation_input_tokens", within: usageRange) ?? 0
                let cacheRead = json.int("cache_read_input_tokens", within: usageRange) ?? 0

                events.append(
                    AIUsageEvent(
                        provider: .claude,
                        timestamp: timestamp,
                        model: model,
                        inputTokens: input,
                        outputTokens: output,
                        cachedTokens: cacheCreate + cacheRead
                    )
                )
            }
        }
        return events
    }

    /// Parses Codex `~/.codex/sessions/**/*.jsonl` `token_count` events.
    public static func parseCodexJSONL(_ content: String) -> [AIUsageEvent] {
        var state = CodexUsageParserState()
        return parseCodexJSONL(content, state: &state)
    }

    static func parseCodexJSONL(_ content: String, state: inout CodexUsageParserState) -> [AIUsageEvent] {
        var events: [AIUsageEvent] = []
        var parserState = state

        content.enumerateLines { line, _ in
            autoreleasepool {
                let json = AIJSONLine(line)
                if line.contains("\"session_meta\"") || line.contains("\"turn_context\""),
                   let model = json.string("model"), !model.isEmpty {
                    parserState.activeModel = model
                }

                guard line.contains("\"token_count\"") else { return }
                guard let timestamp = parseDate(json.string("timestamp")) else { return }
                if let usageRange = json.objectRange("last_token_usage") {
                    let input = json.int("input_tokens", within: usageRange) ?? 0
                    let cached = json.int("cached_input_tokens", within: usageRange) ?? 0
                    let cacheWrite = json.int("cache_write_input_tokens", within: usageRange) ?? 0
                    let output = json.int("output_tokens", within: usageRange) ?? 0
                    let total = json.int("total_tokens", within: usageRange) ?? (input + cached + cacheWrite + output)

                    if input + output + cached > 0 {
                        events.append(AIUsageEvent(
                            provider: .codex,
                            timestamp: timestamp,
                            model: parserState.activeModel,
                            inputTokens: input,
                            outputTokens: output,
                            cachedTokens: cached + cacheWrite
                        ))
                        parserState.lastCumulativeTotal += total
                        return
                    } else if total > 0 {
                        events.append(AIUsageEvent(
                            provider: .codex,
                            timestamp: timestamp,
                            model: parserState.activeModel,
                            inputTokens: total,
                            outputTokens: 0,
                            cachedTokens: 0
                        ))
                        parserState.lastCumulativeTotal += total
                        return
                    }
                }

                if let totalRange = json.objectRange("total_token_usage"),
                   let total = json.int("total_tokens", within: totalRange),
                   total > parserState.lastCumulativeTotal {
                    let delta = total - parserState.lastCumulativeTotal
                    parserState.lastCumulativeTotal = total
                    events.append(AIUsageEvent(
                        provider: .codex,
                        timestamp: timestamp,
                        model: parserState.activeModel,
                        inputTokens: delta,
                        outputTokens: 0,
                        cachedTokens: 0
                    ))
                }
            }
        }
        state = parserState
        return events
    }

    private struct AIJSONLine {
        private let bytes: [UInt8]

        init(_ line: String) {
            bytes = Array(line.utf8)
        }

        func objectRange(_ key: String) -> Range<Int>? {
            guard let range = valueRange(for: key), bytes[range.lowerBound] == 0x7B else { return nil }
            return range
        }

        func int(_ key: String, within scope: Range<Int>? = nil) -> Int? {
            guard let range = valueRange(for: key, within: scope), bytes[range.lowerBound] != 0x7B,
                  bytes[range.lowerBound] != 0x22 else { return nil }
            return Int(String(decoding: bytes[range], as: UTF8.self))
        }

        func string(_ key: String) -> String? {
            guard let range = valueRange(for: key), bytes[range.lowerBound] == 0x22,
                  let value = try? JSONSerialization.jsonObject(with: Data(bytes[range]), options: .fragmentsAllowed) as? String else {
                return nil
            }
            return value
        }

        private func valueRange(for key: String, within scope: Range<Int>? = nil) -> Range<Int>? {
            let needle = Array("\"\(key)\"".utf8)
            let bounds = scope ?? bytes.startIndex..<bytes.endIndex
            guard bounds.count >= needle.count + 2 else { return nil }

            var index = bounds.lowerBound
            while index < bounds.upperBound {
                guard bytes[index] == 0x22 else { index += 1; continue }
                let keyStart = index
                index += 1
                var escaped = false
                while index < bounds.upperBound {
                    let byte = bytes[index]
                    if escaped { escaped = false }
                    else if byte == 0x5C { escaped = true }
                    else if byte == 0x22 { break }
                    index += 1
                }
                guard index < bounds.upperBound else { return nil }
                let isKey = index - keyStart + 1 == needle.count
                    && bytes[keyStart...index].elementsEqual(needle)
                index += 1
                guard isKey else { continue }

                var colon = index
                while colon < bounds.upperBound && Self.isWhitespace(bytes[colon]) { colon += 1 }
                guard colon < bounds.upperBound, bytes[colon] == 0x3A else { continue }

                var valueStart = colon + 1
                while valueStart < bounds.upperBound && Self.isWhitespace(bytes[valueStart]) { valueStart += 1 }
                guard valueStart < bounds.upperBound else { return nil }

                if bytes[valueStart] == 0x7B {
                    var depth = 0
                    var inString = false
                    var escaped = false
                    for index in valueStart..<bounds.upperBound {
                        let byte = bytes[index]
                        if inString {
                            if escaped { escaped = false }
                            else if byte == 0x5C { escaped = true }
                            else if byte == 0x22 { inString = false }
                        } else if byte == 0x22 { inString = true }
                        else if byte == 0x7B { depth += 1 }
                        else if byte == 0x7D {
                            depth -= 1
                            if depth == 0 { return valueStart..<(index + 1) }
                        }
                    }
                    return nil
                }

                if bytes[valueStart] == 0x22 {
                    var escaped = false
                    for index in (valueStart + 1)..<bounds.upperBound {
                        let byte = bytes[index]
                        if escaped { escaped = false }
                        else if byte == 0x5C { escaped = true }
                        else if byte == 0x22 { return valueStart..<(index + 1) }
                    }
                    return nil
                }

                var end = valueStart
                while end < bounds.upperBound && bytes[end] != 0x2C && bytes[end] != 0x7D && !Self.isWhitespace(bytes[end]) { end += 1 }
                return end > valueStart ? valueStart..<end : nil
            }
            return nil
        }

        private static func isWhitespace(_ byte: UInt8) -> Bool {
            byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D
        }
    }

    /// Parses Orca / Antigravity `transcript.jsonl` lines (`created_at`, `model`, `input_tokens`, `cache_read_tokens`, `output_tokens`).
    public static func parseOrcaTranscriptJSONL(_ content: String) -> [AIUsageEvent] {
        var events: [AIUsageEvent] = []
        content.enumerateLines { line, _ in
            guard line.contains("input_tokens") || line.contains("output_tokens"),
                  let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let timestamp = parseDate(obj["created_at"] as? String) else {
                return
            }

            let input = (obj["input_tokens"] as? Int) ?? 0
            let output = (obj["output_tokens"] as? Int) ?? 0
            let cached = (obj["cache_read_tokens"] as? Int) ?? 0
            guard input + output + cached > 0 else { return }
            let model = (obj["model"] as? String) ?? "antigravity"

            events.append(
                AIUsageEvent(
                    provider: .orca,
                    timestamp: timestamp,
                    model: model,
                    inputTokens: input,
                    outputTokens: output,
                    cachedTokens: cached
                )
            )
        }
        return events
    }

    /// Parses Gemini CLI JSON session files (`usageMetadata` / `tokens` objects).
    public static func parseGeminiSessionJSON(_ data: Data) -> [AIUsageEvent] {
        guard let root = try? JSONSerialization.jsonObject(with: data) else {
            return []
        }
        var events: [AIUsageEvent] = []
        let fallbackDate = Date()

        func walk(_ node: Any, currentTimestamp: Date, currentModel: String) {
            if let dict = node as? [String: Any] {
                let ts = parseDate(dict["timestamp"] as? String)
                    ?? parseDate(dict["createdAt"] as? String)
                    ?? currentTimestamp
                let model = (dict["model"] as? String) ?? currentModel

                if let tokens = dict["tokens"] as? [String: Any] {
                    let input = (tokens["input"] as? Int) ?? (tokens["prompt"] as? Int) ?? 0
                    let output = (tokens["output"] as? Int) ?? (tokens["candidates"] as? Int) ?? 0
                    let cached = (tokens["cached"] as? Int) ?? 0
                    if input + output + cached > 0 {
                        events.append(
                            AIUsageEvent(
                                provider: .gemini,
                                timestamp: ts,
                                model: model,
                                inputTokens: input,
                                outputTokens: output,
                                cachedTokens: cached
                            )
                        )
                    }
                } else if let usage = dict["usageMetadata"] as? [String: Any] {
                    let input = (usage["promptTokenCount"] as? Int) ?? 0
                    let output = (usage["candidatesTokenCount"] as? Int) ?? 0
                    let cached = (usage["cachedContentTokenCount"] as? Int) ?? 0
                    if input + output + cached > 0 {
                        events.append(
                            AIUsageEvent(
                                provider: .gemini,
                                timestamp: ts,
                                model: model,
                                inputTokens: input,
                                outputTokens: output,
                                cachedTokens: cached
                            )
                        )
                    }
                }

                for value in dict.values {
                    walk(value, currentTimestamp: ts, currentModel: model)
                }
            } else if let array = node as? [Any] {
                for item in array {
                    walk(item, currentTimestamp: currentTimestamp, currentModel: currentModel)
                }
            }
        }

        walk(root, currentTimestamp: fallbackDate, currentModel: "gemini-cli")
        return events
    }

    public static func aggregate(
        events: [AIUsageEvent],
        now: Date = Date(),
        calendar: Calendar = .current,
        fiveHourBudget: Int = 5_000_000
    ) -> AIUsageSnapshot {
        var accumulator = AIUsageAccumulator(now: now, calendar: calendar, fiveHourBudget: fiveHourBudget)
        accumulator.consume(contentsOf: events)
        return accumulator.snapshot
    }
}

private struct AIUsageAccumulator {
    private struct ProviderTotals {
        var todayTokens = 0
        var fiveHourTokens = 0
        var latest: AIUsageEvent?
        var earliestInWindow: Date?
        var eventCountToday = 0
        var cachedTokensToday = 0
        var estimatedTodayCostUSD = 0.0
    }

    private let now: Date
    private let startOfToday: Date
    private let futureLimit: Date
    private let fiveHourCutoff: Date
    private let fiveHourBudget: Int
    private var totals = Dictionary(uniqueKeysWithValues: AIProviderKind.allCases.map { ($0, ProviderTotals()) })

    init(now: Date, calendar: Calendar, fiveHourBudget: Int) {
        self.now = now
        self.startOfToday = calendar.startOfDay(for: now)
        self.futureLimit = now.addingTimeInterval(60)
        self.fiveHourCutoff = now.addingTimeInterval(-5 * 3600)
        self.fiveHourBudget = fiveHourBudget
    }

    mutating func consume(contentsOf events: [AIUsageEvent]) {
        for event in events { consume(event) }
    }

    mutating func consume(_ event: AIUsageEvent) {
        var provider = totals[event.provider, default: ProviderTotals()]
        if provider.latest == nil || event.timestamp > provider.latest!.timestamp {
            provider.latest = event
        }
        if event.timestamp >= fiveHourCutoff && event.timestamp <= futureLimit {
            provider.fiveHourTokens += event.totalTokens
            if provider.earliestInWindow == nil || event.timestamp < provider.earliestInWindow! {
                provider.earliestInWindow = event.timestamp
            }
        }
        if event.timestamp >= startOfToday && event.timestamp <= futureLimit {
            provider.todayTokens += event.totalTokens
            provider.cachedTokensToday += event.cachedTokens
            provider.eventCountToday += 1
            provider.estimatedTodayCostUSD += AIUsageCostEstimator.estimateUSD(
                inputTokens: event.inputTokens,
                outputTokens: event.outputTokens,
                cachedTokens: event.cachedTokens,
                model: event.model
            )
        }
        totals[event.provider] = provider
    }

    var snapshot: AIUsageSnapshot {
        let summaries = AIProviderKind.allCases.map { kind -> AIProviderUsageSummary in
            let value = totals[kind] ?? ProviderTotals()
            let resetIn = value.earliestInWindow.map {
                max(0, $0.addingTimeInterval(5 * 3600).timeIntervalSince(now))
            }
            return AIProviderUsageSummary(
                provider: kind,
                todayTokens: value.todayTokens,
                fiveHourTokens: value.fiveHourTokens,
                latestModel: value.latest?.model,
                lastActiveAt: value.latest?.timestamp,
                fiveHourWindowResetIn: resetIn,
                eventCountToday: value.eventCountToday,
                cachedTokensToday: value.cachedTokensToday,
                estimatedTodayCostUSD: value.estimatedTodayCostUSD
            )
        }
        return AIUsageSnapshot(providers: summaries, updatedAt: now, fiveHourBudget: fiveHourBudget)
    }
}

@MainActor
public final class AIUsageMonitor: ObservableObject {
    @Published public private(set) var snapshot: AIUsageSnapshot
    @Published public private(set) var isScanning = false

    private var timer: Timer?
    private var fiveHourBudget: Int = 5_000_000

    public init(snapshot: AIUsageSnapshot? = nil) {
        self.snapshot = snapshot ?? Self.loadCachedSnapshot() ?? AIUsageSnapshot(
            providers: [],
            updatedAt: .distantPast,
            fiveHourBudget: 5_000_000
        )
    }

    public static func demo() -> AIUsageMonitor {
        AIUsageMonitor(snapshot: .sample())
    }

    public func start(
        interval: TimeInterval = 30.0,
        fiveHourBudget: Int = 5_000_000,
        scanIfStaleOnStart: Bool = true
    ) {
        self.fiveHourBudget = fiveHourBudget
        stop()
        let scanInterval = max(60, interval)
        if scanIfStaleOnStart, Date().timeIntervalSince(snapshot.updatedAt) >= scanInterval {
            refresh()
        }
        timer = Timer.scheduledTimer(withTimeInterval: scanInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
    }

    public func updateBudget(_ budget: Int) {
        fiveHourBudget = max(100_000, budget)
        snapshot = AIUsageSnapshot(
            providers: snapshot.providers,
            updatedAt: snapshot.updatedAt,
            fiveHourBudget: fiveHourBudget
        )
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    public func refresh() {
        guard !isScanning else { return }
        isScanning = true
        let budget = fiveHourBudget

        Task.detached(priority: .background) {
            let result = Self.scanLocalLogs(fiveHourBudget: budget)
            await MainActor.run {
                self.snapshot = result
                self.isScanning = false
                self.saveCachedSnapshot(result)
            }
        }
    }

    private static func loadCachedSnapshot() -> AIUsageSnapshot? {
        guard let url = cacheURL,
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(AIUsageSnapshot.self, from: data)
    }

    private func saveCachedSnapshot(_ snapshot: AIUsageSnapshot) {
        guard let url = Self.cacheURL,
              let data = try? JSONEncoder().encode(snapshot) else { return }
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? data.write(to: url, options: .atomic)
    }

    private static var cacheURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Tnotch/ai-usage-cache.json")
    }

    nonisolated public static func scanLocalLogs(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        now: Date = Date(),
        fiveHourBudget: Int = 5_000_000
    ) -> AIUsageSnapshot {
        let cutoff = now.addingTimeInterval(-36 * 3600)
        var accumulator = AIUsageAccumulator(now: now, calendar: .current, fiveHourBudget: fiveHourBudget)

        // 1. Claude Code (~/.claude/projects/**/*.jsonl)
        let claudeRoot = homeDirectory.appendingPathComponent(".claude/projects", isDirectory: true)
        for file in recentFiles(under: claudeRoot, suffix: ".jsonl", modifiedAfter: cutoff, limit: 80) {
            consumeJSONLFile(file, parser: AIUsageLogParser.parseClaudeJSONL) { accumulator.consume($0) }
        }

        // 2. Codex (~/.codex/sessions/**/*.jsonl)
        let codexRoot = homeDirectory.appendingPathComponent(".codex/sessions", isDirectory: true)
        for file in recentFiles(under: codexRoot, suffix: ".jsonl", modifiedAfter: cutoff, limit: 40) {
            var parserState = CodexUsageParserState()
            consumeJSONLFile(file, parser: { chunk in
                AIUsageLogParser.parseCodexJSONL(chunk, state: &parserState)
            }) { accumulator.consume($0) }
        }

        // 3. Orca / Antigravity transcripts
        let orcaRoot = homeDirectory.appendingPathComponent("Library/Application Support/orca/agy-sessions", isDirectory: true)
        for file in recentFiles(under: orcaRoot, exactFileName: "transcript.jsonl", modifiedAfter: cutoff, limit: 40) {
            consumeJSONLFile(file, parser: AIUsageLogParser.parseOrcaTranscriptJSONL) { accumulator.consume($0) }
        }
        let antigravityRoot = homeDirectory.appendingPathComponent(".gemini/antigravity/brain", isDirectory: true)
        for file in recentFiles(under: antigravityRoot, exactFileName: "transcript.jsonl", modifiedAfter: cutoff, limit: 20) {
            consumeJSONLFile(file, parser: AIUsageLogParser.parseOrcaTranscriptJSONL) { accumulator.consume($0) }
        }

        // 4. Gemini CLI (~/.gemini/tmp or chats JSON)
        for sub in [".gemini/tmp", ".gemini/chats"] {
            let geminiRoot = homeDirectory.appendingPathComponent(sub, isDirectory: true)
            for file in recentFiles(under: geminiRoot, suffix: ".json", modifiedAfter: cutoff, limit: 30) {
                if let data = try? Data(contentsOf: file) {
                    autoreleasepool {
                        accumulator.consume(contentsOf: AIUsageLogParser.parseGeminiSessionJSON(data))
                    }
                }
            }
        }

        return accumulator.snapshot
    }

    nonisolated private static func consumeJSONLFile(
        _ file: URL,
        parser: (String) -> [AIUsageEvent],
        consume: (AIUsageEvent) -> Void
    ) {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return }
        defer { try? handle.close() }

        let chunkSize = 256 * 1024
        var pending = Data()
        while true {
            let hasMore = autoreleasepool { () -> Bool in
                guard let chunk = try? handle.read(upToCount: chunkSize), !chunk.isEmpty else { return false }
                pending.append(chunk)
                guard let newline = pending.lastIndex(of: 0x0A) else { return true }
                let completeLength = pending.distance(from: pending.startIndex, to: newline) + 1
                let complete = pending.prefix(completeLength)
                let text = String(decoding: complete, as: UTF8.self)
                for event in parser(text) { consume(event) }
                pending = Data(pending.suffix(from: pending.index(after: newline)))
                return true
            }
            if !hasMore { break }
        }

        if !pending.isEmpty {
            autoreleasepool {
                let text = String(decoding: pending, as: UTF8.self)
                for event in parser(text) { consume(event) }
            }
        }
    }

    nonisolated private static func recentFiles(
        under root: URL,
        suffix: String? = nil,
        exactFileName: String? = nil,
        modifiedAfter: Date,
        limit: Int
    ) -> [URL] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: root.path),
              let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
                options: [.skipsHiddenFiles]
              ) else {
            return []
        }

        var matched: [(url: URL, modDate: Date)] = []
        for case let url as URL in enumerator {
            let name = url.lastPathComponent
            if let suffix, !name.hasSuffix(suffix) { continue }
            if let exactFileName, name != exactFileName { continue }
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey]),
                  values.isRegularFile == true,
                  let mod = values.contentModificationDate,
                  mod >= modifiedAfter else {
                continue
            }
            matched.append((url, mod))
        }

        return matched
            .sorted { $0.modDate > $1.modDate }
            .prefix(limit)
            .map(\.url)
    }
}
