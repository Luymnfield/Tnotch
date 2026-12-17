import Foundation

public enum UpdateCheckStatus: Equatable, Sendable {
    case idle
    case checking
    case upToDate(current: String)
    case updateAvailable(latest: String, url: URL?)
    case failed(String)
}

@MainActor
public final class UpdateService: ObservableObject {
    @Published public private(set) var status: UpdateCheckStatus = .idle

    public let currentVersion: String

    public init(currentVersion: String = "1.3.1") {
        self.currentVersion = currentVersion
    }

    public func checkForUpdates(repo: String = "Luymnfield/Tnotch") {
        status = .checking
        let current = currentVersion

        Task.detached(priority: .utility) {
            guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else {
                await MainActor.run { self.status = .upToDate(current: current) }
                return
            }
            var req = URLRequest(url: url)
            req.timeoutInterval = 5
            req.setValue("Tnotch/\(current)", forHTTPHeaderField: "User-Agent")

            guard let (data, resp) = try? await URLSession.shared.data(for: req),
                  let http = resp as? HTTPURLResponse else {
                await MainActor.run { self.status = .failed("Unable to reach update server") }
                return
            }

            if http.statusCode == 404 {
                await MainActor.run { self.status = .upToDate(current: current) }
                return
            }

            guard http.statusCode == 200,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = json["tag_name"] as? String else {
                await MainActor.run { self.status = .upToDate(current: current) }
                return
            }

            let cleanedTag = tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
            let htmlURL = (json["html_url"] as? String).flatMap(URL.init(string:))
            let isNewer = Self.compareVersions(cleanedTag, isGreaterThan: current)

            await MainActor.run {
                if isNewer {
                    self.status = .updateAvailable(latest: cleanedTag, url: htmlURL)
                } else {
                    self.status = .upToDate(current: current)
                }
            }
        }
    }

    nonisolated public static func compareVersions(_ lhs: String, isGreaterThan rhs: String) -> Bool {
        let a = lhs.split(separator: ".").compactMap { Int($0) }
        let b = rhs.split(separator: ".").compactMap { Int($0) }
        let count = max(a.count, b.count)
        for i in 0..<count {
            let av = i < a.count ? a[i] : 0
            let bv = i < b.count ? b[i] : 0
            if av != bv { return av > bv }
        }
        return false
    }
}
