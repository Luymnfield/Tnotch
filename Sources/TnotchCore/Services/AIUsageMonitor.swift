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

public struct AIProviderUsageSummary: Identifiable, Sendable, Equatable {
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

public struct AIUsageSnapshot: Sendable, Equatable {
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
            guard line.contains("\"usage\""),
                  let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let timestamp = parseDate(obj["timestamp"] as? String),
                  let message = obj["message"] as? [String: Any],
                  let usage = message["usage"] as? [String: Any] else {
                return
            }

            let model = (message["model"] as? String) ?? (obj["requestedModel"] as? String) ?? "claude"
            let input = (usage["input_tokens"] as? Int) ?? 0
            let output = (usage["output_tokens"] as? Int) ?? 0
            let cacheCreate = (usage["cache_creation_input_tokens"] as? Int) ?? 0
            let cacheRead = (usage["cache_read_input_tokens"] as? Int) ?? 0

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
        return events
    }

    /// Parses Codex `~/.codex/sessions/**/*.jsonl` `token_count` events.
    public static func parseCodexJSONL(_ content: String) -> [AIUsageEvent] {
        var events: [AIUsageEvent] = []
        var activeModel = "codex"
        var lastCumulativeTotal = 0

        content.enumerateLines { line, _ in
            guard let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return
            }

            let type = obj["type"] as? String
            let payload = obj["payload"] as? [String: Any]
            if type == "session_meta" || type == "turn_context",
               let m = payload?["model"] as? String, !m.isEmpty {
                activeModel = m
            }

            guard type == "event_msg",
                  payload?["type"] as? String == "token_count",
                  let timestamp = parseDate(obj["timestamp"] as? String),
                  let info = payload?["info"] as? [String: Any] else {
                return
            }

            if let lastUsage = info["last_token_usage"] as? [String: Any] {
                let input = (lastUsage["input_tokens"] as? Int) ?? 0
                let cached = (lastUsage["cached_input_tokens"] as? Int) ?? 0
                let cacheWrite = (lastUsage["cache_write_input_tokens"] as? Int) ?? 0
                let output = (lastUsage["output_tokens"] as? Int) ?? 0
                let total = (lastUsage["total_tokens"] as? Int) ?? (input + cached + cacheWrite + output)

                if input + output + cached > 0 {
                    events.append(
                        AIUsageEvent(
                            provider: .codex,
                            timestamp: timestamp,
                            model: activeModel,
                            inputTokens: input,
                            outputTokens: output,
                            cachedTokens: cached + cacheWrite
                        )
                    )
                    lastCumulativeTotal += total
                    return
                } else if total > 0 {
                    events.append(
                        AIUsageEvent(
                            provider: .codex,
                            timestamp: timestamp,
                            model: activeModel,
                            inputTokens: total,
                            outputTokens: 0,
                            cachedTokens: 0
                        )
                    )
                    lastCumulativeTotal += total
                    return
                }
            }

            if let totalUsage = info["total_token_usage"] as? [String: Any],
               let total = totalUsage["total_tokens"] as? Int, total > lastCumulativeTotal {
                let delta = total - lastCumulativeTotal
                lastCumulativeTotal = total
                events.append(
                    AIUsageEvent(
                        provider: .codex,
                        timestamp: timestamp,
                        model: activeModel,
                        inputTokens: delta,
                        outputTokens: 0,
                        cachedTokens: 0
                    )
                )
            }
        }
        return events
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
        let startOfToday = calendar.startOfDay(for: now)
        let fiveHourCutoff = now.addingTimeInterval(-5 * 3600)

        let grouped = Dictionary(grouping: events, by: \.provider)
        let summaries = AIProviderKind.allCases.map { provider -> AIProviderUsageSummary in
            let list = grouped[provider] ?? []
            let todayEvents = list.filter { $0.timestamp >= startOfToday && $0.timestamp <= now.addingTimeInterval(60) }
            let windowEvents = list.filter { $0.timestamp >= fiveHourCutoff && $0.timestamp <= now.addingTimeInterval(60) }

            let todayTokens = todayEvents.reduce(0) { $0 + $1.totalTokens }
            let cachedToday = todayEvents.reduce(0) { $0 + $1.cachedTokens }
            let todayCost = todayEvents.reduce(0.0) { partial, ev in
                partial + AIUsageCostEstimator.estimateUSD(
                    inputTokens: ev.inputTokens,
                    outputTokens: ev.outputTokens,
                    cachedTokens: ev.cachedTokens,
                    model: ev.model
                )
            }
            let windowTokens = windowEvents.reduce(0) { $0 + $1.totalTokens }
            let latest = list.max { $0.timestamp < $1.timestamp }

            let resetIn: TimeInterval?
            if let earliestInWindow = windowEvents.min(by: { $0.timestamp < $1.timestamp }) {
                let resetAt = earliestInWindow.timestamp.addingTimeInterval(5 * 3600)
                resetIn = max(0, resetAt.timeIntervalSince(now))
            } else {
                resetIn = nil
            }

            return AIProviderUsageSummary(
                provider: provider,
                todayTokens: todayTokens,
                fiveHourTokens: windowTokens,
                latestModel: latest?.model,
                lastActiveAt: latest?.timestamp,
                fiveHourWindowResetIn: resetIn,
                eventCountToday: todayEvents.count,
                cachedTokensToday: cachedToday,
                estimatedTodayCostUSD: todayCost
            )
        }

