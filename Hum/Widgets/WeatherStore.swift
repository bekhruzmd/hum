import CoreLocation
import Foundation
import Observation

/// The weather where you are, from MET Norway's free forecast API, for the island's Weather
/// page and the temperature beside the notch. Uses Location if allowed, or a typed city.
@Observable
@MainActor
final class WeatherStore: NSObject, CLLocationManagerDelegate {
    struct Now: Equatable, Sendable {
        var temperature: Double
        var symbolCode: String
        var high: Double?
        var low: Double?
        var hours: [WeatherParser.Hour] = []
        var place: String?
        var fetched: Date
    }

    enum Status: Equatable {
        case idle, locating, loading, ready
        case needsLocation
        case failed
    }

    private(set) var now: Now?
    private(set) var status: Status = .idle
    /// A typed city overrides Location.
    var city: String = UserDefaults.standard.string(forKey: "weatherCity") ?? "" {
        didSet {
            UserDefaults.standard.set(city, forKey: "weatherCity")
            if started { refresh(force: true) }
        }
    }

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var location: CLLocation?
    @ObservationIgnored private var started = false
    @ObservationIgnored private var locationRequestInFlight = false
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private let geocoder = CLGeocoder()

    var locationAuthorization: CLAuthorizationStatus { manager.authorizationStatus }

    static let refreshInterval: TimeInterval = 30 * 60

    func start() {
        guard !started else { return }
        started = true
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        if !city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || manager.authorizationStatus == .authorizedAlways {
            refresh(force: true)
        } else if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted {
            status = .needsLocation
        }
        timer = Timer.scheduledTimer(withTimeInterval: 10 * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    /// Requests Location only from a control the user pressed. If access was denied before,
    /// macOS will not show the prompt again, so the UI should direct them to System Settings.
    func requestLocationAccess() {
        start()
        switch manager.authorizationStatus {
        case .notDetermined:
            locationRequestInFlight = true
            status = .locating
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            locationRequestInFlight = false
            status = .needsLocation
        default:
            locationRequestInFlight = false
            status = .locating
            manager.requestLocation()
        }
    }

    func refresh(force: Bool = false) {
        guard started else { return }
        if !force, let now, Date().timeIntervalSince(now.fetched) < Self.refreshInterval { return }
        let trimmed = city.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            status = .locating
            geocoder.geocodeAddressString(trimmed) { [weak self] marks, _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    guard let mark = marks?.first, let loc = mark.location else { self.status = .failed; return }
                    self.load(loc, place: mark.locality ?? mark.name)
                }
            }
            return
        }
        switch manager.authorizationStatus {
        case .notDetermined:
            status = .idle
        case .denied, .restricted:
            status = .needsLocation
        default:
            status = .locating
            manager.requestLocation()
        }
    }

    // MARK: CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            guard city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            switch manager.authorizationStatus {
            case .denied, .restricted: locationRequestInFlight = false; status = .needsLocation
            case .notDetermined: status = .idle
            default:
                guard locationRequestInFlight else { return }
                locationRequestInFlight = false
                manager.requestLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        MainActor.assumeIsolated {
            self.location = loc
            geocoder.reverseGeocodeLocation(loc) { [weak self] marks, _ in
                MainActor.assumeIsolated { self?.load(loc, place: marks?.first?.locality) }
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        MainActor.assumeIsolated {
            if now == nil { status = manager.authorizationStatus == .denied ? .needsLocation : .failed }
        }
    }

    // MARK: Forecast

    private func load(_ location: CLLocation, place: String?) {
        status = now == nil ? .loading : status
        let lat = String(format: "%.3f", location.coordinate.latitude)
        let lon = String(format: "%.3f", location.coordinate.longitude)
        guard let url = URL(string: "https://api.met.no/weatherapi/locationforecast/2.0/compact?lat=\(lat)&lon=\(lon)") else { return }
        var request = URLRequest(url: url, timeoutInterval: 20)
        // MET Norway asks every client to identify itself.
        request.setValue("Hum/1.0 (macOS music companion)", forHTTPHeaderField: "User-Agent")
        Task { [weak self] in
            do {
                let (data, _) = try await URLSession.shared.data(for: request)
                let parsed = try WeatherParser.parse(data)
                guard let self else { return }
                self.now = Now(temperature: parsed.temperature, symbolCode: parsed.symbolCode,
                               high: parsed.high, low: parsed.low, hours: parsed.hours, place: place, fetched: Date())
                self.status = .ready
            } catch {
                self?.status = self?.now == nil ? .failed : .ready
            }
        }
    }

    /// Temperature in the user's units, rounded: "21°".
    nonisolated static func format(_ celsius: Double) -> String {
        let measurement = Measurement(value: celsius, unit: UnitTemperature.celsius)
        let formatter = MeasurementFormatter()
        formatter.unitStyle = .short
        formatter.numberFormatter.maximumFractionDigits = 0
        formatter.unitOptions = .temperatureWithoutUnit
        return formatter.string(from: measurement.converted(to: Locale.current.measurementSystem == .us ? .fahrenheit : .celsius))
    }
}

/// Reads the MET Norway "compact" forecast: the temperature now, its symbol, and today's
/// high and low from the next 24 hours.
enum WeatherParser {
    struct Hour: Equatable, Sendable {
        var time: Date
        var temperature: Double
        var symbolCode: String
    }

