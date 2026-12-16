import Foundation

public enum CloudAIQuotaProvider: String, CaseIterable, Codable, Identifiable, Sendable {
    case githubCopilot = "GitHub Copilot"
    case openRouter = "OpenRouter"
    case deepSeek = "DeepSeek"
    case newAPI = "New API"

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .githubCopilot: return "chevron.left.forwardslash.chevron.right"
        case .openRouter: return "arrow.triangle.branch"
        case .deepSeek: return "sparkle.magnifyingglass"
        case .newAPI: return "server.rack"
        }
    }
}

public struct NewAPIAccountConfig: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var label: String
    public var baseURL: String
    public var userId: String

    public init(id: UUID = UUID(), label: String = "Primary", baseURL: String = "", userId: String = "1") {
        self.id = id
        self.label = label
        self.baseURL = baseURL
        self.userId = userId
    }

    public var keychainAccount: String {
        "tnotch.newapi.\(id.uuidString)"
    }
}

public struct CloudAIQuotaCard: Identifiable, Equatable, Sendable {
    public let id: String
    public let provider: CloudAIQuotaProvider
    public let title: String
    public let primaryMetric: String
    public let secondaryMetric: String
    public let usageRatio: Double?
    public let isLowBalance: Bool
    public let planBadge: String?

    public init(
        id: String,
        provider: CloudAIQuotaProvider,
        title: String,
        primaryMetric: String,
        secondaryMetric: String,
        usageRatio: Double? = nil,
        isLowBalance: Bool = false,
        planBadge: String? = nil
    ) {
        self.id = id
        self.provider = provider
        self.title = title
        self.primaryMetric = primaryMetric
        self.secondaryMetric = secondaryMetric
        self.usageRatio = usageRatio
        self.isLowBalance = isLowBalance
        self.planBadge = planBadge
    }
}

public enum AIUsageCostEstimator {
    /// Estimates API-equivalent USD cost including cache read discounts (10% of input rate).
    public static func estimateUSD(inputTokens: Int, outputTokens: Int, cachedTokens: Int, model: String?) -> Double {
        let m = (model ?? "").lowercased()
        let (inRatePerM, outRatePerM, cacheRatePerM): (Double, Double, Double) = {
            if m.contains("opus") { return (15.0, 75.0, 1.50) }
            if m.contains("haiku") || m.contains("flash") || m.contains("mini") { return (0.40, 1.60, 0.04) }
            if m.contains("sonnet") || m.contains("pro") || m.contains("gpt") || m.contains("codex") { return (3.0, 15.0, 0.30) }
            return (2.5, 10.0, 0.25)
        }()
        let inCost = Double(max(0, inputTokens)) / 1_000_000.0 * inRatePerM
        let outCost = Double(max(0, outputTokens)) / 1_000_000.0 * outRatePerM
        let cacheCost = Double(max(0, cachedTokens)) / 1_000_000.0 * cacheRatePerM
        return inCost + outCost + cacheCost
    }
}

@MainActor
public final class CloudAIQuotaService: ObservableObject {
    @Published public private(set) var cards: [CloudAIQuotaCard] = []
    @Published public private(set) var claudePlanBadge: String?
    @Published public private(set) var isRefreshing = false

    public static let copilotKeyAccount = "tnotch.cloud.copilot"
    public static let openRouterKeyAccount = "tnotch.cloud.openrouter"
    public static let deepSeekKeyAccount = "tnotch.cloud.deepseek"

    private let isDemo: Bool

    public init(isDemo: Bool = false) {
        self.isDemo = isDemo
        if !isDemo {
            self.claudePlanBadge = Self.detectClaudeSubscriptionPlan()
        }
    }

    public static func demo() -> CloudAIQuotaService {
        let svc = CloudAIQuotaService(isDemo: true)
        svc.claudePlanBadge = "Max"
        svc.cards = [
            CloudAIQuotaCard(
                id: "copilot",
                provider: .githubCopilot,
                title: "GitHub Copilot",
                primaryMetric: "82% left",
                secondaryMetric: "Premium 246 / 300 · Resets Jan 1",
                usageRatio: 0.18,
                planBadge: "Pro"
            ),
            CloudAIQuotaCard(
                id: "openrouter",
                provider: .openRouter,
                title: "OpenRouter",
                primaryMetric: "$1.42 today",
                secondaryMetric: "Week $8.65 · $31.35 credit left",
                usageRatio: 0.22
            ),
            CloudAIQuotaCard(
                id: "deepseek",
                provider: .deepSeek,
                title: "DeepSeek",
                primaryMetric: "$14.80 · ¥42.0",
                secondaryMetric: "Prepaid balance",
                isLowBalance: false
            )
        ]
        return svc
    }

    public func refresh(
        enableCopilot: Bool,
        copilotHost: String,
        enableOpenRouter: Bool,
        enableDeepSeek: Bool,
        newAPIAccounts: [NewAPIAccountConfig]
    ) {
        guard !isDemo else { return }
        isRefreshing = true
        claudePlanBadge = Self.detectClaudeSubscriptionPlan()

        Task.detached(priority: .utility) {
            var next: [CloudAIQuotaCard] = []

            if enableCopilot, let token = AIKeychainStore.load(account: Self.copilotKeyAccount), !token.isEmpty {
                if let card = await Self.fetchCopilotCard(token: token, host: copilotHost) {
                    next.append(card)
                }
            }
            if enableOpenRouter, let key = AIKeychainStore.load(account: Self.openRouterKeyAccount), !key.isEmpty {
                if let card = await Self.fetchOpenRouterCard(apiKey: key) {
                    next.append(card)
                }
            }
            if enableDeepSeek, let key = AIKeychainStore.load(account: Self.deepSeekKeyAccount), !key.isEmpty {
                if let card = await Self.fetchDeepSeekCard(apiKey: key) {
                    next.append(card)
                }
            }
            for acc in newAPIAccounts where !acc.baseURL.isEmpty {
                if let token = AIKeychainStore.load(account: acc.keychainAccount), !token.isEmpty {
                    if let card = await Self.fetchNewAPICard(account: acc, token: token) {
                        next.append(card)
                    }
                }
            }

            let finalized = next
            await MainActor.run {
                self.cards = finalized
                self.isRefreshing = false
            }
        }
    }