        return AIUsageSnapshot(
            providers: summaries,
            updatedAt: now,
            fiveHourBudget: fiveHourBudget
        )
    }
}

@MainActor
public final class AIUsageMonitor: ObservableObject {
    @Published public private(set) var snapshot: AIUsageSnapshot
    @Published public private(set) var isScanning = false

    private var timer: Timer?
    private var fiveHourBudget: Int = 5_000_000

    public init(snapshot: AIUsageSnapshot = AIUsageSnapshot(providers: [], updatedAt: Date(), fiveHourBudget: 5_000_000)) {
        self.snapshot = snapshot
    }

    public static func demo() -> AIUsageMonitor {
        AIUsageMonitor(snapshot: .sample())
    }

    public func start(interval: TimeInterval = 30.0, fiveHourBudget: Int = 5_000_000) {
        self.fiveHourBudget = fiveHourBudget
        stop()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: max(10, interval), repeats: true) { [weak self] _ in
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

        Task.detached(priority: .utility) {
            let result = Self.scanLocalLogs(fiveHourBudget: budget)
            await MainActor.run {
                self.snapshot = result
                self.isScanning = false
            }
        }
    }

    nonisolated public static func scanLocalLogs(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        now: Date = Date(),
        fiveHourBudget: Int = 5_000_000
    ) -> AIUsageSnapshot {
        let cutoff = now.addingTimeInterval(-36 * 3600)
        var events: [AIUsageEvent] = []

        // 1. Claude Code (~/.claude/projects/**/*.jsonl)
        let claudeRoot = homeDirectory.appendingPathComponent(".claude/projects", isDirectory: true)
        for file in recentFiles(under: claudeRoot, suffix: ".jsonl", modifiedAfter: cutoff, limit: 80) {
            if let text = try? String(contentsOf: file, encoding: .utf8) {
                events.append(contentsOf: AIUsageLogParser.parseClaudeJSONL(text))
            }
        }

        // 2. Codex (~/.codex/sessions/**/*.jsonl)
        let codexRoot = homeDirectory.appendingPathComponent(".codex/sessions", isDirectory: true)
        for file in recentFiles(under: codexRoot, suffix: ".jsonl", modifiedAfter: cutoff, limit: 40) {
            if let text = try? String(contentsOf: file, encoding: .utf8) {
                events.append(contentsOf: AIUsageLogParser.parseCodexJSONL(text))
            }
        }

        // 3. Orca / Antigravity transcripts
        let orcaRoot = homeDirectory.appendingPathComponent("Library/Application Support/orca/agy-sessions", isDirectory: true)
        for file in recentFiles(under: orcaRoot, exactFileName: "transcript.jsonl", modifiedAfter: cutoff, limit: 40) {
            if let text = try? String(contentsOf: file, encoding: .utf8) {
                events.append(contentsOf: AIUsageLogParser.parseOrcaTranscriptJSONL(text))
            }
        }
        let antigravityRoot = homeDirectory.appendingPathComponent(".gemini/antigravity/brain", isDirectory: true)
        for file in recentFiles(under: antigravityRoot, exactFileName: "transcript.jsonl", modifiedAfter: cutoff, limit: 20) {
            if let text = try? String(contentsOf: file, encoding: .utf8) {
                events.append(contentsOf: AIUsageLogParser.parseOrcaTranscriptJSONL(text))
            }
        }

        // 4. Gemini CLI (~/.gemini/tmp or chats JSON)
        for sub in [".gemini/tmp", ".gemini/chats"] {
            let geminiRoot = homeDirectory.appendingPathComponent(sub, isDirectory: true)
            for file in recentFiles(under: geminiRoot, suffix: ".json", modifiedAfter: cutoff, limit: 30) {
                if let data = try? Data(contentsOf: file) {
                    events.append(contentsOf: AIUsageLogParser.parseGeminiSessionJSON(data))
                }
            }
        }

        return AIUsageLogParser.aggregate(events: events, now: now, fiveHourBudget: fiveHourBudget)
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
