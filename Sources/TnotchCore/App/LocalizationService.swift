import Foundation

public enum TnotchLanguage: String, CaseIterable, Codable, Identifiable, Sendable {
    case system = "system"
    case english = "en"
    case chineseSimplified = "zh-Hans"
    case french = "fr"
    case german = "de"
    case japanese = "ja"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return "System Default"
        case .english: return "English"
        case .chineseSimplified: return "简体中文"
        case .french: return "Français"
        case .german: return "Deutsch"
        case .japanese: return "日本語"
        }
    }

    public var resolvedCode: String {
        guard self == .system else { return rawValue }
        let preferred = Locale.preferredLanguages.first ?? "en"
        if preferred.hasPrefix("zh") { return "zh-Hans" }
        if preferred.hasPrefix("fr") { return "fr" }
        if preferred.hasPrefix("de") { return "de" }
        if preferred.hasPrefix("ja") { return "ja" }
        return "en"
    }
}

public enum L10n {
    public static func string(_ key: String, language: TnotchLanguage) -> String {
        let code = language.resolvedCode
        return table[code]?[key] ?? table["en"]?[key] ?? key
    }

    private static let table: [String: [String: String]] = [
        "en": [
            "tab.overview": "Home",
            "tab.system": "System",
            "tab.aiUsage": "AI",
            "tab.shelf": "Shelf",
            "tab.media": "Media",
            "tab.calendar": "Cal",
            "tab.clipboard": "Clip",
            "tab.terminal": "Term",
            "tab.timer": "Timer",
            "tab.tools": "Tools",
            "settings.general": "General",
            "settings.appearance": "Appearance",
            "settings.modules": "Modules",
            "settings.shortcuts": "Shortcuts",
            "settings.integrations": "Integrations",
            "settings.about": "About"
        ],
        "zh-Hans": [
            "tab.overview": "主页",
            "tab.system": "系统",
            "tab.aiUsage": "AI",
            "tab.shelf": "暂存",
            "tab.media": "媒体",
            "tab.calendar": "日历",
            "tab.clipboard": "剪贴",
            "tab.terminal": "终端",
            "tab.timer": "计时",
            "tab.tools": "工具",
            "settings.general": "通用",
            "settings.appearance": "外观",
            "settings.modules": "模块",
            "settings.shortcuts": "快捷键",
            "settings.integrations": "集成",
            "settings.about": "关于"
        ],
        "fr": [
            "tab.overview": "Accueil",
            "tab.system": "Système",
            "tab.aiUsage": "IA",
            "tab.shelf": "Dépôt",
            "tab.media": "Média",
            "tab.calendar": "Cal",
            "tab.clipboard": "Presse",
            "tab.terminal": "Term",
            "tab.timer": "Minuteur",
            "tab.tools": "Outils",
            "settings.general": "Général",
            "settings.appearance": "Apparence",
            "settings.modules": "Modules",
            "settings.shortcuts": "Raccourcis",
            "settings.integrations": "Intégrations",
            "settings.about": "À propos"
        ],
        "de": [
            "tab.overview": "Start",
            "tab.system": "System",
            "tab.aiUsage": "KI",
            "tab.shelf": "Ablage",
            "tab.media": "Medien",
            "tab.calendar": "Kalender",
            "tab.clipboard": "Clip",
            "tab.terminal": "Term",
            "tab.timer": "Timer",
            "tab.tools": "Tools",
            "settings.general": "Allgemein",
            "settings.appearance": "Erscheinungsbild",
            "settings.modules": "Module",
            "settings.shortcuts": "Kurzbefehle",
            "settings.integrations": "Integrationen",
            "settings.about": "Über"
        ],
        "ja": [
            "tab.overview": "ホーム",
            "tab.system": "システム",
            "tab.aiUsage": "AI",
            "tab.shelf": "シェルフ",
            "tab.media": "メディア",
            "tab.calendar": "暦",
            "tab.clipboard": "履歴",
            "tab.terminal": "端末",
            "tab.timer": "タイマー",
            "tab.tools": "ツール",
            "settings.general": "一般",
            "settings.appearance": "外観",
            "settings.modules": "モジュール",
            "settings.shortcuts": "ショートカット",
            "settings.integrations": "連携",
            "settings.about": "情報"
        ]
    ]
}
