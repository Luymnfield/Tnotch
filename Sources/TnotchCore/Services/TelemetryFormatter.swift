import Foundation

public enum TelemetryFormatter {
    public static func formatPercent(_ value: Double) -> String {
        let clamped = max(0, min(100, value))
        return "\(Int(clamped.rounded()))%"
    }

    public static func formatBytesPerSecond(_ bytesPerSecond: Double) -> String {
        let safe = max(0, bytesPerSecond)
        if safe < 1024 {
            return "\(Int(safe.rounded())) B/s"
        } else if safe < 1024 * 1024 {
            return String(format: "%.0f KB/s", safe / 1024.0)
        } else if safe < 1024 * 1024 * 1024 {
            return String(format: "%.1f MB/s", safe / (1024.0 * 1024.0))
        } else {
            return String(format: "%.2f GB/s", safe / (1024.0 * 1024.0 * 1024.0))
        }
    }

    public static func formatCompactSpeed(_ bytesPerSecond: Double) -> String {
        let safe = max(0, bytesPerSecond)
        if safe < 1024 {
            return "0K"
        } else if safe < 1024 * 1024 {
            return String(format: "%.0fK", safe / 1024.0)
        } else if safe < 1024 * 1024 * 1024 {
            return String(format: "%.1fM", safe / (1024.0 * 1024.0))
        } else {
            return String(format: "%.1fG", safe / (1024.0 * 1024.0 * 1024.0))
        }
    }

    public static func formatGigabytes(_ bytes: UInt64) -> String {
        let gb = Double(bytes) / 1_000_000_000.0
        if gb >= 1000 {
            return String(format: "%.2f TB", gb / 1000.0)
        } else if gb >= 100 {
            return String(format: "%.0f GB", gb)
        } else {
            return String(format: "%.1f GB", gb)
        }
    }

    public static func formatMemoryGiB(_ bytes: UInt64) -> String {
        let gib = Double(bytes) / (1024.0 * 1024.0 * 1024.0)
        return String(format: "%.1f GB", gib)
    }

    public static func formatByteSize(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useBytes, .useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: max(0, bytes))
    }

    public static func formatTokenCount(_ count: Int) -> String {
        let safe = max(0, count)
        if safe >= 1_000_000_000 {
            return String(format: "%.2fB", Double(safe) / 1_000_000_000.0)
        } else if safe >= 1_000_000 {
            return String(format: "%.2fM", Double(safe) / 1_000_000.0)
        } else if safe >= 1_000 {
            return String(format: "%.1fK", Double(safe) / 1_000.0)
        } else {
            return "\(safe)"
        }
    }

    public static func formatCountdown(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%dh %02dm", hours, minutes)
        } else if minutes > 0 {
            return String(format: "%02d:%02d", minutes, secs)
        } else {
            return String(format: "00:%02d", secs)
        }
    }

    public static func formatWatts(_ watts: Double) -> String {
        if watts < 0.1 {
            return "0W"
        } else if watts >= 10 {
            return String(format: "%.0fW", watts)
        } else {
            return String(format: "%.1fW", watts)
        }
    }
}
