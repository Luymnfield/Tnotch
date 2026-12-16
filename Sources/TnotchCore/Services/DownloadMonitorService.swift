import Foundation

public struct ActiveDownloadItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let fileName: String
    public let browserLabel: String
    public let bytesDownloaded: UInt64
    public let bytesPerSecond: Double

    public init(
        id: String,
        fileName: String,
        browserLabel: String,
        bytesDownloaded: UInt64,
        bytesPerSecond: Double
    ) {
        self.id = id
        self.fileName = fileName
        self.browserLabel = browserLabel
        self.bytesDownloaded = bytesDownloaded
        self.bytesPerSecond = bytesPerSecond
    }
}

/// Watches browser in-progress download artifacts in `~/Downloads` (Safari, Chrome, Firefox, Opera, FDM).
@MainActor
public final class DownloadMonitorService: ObservableObject {
    @Published public private(set) var activeDownloads: [ActiveDownloadItem] = []
    @Published public private(set) var totalBytesPerSecond: Double = 0

    private let downloadsDirectory: URL
    private var previousSizes: [String: (bytes: UInt64, date: Date)] = [:]
    private var timer: Timer?
    private let isDemo: Bool

    public init(downloadsDirectory: URL? = nil, isDemo: Bool = false) {
        self.downloadsDirectory = downloadsDirectory
            ?? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads")
        self.isDemo = isDemo
    }

    public static func demo() -> DownloadMonitorService {
        DownloadMonitorService(isDemo: true)
    }

    public func start(interval: TimeInterval = 2.0) {
        guard !isDemo else { return }
        stop()
        scan()
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.scan()
            }
        }
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    public func scan() {
        guard !isDemo else { return }
        let items = Self.scanDirectory(downloadsDirectory, previousSizes: &previousSizes, now: Date())
        activeDownloads = items
        totalBytesPerSecond = items.reduce(0) { $0 + $1.bytesPerSecond }
    }

    nonisolated public static func scanDirectory(
        _ directory: URL,
        previousSizes: inout [String: (bytes: UInt64, date: Date)],
        now: Date
    ) -> [ActiveDownloadItem] {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.fileSizeKey, .totalFileSizeKey, .isDirectoryKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var found: [ActiveDownloadItem] = []
        var nextSizes: [String: (bytes: UInt64, date: Date)] = [:]

        for url in entries {
            guard let browser = browserLabel(forDownloadURL: url) else { continue }
            let vals = try? url.resourceValues(forKeys: [.fileSizeKey, .totalFileSizeKey, .contentModificationDateKey])
            if let mod = vals?.contentModificationDate, now.timeIntervalSince(mod) > 1800 {
                continue
            }

            let size = directoryOrFileSize(url: url, resourceValues: vals)
            let key = url.path
            var rate: Double = 0
            if let prev = previousSizes[key] {
                let dt = max(0.25, now.timeIntervalSince(prev.date))
                if size >= prev.bytes {
                    rate = Double(size - prev.bytes) / dt
                }
            }
            nextSizes[key] = (size, now)

            let cleanName = strippedDownloadName(url.lastPathComponent)
            found.append(
                ActiveDownloadItem(
                    id: key,
                    fileName: cleanName,
                    browserLabel: browser,
                    bytesDownloaded: size,
                    bytesPerSecond: rate
                )
            )
        }

        previousSizes = nextSizes
        return found.sorted { $0.bytesPerSecond > $1.bytesPerSecond }
    }

    nonisolated public static func browserLabel(forDownloadURL url: URL) -> String? {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "download": return "Safari"
        case "crdownload": return "Chrome"
        case "part": return "Firefox"
        case "opdownload": return "Opera"
        case "fdmdownload": return "FDM"
        default: return nil
        }
    }

    nonisolated public static func strippedDownloadName(_ raw: String) -> String {
        for suffix in [".download", ".crdownload", ".part", ".opdownload", ".fdmdownload"] {
            if raw.lowercased().hasSuffix(suffix) {
                return String(raw.dropLast(suffix.count))
            }
        }
        return raw
    }

    nonisolated private static func directoryOrFileSize(url: URL, resourceValues: URLResourceValues?) -> UInt64 {
        if let total = resourceValues?.totalFileSize, total > 0 {
            return UInt64(total)
        }
        if let file = resourceValues?.fileSize, file > 0 {
            return UInt64(file)
        }
        guard let sub = try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.fileSizeKey]) else {
            return 0
        }
        var sum: UInt64 = 0
        for child in sub {
            if let sz = try? child.resourceValues(forKeys: [.fileSizeKey]).fileSize, sz > 0 {
                sum += UInt64(sz)
            }
        }
        return sum
    }
}