    struct Result: Equatable {
        var temperature: Double
        var symbolCode: String
        var high: Double?
        var low: Double?
        /// The next six hours.
        var hours: [Hour] = []
    }

    enum ParseError: Error { case missing }

    private struct Root: Decodable {
        struct Properties: Decodable { let timeseries: [Step] }
        struct Step: Decodable {
            let time: String
            let data: StepData
        }
        struct StepData: Decodable {
            let instant: Instant
            let next_1_hours: Next?
            let next_6_hours: Next?
        }
        struct Instant: Decodable { let details: [String: Double] }
        struct Next: Decodable {
            struct Summary: Decodable { let symbol_code: String }
            let summary: Summary
        }
        let properties: Properties
    }

    static func parse(_ data: Data) throws -> Result {
        let root = try JSONDecoder().decode(Root.self, from: data)
        guard let first = root.properties.timeseries.first,
              let temperature = first.data.instant.details["air_temperature"] else { throw ParseError.missing }
        let symbol = first.data.next_1_hours?.summary.symbol_code ?? first.data.next_6_hours?.summary.symbol_code ?? "cloudy"
        let day = root.properties.timeseries.prefix(24).compactMap { $0.data.instant.details["air_temperature"] }
        let iso = ISO8601DateFormatter()
        let hours: [Hour] = root.properties.timeseries.dropFirst().prefix(6).compactMap { step in
            guard let time = iso.date(from: step.time), let temp = step.data.instant.details["air_temperature"] else { return nil }
            let code = step.data.next_1_hours?.summary.symbol_code ?? step.data.next_6_hours?.summary.symbol_code ?? symbol
            return Hour(time: time, temperature: temp, symbolCode: code)
        }
        return Result(temperature: temperature, symbolCode: symbol, high: day.max(), low: day.min(), hours: hours)
    }

    /// An SF Symbol for a MET Norway symbol code like "partlycloudy_night".
    static func sfSymbol(for code: String) -> String {
        let night = code.hasSuffix("_night")
        let base = code.components(separatedBy: "_").first ?? code
        switch base {
        case "clearsky", "fair": return night ? "moon.stars.fill" : "sun.max.fill"
        case "partlycloudy": return night ? "cloud.moon.fill" : "cloud.sun.fill"
        case "cloudy": return "cloud.fill"
        case "fog": return "cloud.fog.fill"
        case let b where b.contains("thunder"): return "cloud.bolt.rain.fill"
        case let b where b.contains("snow"): return "cloud.snow.fill"
        case let b where b.contains("sleet"): return "cloud.sleet.fill"
        case let b where b.contains("heavyrain"): return "cloud.heavyrain.fill"
        case let b where b.contains("rain"): return "cloud.rain.fill"
        default: return "cloud.fill"
        }
    }

    static func describe(_ code: String) -> String {
        let base = code.components(separatedBy: "_").first ?? code
        switch base {
        case "clearsky": return "Clear"
        case "fair": return "Mostly clear"
        case "partlycloudy": return "Partly cloudy"
        case "cloudy": return "Cloudy"
        case "fog": return "Fog"
        case let b where b.contains("thunder"): return "Thunderstorms"
        case let b where b.contains("snow"): return b.hasPrefix("light") ? "Light snow" : "Snow"
        case let b where b.contains("sleet"): return "Sleet"
        case let b where b.contains("heavyrain"): return "Heavy rain"
        case let b where b.contains("rain"): return b.hasPrefix("light") ? "Light rain" : "Rain"
        default: return "Cloudy"
        }
    }
}
