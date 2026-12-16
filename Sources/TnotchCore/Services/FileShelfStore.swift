import AppKit
import Foundation

public struct ShelfFileItem: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let path: String
    public let name: String
    public let fileSizeBytes: Int64
    public let isDirectory: Bool
    public let addedAt: Date

    public var url: URL {
        URL(fileURLWithPath: path)
    }

    public init(
        id: UUID = UUID(),
        path: String,
        name: String,
        fileSizeBytes: Int64,
        isDirectory: Bool,
        addedAt: Date = Date()
    ) {
        self.id = id
        self.path = path
        self.name = name
        self.fileSizeBytes = fileSizeBytes
        self.isDirectory = isDirectory
        self.addedAt = addedAt
    }
}

@MainActor
public final class FileShelfStore: ObservableObject {
    @Published public private(set) var items: [ShelfFileItem] = []
    @Published public var selectedIDs: Set<UUID> = []
    @Published public private(set) var conversionNote: String?

    private let storageURL: URL?

    public init(storageURL: URL? = nil, loadExisting: Bool = true) {
        self.storageURL = storageURL ?? (loadExisting ? FileShelfStore.defaultStorageURL() : nil)
        if loadExisting {
            load()
        }
    }

    nonisolated public static func defaultStorageURL() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("Tnotch", isDirectory: true)
            .appendingPathComponent("shelf.json")
    }

    public static func demo() -> FileShelfStore {
        let store = FileShelfStore(storageURL: nil, loadExisting: false)
        store.items = [
            ShelfFileItem(path: "/Users/demo/Desktop/Q4-Architecture.pdf", name: "Q4-Architecture.pdf", fileSizeBytes: 4_820_100, isDirectory: false),
            ShelfFileItem(path: "/Users/demo/Downloads/Tnotch-Hero.png", name: "Tnotch-Hero.png", fileSizeBytes: 1_940_220, isDirectory: false),
            ShelfFileItem(path: "/Users/demo/Projects/Assets", name: "Assets", fileSizeBytes: 0, isDirectory: true),
            ShelfFileItem(path: "/Users/demo/Notes/release-notes.md", name: "release-notes.md", fileSizeBytes: 18_420, isDirectory: false)
        ]
        return store
    }

    @discardableResult
    public func addFiles(_ urls: [URL]) -> Int {
        var addedCount = 0
        for rawURL in urls {
            let standardized = rawURL.standardizedFileURL
            let path = standardized.path
            guard !path.isEmpty else { continue }
            if items.contains(where: { $0.path == path }) {
                continue
            }

            let values = try? standardized.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey, .localizedNameKey])
            let isDir = values?.isDirectory ?? false
            let size = Int64(values?.fileSize ?? 0)
            let name = standardized.lastPathComponent.isEmpty ? (values?.localizedName ?? path) : standardized.lastPathComponent

            let item = ShelfFileItem(
                path: path,
                name: name,
                fileSizeBytes: size,
                isDirectory: isDir
            )
            items.insert(item, at: 0)
            addedCount += 1
        }
        if addedCount > 0 {
            save()
        }
        return addedCount
    }

    public func remove(_ item: ShelfFileItem) {
        items.removeAll { $0.id == item.id }
        selectedIDs.remove(item.id)
        save()
    }

    public func removeSelected() {
        guard !selectedIDs.isEmpty else { return }
        items.removeAll { selectedIDs.contains($0.id) }
        selectedIDs.removeAll()
        save()
    }

    public func clear() {
        items.removeAll()
        selectedIDs.removeAll()
        save()
    }

    public func toggleSelection(_ item: ShelfFileItem, additive: Bool) {
        if additive {
            if selectedIDs.contains(item.id) {
                selectedIDs.remove(item.id)
            } else {
                selectedIDs.insert(item.id)
            }
        } else {
            selectedIDs = [item.id]
        }
    }

    public func setSelection(_ ids: Set<UUID>, additive: Bool) {
        if additive {
            selectedIDs.formUnion(ids)
        } else {
            selectedIDs = ids
        }
    }

    public func clearSelection() {
        selectedIDs.removeAll()
    }

    public func convert(_ item: ShelfFileItem, to target: FileConversionTarget) {
        conversionNote = "Converting \(item.name) to \(target.rawValue)…"
        let source = item.url
        Task {
            do {
                let converted = try await FileConverterService.convert(sourceURL: source, to: target)
                await MainActor.run {
                    self.addFiles([converted])
                    self.conversionNote = "Created \(converted.lastPathComponent)"
                }
            } catch {
                await MainActor.run {
                    self.conversionNote = error.localizedDescription
                }
            }
        }
    }

    public func revealInFinder(_ item: ShelfFileItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    public func copyPath(_ item: ShelfFileItem) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(item.path, forType: .string)
    }

    public func copyAllPaths() {
        guard !items.isEmpty else { return }
        let joined = items.map(\.path).joined(separator: "\n")
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(joined, forType: .string)
    }

    public func shareViaAirDrop(_ urls: [URL], from view: NSView? = nil) {
        let validURLs = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !validURLs.isEmpty,
              let service = NSSharingService(named: .sendViaAirDrop) else {
            return
        }
        if service.canPerform(withItems: validURLs) {
            service.perform(withItems: validURLs)
        }
    }

    private func load() {
        guard let storageURL,
              FileManager.default.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL),
              let decoded = try? JSONDecoder().decode([ShelfFileItem].self, from: data) else {
            return
        }
        items = decoded.filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    private func save() {
        guard let storageURL else { return }
        let folder = storageURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: storageURL, options: .atomic)
        }
    }
}
