import Foundation

/// Météo actuelle de la ville choisie dans les réglages, via Open-Meteo (gratuit, sans clé ni compte).
/// Aucune localisation n'est demandée : seule la ville saisie est envoyée au service.
final class WeatherMonitor: NSObject, ObservableObject {
    static let shared = WeatherMonitor()

    struct Current: Equatable {
        let temperature: Double
        let code: Int
        let isDay: Bool
        let place: String
    }

    @Published private(set) var current: Current?
    @Published private(set) var error: String?

    private var timer: Timer?
    private var coordinates: (city: String, lat: Double, lon: Double, place: String)?

    func start() {
        guard timer == nil else { return }
        refresh()
        let t = Timer(timeInterval: 30 * 60, target: self, selector: #selector(refresh), userInfo: nil, repeats: true)
        t.tolerance = 60
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    @objc func refresh() {
        let city = AppSettings.shared.weatherCity.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !city.isEmpty else {
            DispatchQueue.main.async { self.current = nil; self.error = nil }
            return
        }
        Task {
            do {
                let place = try await locate(city)
                let weather = try await fetch(place)
                await MainActor.run { self.current = weather; self.error = nil }
            } catch {
                await MainActor.run {
                    self.error = L("Météo indisponible pour « \(city) ».", "Weather unavailable for “\(city)”.")
                }
            }
        }
    }

    private func locate(_ city: String) async throws -> (city: String, lat: Double, lon: Double, place: String) {
        if let coordinates, coordinates.city == city { return coordinates }
        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        components.queryItems = [
            .init(name: "name", value: city),
            .init(name: "count", value: "1"),
            .init(name: "language", value: L10n.isFrench ? "fr" : "en"),
        ]
        let (data, _) = try await URLSession.shared.data(from: components.url!)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let first = (json["results"] as? [[String: Any]])?.first,
              let lat = first["latitude"] as? Double, let lon = first["longitude"] as? Double
        else { throw URLError(.cannotFindHost) }
        let found = (city, lat, lon, first["name"] as? String ?? city)
        coordinates = found
        return found
    }

    private func fetch(_ place: (city: String, lat: Double, lon: Double, place: String)) async throws -> Current {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            .init(name: "latitude", value: String(place.lat)),
            .init(name: "longitude", value: String(place.lon)),
            .init(name: "current", value: "temperature_2m,weather_code,is_day"),
        ]
        let (data, _) = try await URLSession.shared.data(from: components.url!)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let current = json["current"] as? [String: Any],
              let temperature = (current["temperature_2m"] as? NSNumber)?.doubleValue
        else { throw URLError(.badServerResponse) }
        let code = (current["weather_code"] as? NSNumber)?.intValue ?? 0
        let isDay = ((current["is_day"] as? NSNumber)?.intValue ?? 1) == 1
        return Current(temperature: temperature, code: code, isDay: isDay, place: place.place)
    }

    /// Symbole SF correspondant au code météo WMO d'Open-Meteo.
    static func symbol(code: Int, isDay: Bool) -> String {
        switch code {
        case 0: return isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: return isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 61...67, 80...82: return "cloud.rain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }
}
