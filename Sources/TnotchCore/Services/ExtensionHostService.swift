import Foundation

public struct ExtensionWidgetPayload: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let symbolName: String
    public let badgeText: String?
    public let contentLines: [String]
    public let actionURL: String?
    public let updatedAt: Date

    public init(
        id: String,
        title: String,
        subtitle: String = "",
        symbolName: String = "puzzlepiece.extension.fill",
        badgeText: String? = nil,
        contentLines: [String] = [],
        actionURL: String? = nil,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.symbolName = symbolName
        self.badgeText = badgeText
        self.contentLines = contentLines
        self.actionURL = actionURL
        self.updatedAt = updatedAt
    }
}

/// Hosts JSON/RPC-registered extension cards & manifests (`~/Library/Application Support/Tnotch/extensions/*.json`).
@MainActor
public final class ExtensionHostService: ObservableObject {
    @Published public private(set) var extensions: [ExtensionWidgetPayload] = []

    private let extensionsDirectory: URL
    private let isDemo: Bool

    public init(extensionsDirectory: URL? = nil, isDemo: Bool = false) {
        self.isDemo = isDemo
        if let extensionsDirectory {
            self.extensionsDirectory = extensionsDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
            self.extensionsDirectory = appSupport.appendingPathComponent("Tnotch/extensions", isDirectory: true)
        }
        if !isDemo {
            reloadDiskManifests()
        }
    }

    public static func demo() -> ExtensionHostService {
        let svc = ExtensionHostService(isDemo: true)
        svc.extensions = [
            ExtensionWidgetPayload(
                id: "ci-runner",
                title: "Build Watcher",
                subtitle: "Local RPC Extension",
                symbolName: "hammer.fill",
                badgeText: "Passing",
                contentLines: ["main · 19/19 tests passed", "Last build: 12.0s"]
            )
        ]
        return svc
    }

    public func upsert(_ payload: ExtensionWidgetPayload) {
        extensions.removeAll { $0.id == payload.id }
        extensions.insert(payload, at: 0)
    }

    public func remove(id: String) {
        extensions.removeAll { $0.id == id }
    }

    public func reloadDiskManifests() {
        let fm = FileManager.default
        guard fm.fileExists(atPath: extensionsDirectory.path),
              let files = try? fm.contentsOfDirectory(at: extensionsDirectory, includingPropertiesForKeys: nil) else {
            return
        }
        for url in files where url.pathExtension.lowercased() == "json" {
            if let data = try? Data(contentsOf: url),
               let item = try? JSONDecoder().decode(ExtensionWidgetPayload.self, from: data) {
                upsert(item)
            }
        }
    }
}
