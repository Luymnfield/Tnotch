import Foundation

public struct WeatherSnapshot: Equatable, Sendable {
    public let cityName: String
    public let currentTempC: Double
    public let minTempC: Double
    public let maxTempC: Double
    public let weatherCode: Int
    public let updatedAt: Date

    public var rangeProgress: Double {
        let span = max(1.0, maxTempC - minTempC)
        return max(0, min(1, (currentTempC - minTempC) / span))
    }

    public func formattedTemp(_ celsius: Double, useFahrenheit: Bool) -> String {
        let v = useFahrenheit ? (celsius * 9.0 / 5.0 + 32.0) : celsius
        return "\(Int(v.rounded()))°"
    }

    public var symbolName: String {
        switch weatherCode {
        case 0: return "sun.max.fill"
        case 1, 2: return "cloud.sun.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...67, 80...82: return "cloud.rain.fill"
        case 71...77, 85, 86: return "snowflake"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.sun.fill"
        }
    }

    public var conditionLabel: String {
        switch weatherCode {
        case 0: return "Clear"
        case 1, 2: return "Partly Cloudy"
        case 3: return "Overcast"
        case 45, 48: return "Fog"
        case 51...67, 80...82: return "Rain"
        case 71...77, 85, 86: return "Snow"
        case 95...99: return "Storm"
        default: return "Fair"
        }
    }

    public static func sample() -> WeatherSnapshot {
        WeatherSnapshot(
            cityName: "Cupertino",
            currentTempC: 16,
            minTempC: 10,
            maxTempC: 21,
            weatherCode: 1,
            updatedAt: Date()
        )
    }
}

@MainActor
public final class WeatherService: ObservableObject {
    @Published public private(set) var snapshot: WeatherSnapshot?
    @Published public private(set) var isLoading = false

    private var timer: Timer?
    private var city: String = "Cupertino"
    private let isDemo: Bool

    public init(isDemo: Bool = false) {
        self.isDemo = isDemo
    }

    public static func demo() -> WeatherService {
        let svc = WeatherService(isDemo: true)
        svc.snapshot = .sample()
        return svc
    }

    public func start(city: String) {
        guard !isDemo else { return }
        self.city = city.trimmingCharacters(in: .whitespacesAndNewlines)
        stop()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    public func updateCity(_ newCity: String) {
        let cleaned = newCity.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, cleaned != city || snapshot == nil else { return }
        city = cleaned
        refresh()
    }

    public func refresh() {
        guard !isDemo, !isLoading else { return }
        let targetCity = city.isEmpty ? "Cupertino" : city
        isLoading = true

        Task.detached(priority: .utility) {
            let result = await Self.fetchWeather(for: targetCity)
            await MainActor.run {
                if let result {
                    self.snapshot = result
                }
                self.isLoading = false
            }
        }
    }

    nonisolated private static func fetchWeather(for city: String) async -> WeatherSnapshot? {
        var geoComps = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")
        geoComps?.queryItems = [
            URLQueryItem(name: "name", value: city),
            URLQueryItem(name: "count", value: "1")
        ]
        guard let geoURL = geoComps?.url else { return nil }

        var geoReq = URLRequest(url: geoURL)
        geoReq.timeoutInterval = 6

        guard let (gData, _) = try? await URLSession.shared.data(for: geoReq),
              let gObj = try? JSONSerialization.jsonObject(with: gData) as? [String: Any],
              let results = gObj["results"] as? [[String: Any]],
              let first = results.first,
              let lat = first["latitude"] as? Double,
              let lon = first["longitude"] as? Double else {
            return nil
        }

        let resolvedName = (first["name"] as? String) ?? city
        var wxComps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        wxComps?.queryItems = [
            URLQueryItem(name: "latitude", value: "\(lat)"),
            URLQueryItem(name: "longitude", value: "\(lon)"),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "1")
        ]
        guard let wxURL = wxComps?.url else { return nil }

        var wxReq = URLRequest(url: wxURL)
        wxReq.timeoutInterval = 6

        guard let (wData, _) = try? await URLSession.shared.data(for: wxReq),
              let wObj = try? JSONSerialization.jsonObject(with: wData) as? [String: Any],
              let current = wObj["current"] as? [String: Any],
              let temp = current["temperature_2m"] as? Double,
              let daily = wObj["daily"] as? [String: Any],
              let mins = daily["temperature_2m_min"] as? [Double],
              let maxs = daily["temperature_2m_max"] as? [Double] else {
            return nil
        }

        let code = (current["weather_code"] as? Int) ?? 1
        return WeatherSnapshot(
            cityName: resolvedName,
            currentTempC: temp,
            minTempC: mins.first ?? temp - 4,
            maxTempC: maxs.first ?? temp + 4,
            weatherCode: code,
            updatedAt: Date()
        )
    }
}