    nonisolated public static func detectClaudeSubscriptionPlan(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> String? {
        let credURL = home.appendingPathComponent(".claude/.credentials.json")
        if let data = try? Data(contentsOf: credURL),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let oauth = obj["claudeAiOauth"] as? [String: Any],
           let sub = oauth["subscriptionType"] as? String, !sub.isEmpty {
            return sub.capitalized
        }
        return nil
    }

    nonisolated private static func fetchCopilotCard(token: String, host: String) async -> CloudAIQuotaCard? {
        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        let apiBase = (trimmedHost.isEmpty || trimmedHost == "github.com")
            ? "https://api.github.com"
            : "https://\(trimmedHost)/api/v3"
        guard let url = URL(string: "\(apiBase)/copilot_internal/user") else { return nil }

        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let plan = (json["copilot_plan"] as? String)?.capitalized
        let resetDate = json["quota_reset_date"] as? String ?? ""
        if let snapshots = json["quota_snapshots"] as? [String: Any],
           let prem = snapshots["premium_interactions"] as? [String: Any] {
            let pctRemaining = (prem["percent_remaining"] as? Double) ?? 100
            let remaining = (prem["remaining"] as? Int) ?? 0
            let entitlement = (prem["entitlement"] as? Int) ?? 0
            return CloudAIQuotaCard(
                id: "copilot",
                provider: .githubCopilot,
                title: "GitHub Copilot",
                primaryMetric: "\(Int(pctRemaining.rounded()))% left",
                secondaryMetric: "Premium \(remaining)/\(entitlement) · Reset \(resetDate.prefix(10))",
                usageRatio: max(0, min(1, 1.0 - pctRemaining / 100.0)),
                isLowBalance: pctRemaining < 15,
                planBadge: plan
            )
        }
        return CloudAIQuotaCard(
            id: "copilot",
            provider: .githubCopilot,
            title: "GitHub Copilot",
            primaryMetric: plan ?? "Active",
            secondaryMetric: resetDate.isEmpty ? "Connected" : "Reset \(resetDate.prefix(10))",
            planBadge: plan
        )
    }

    nonisolated private static func fetchOpenRouterCard(apiKey: String) async -> CloudAIQuotaCard? {
        guard let url = URL(string: "https://openrouter.ai/api/v1/auth/key") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let d = json["data"] as? [String: Any] else {
            return nil
        }

        let daily = d["usage_daily"] as? Double ?? 0
        let weekly = d["usage_weekly"] as? Double ?? 0
        let usage = d["usage"] as? Double ?? 0
        let limit = d["limit"] as? Double
        let ratio = limit.flatMap { $0 > 0 ? min(1, usage / $0) : nil }
        let remStr = limit.map { String(format: " · $%.2f left", max(0, $0 - usage)) } ?? ""
        return CloudAIQuotaCard(
            id: "openrouter",
            provider: .openRouter,
            title: "OpenRouter",
            primaryMetric: String(format: "$%.2f today", daily),
            secondaryMetric: String(format: "Week $%.2f%@", weekly, remStr),
            usageRatio: ratio,
            isLowBalance: limit.map { ($0 - usage) < 2.0 } ?? false
        )
    }

    nonisolated private static func fetchDeepSeekCard(apiKey: String) async -> CloudAIQuotaCard? {
        guard let url = URL(string: "https://api.deepseek.com/user/balance") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let infos = json["balance_infos"] as? [[String: Any]] else {
            return nil
        }

        var parts: [String] = []
        var low = false
        for info in infos {
            let cur = (info["currency"] as? String) ?? "USD"
            let raw = (info["total_balance"] as? String) ?? "0"
            let val = Double(raw) ?? 0
            if val < 2.0 { low = true }
            let sym = cur == "CNY" ? "¥" : "$"
            parts.append(String(format: "%@%.2f", sym, val))
        }
        return CloudAIQuotaCard(
            id: "deepseek",
            provider: .deepSeek,
            title: "DeepSeek",
            primaryMetric: parts.isEmpty ? "$0.00" : parts.joined(separator: " · "),
            secondaryMetric: low ? "Low prepaid balance" : "Prepaid balance",
            isLowBalance: low
        )
    }

    nonisolated private static func fetchNewAPICard(account: NewAPIAccountConfig, token: String) async -> CloudAIQuotaCard? {
        let base = account.baseURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(base)/api/user/self") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue(account.userId, forHTTPHeaderField: "New-Api-User")

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let user = json["data"] as? [String: Any] else {
            return nil
        }

        let quota = Double(user["quota"] as? Int ?? 0) / 500_000.0
        let used = Double(user["used_quota"] as? Int ?? 0) / 500_000.0
        let reqCount = user["request_count"] as? Int ?? 0
        let total = max(0.01, quota + used)
        return CloudAIQuotaCard(
            id: "newapi-\(account.id.uuidString)",
            provider: .newAPI,
            title: account.label.isEmpty ? "New API" : account.label,
            primaryMetric: String(format: "$%.2f left", quota),
            secondaryMetric: String(format: "Used $%.2f · %d reqs", used, reqCount),
            usageRatio: min(1.0, used / total),
            isLowBalance: quota < 1.0
        )
    }
}
