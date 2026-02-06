import AppKit
import SwiftUI
import CoreLocation
import Combine

// MARK: - Section 1: Solar Calculator (NOAA Algorithm)

struct SolarCalculator {

    private static func toRadians(_ degrees: Double) -> Double {
        degrees * .pi / 180.0
    }

    private static func toDegrees(_ radians: Double) -> Double {
        radians * 180.0 / .pi
    }

    static func julianDay(year: Int, month: Int, day: Int) -> Double {
        var y = year
        var m = month
        if m <= 2 {
            y -= 1
            m += 12
        }
        let A = Double(y / 100)
        let B = 2.0 - A + Double(Int(A / 4.0))
        return Double(Int(365.25 * Double(y + 4716))) + Double(Int(30.6001 * Double(m + 1))) + Double(day) + B - 1524.5
    }

    static func julianCentury(jd: Double) -> Double {
        (jd - 2451545.0) / 36525.0
    }

    static func geomMeanLongSun(T: Double) -> Double {
        var L0 = 280.46646 + T * (36000.76983 + 0.0003032 * T)
        L0 = L0.truncatingRemainder(dividingBy: 360.0)
        if L0 < 0 { L0 += 360.0 }
        return L0
    }

    static func geomMeanAnomalySun(T: Double) -> Double {
        357.52911 + T * (35999.05029 - 0.0001537 * T)
    }

    static func eccentricityEarthOrbit(T: Double) -> Double {
        0.016708634 - T * (0.000042037 + 0.0000001267 * T)
    }

    static func sunEquationOfCenter(T: Double) -> Double {
        let M = toRadians(geomMeanAnomalySun(T: T))
        return sin(M) * (1.914602 - T * (0.004817 + 0.000014 * T))
             + sin(2.0 * M) * (0.019993 - 0.000101 * T)
             + sin(3.0 * M) * 0.000289
    }

    static func sunTrueLong(T: Double) -> Double {
        geomMeanLongSun(T: T) + sunEquationOfCenter(T: T)
    }

    static func sunApparentLong(T: Double) -> Double {
        let omega = toRadians(125.04 - 1934.136 * T)
        return sunTrueLong(T: T) - 0.00569 - 0.00478 * sin(omega)
    }

    static func meanObliquityOfEcliptic(T: Double) -> Double {
        23.0 + (26.0 + (21.448 - T * (46.815 + T * (0.00059 - T * 0.001813))) / 60.0) / 60.0
    }

    static func obliquityCorrection(T: Double) -> Double {
        let omega = toRadians(125.04 - 1934.136 * T)
        return meanObliquityOfEcliptic(T: T) + 0.00256 * cos(omega)
    }

    static func solarDeclination(T: Double) -> Double {
        let oblCorr = toRadians(obliquityCorrection(T: T))
        let appLong = toRadians(sunApparentLong(T: T))
        return toDegrees(asin(sin(oblCorr) * sin(appLong)))
    }

    static func equationOfTime(T: Double) -> Double {
        let oblCorr = toRadians(obliquityCorrection(T: T))
        let L0 = toRadians(geomMeanLongSun(T: T))
        let e = eccentricityEarthOrbit(T: T)
        let M = toRadians(geomMeanAnomalySun(T: T))
        let y = tan(oblCorr / 2.0) * tan(oblCorr / 2.0)

        let eot = y * sin(2.0 * L0)
                 - 2.0 * e * sin(M)
                 + 4.0 * e * y * sin(M) * cos(2.0 * L0)
                 - 0.5 * y * y * sin(4.0 * L0)
                 - 1.25 * e * e * sin(2.0 * M)

        return 4.0 * toDegrees(eot)
    }

    static func hourAngleSunrise(latitude: Double, declination: Double) -> Double? {
        let latRad = toRadians(latitude)
        let declRad = toRadians(declination)
        let zenith = toRadians(90.833)

        let cosHA = cos(zenith) / (cos(latRad) * cos(declRad)) - tan(latRad) * tan(declRad)

        guard cosHA >= -1.0 && cosHA <= 1.0 else { return nil }
        return toDegrees(acos(cosHA))
    }

    static func sunriseSunset(latitude: Double, longitude: Double, date: Date, timeZone: TimeZone) -> (sunrise: Date, sunset: Date)? {
        let calendar = Calendar(identifier: .gregorian)
        let components = calendar.dateComponents(in: timeZone, from: date)

        guard let year = components.year, let month = components.month, let day = components.day else {
            return nil
        }

        let jd = julianDay(year: year, month: month, day: day)
        let T = julianCentury(jd: jd)
        let decl = solarDeclination(T: T)
        let eot = equationOfTime(T: T)

        guard let ha = hourAngleSunrise(latitude: latitude, declination: decl) else {
            return nil
        }

        let tzOffset = Double(timeZone.secondsFromGMT(for: date)) / 60.0
        let solarNoon = 720.0 - 4.0 * longitude - eot + tzOffset
        let sunriseMinutes = solarNoon - 4.0 * ha
        let sunsetMinutes = solarNoon + 4.0 * ha

        var startOfDayComponents = components
        startOfDayComponents.hour = 0
        startOfDayComponents.minute = 0
        startOfDayComponents.second = 0
        startOfDayComponents.nanosecond = 0

        guard let startOfDay = calendar.date(from: startOfDayComponents) else { return nil }

        let sunrise = startOfDay.addingTimeInterval(sunriseMinutes * 60.0)
        let sunset = startOfDay.addingTimeInterval(sunsetMinutes * 60.0)

        return (sunrise: sunrise, sunset: sunset)
    }
}

// MARK: - Section 2: Weather Helpers

struct WeatherInfo {
    let symbol: String
    let description: String
    let color: Color

    static func from(code: Int, isNight: Bool = false) -> WeatherInfo {
        switch code {
        case 0:
            return isNight
                ? WeatherInfo(symbol: "moon.stars.fill", description: "Klar himmel", color: .indigo)
                : WeatherInfo(symbol: "sun.max.fill", description: "Klar himmel", color: .yellow)
        case 1:
            return isNight
                ? WeatherInfo(symbol: "moon.fill", description: "Overvejende klart", color: .indigo)
                : WeatherInfo(symbol: "sun.min.fill", description: "Overvejende klart", color: .yellow)
        case 2:
            return WeatherInfo(symbol: "cloud.sun.fill", description: "Delvis skyet", color: .orange)
        case 3:
            return WeatherInfo(symbol: "cloud.fill", description: "Overskyet", color: .gray)
        case 45, 48:
            return WeatherInfo(symbol: "cloud.fog.fill", description: "Taage", color: .gray)
        case 51, 53, 55:
            return WeatherInfo(symbol: "cloud.drizzle.fill", description: "Finregn", color: .blue)
        case 56, 57:
            return WeatherInfo(symbol: "cloud.sleet.fill", description: "Isslag", color: .cyan)
        case 61:
            return WeatherInfo(symbol: "cloud.rain.fill", description: "Let regn", color: .blue)
        case 63:
            return WeatherInfo(symbol: "cloud.rain.fill", description: "Regn", color: .blue)
        case 65:
            return WeatherInfo(symbol: "cloud.heavyrain.fill", description: "Kraftig regn", color: .blue)
        case 66, 67:
            return WeatherInfo(symbol: "cloud.sleet.fill", description: "Frysende regn", color: .cyan)
        case 71, 73, 75:
            return WeatherInfo(symbol: "cloud.snow.fill", description: "Sne", color: .cyan)
        case 77:
            return WeatherInfo(symbol: "cloud.snow.fill", description: "Snekorn", color: .cyan)
        case 80, 81, 82:
            return WeatherInfo(symbol: "cloud.heavyrain.fill", description: "Regnbyger", color: .blue)
        case 85, 86:
            return WeatherInfo(symbol: "cloud.snow.fill", description: "Snebyger", color: .cyan)
        case 95:
            return WeatherInfo(symbol: "cloud.bolt.fill", description: "Tordenvejr", color: .purple)
        case 96, 99:
            return WeatherInfo(symbol: "cloud.bolt.rain.fill", description: "Torden med hagl", color: .purple)
        default:
            return WeatherInfo(symbol: "questionmark.circle", description: "Ukendt", color: .gray)
        }
    }

    static func windDirection(_ degrees: Double) -> String {
        let dirs = ["N", "NØ", "Ø", "SØ", "S", "SV", "V", "NV"]
        let idx = Int((degrees + 22.5).truncatingRemainder(dividingBy: 360.0) / 45.0) % 8
        return dirs[idx]
    }
}

// MARK: - Section 3: Weather Service (Open-Meteo API)

struct CurrentWeather {
    let temperature: Double
    let apparentTemperature: Double
    let humidity: Double
    let windSpeed: Double
    let windDirection: Double
    let weatherCode: Int
}

struct DailyForecast {
    let weatherCode: Int
    let tempMax: Double
    let tempMin: Double
}

class WeatherService: ObservableObject {
    @Published var current: CurrentWeather?
    @Published var daily: [DailyForecast] = []
    private var lastFetch: Date?

    func fetch(latitude: Double, longitude: Double) {
        // Undgaa at hente for ofte (max hvert 10. minut)
        if let last = lastFetch, Date().timeIntervalSince(last) < 600 { return }

        let urlString = "https://api.open-meteo.com/v1/forecast?latitude=\(latitude)&longitude=\(longitude)&current=temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,wind_speed_10m,wind_direction_10m&daily=weather_code,temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=10"

        guard let url = URL(string: urlString) else { return }

        URLSession.shared.dataTask(with: url) { [weak self] data, _, error in
            guard let data = data, error == nil,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }

            DispatchQueue.main.async {
                self?.lastFetch = Date()

                if let c = json["current"] as? [String: Any] {
                    self?.current = CurrentWeather(
                        temperature: c["temperature_2m"] as? Double ?? 0,
                        apparentTemperature: c["apparent_temperature"] as? Double ?? 0,
                        humidity: c["relative_humidity_2m"] as? Double ?? 0,
                        windSpeed: c["wind_speed_10m"] as? Double ?? 0,
                        windDirection: c["wind_direction_10m"] as? Double ?? 0,
                        weatherCode: c["weather_code"] as? Int ?? 0
                    )
                }

                if let d = json["daily"] as? [String: Any],
                   let codes = d["weather_code"] as? [Int],
                   let maxT = d["temperature_2m_max"] as? [Double],
                   let minT = d["temperature_2m_min"] as? [Double] {
                    var forecasts: [DailyForecast] = []
                    for i in 0..<min(codes.count, min(maxT.count, minT.count)) {
                        forecasts.append(DailyForecast(weatherCode: codes[i], tempMax: maxT[i], tempMin: minT[i]))
                    }
                    self?.daily = forecasts
                }
            }
        }.resume()
    }

    func forceFetch(latitude: Double, longitude: Double) {
        lastFetch = nil
        fetch(latitude: latitude, longitude: longitude)
    }
}

// MARK: - Section 4: Location Manager

class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()

    @Published var latitude: Double = 55.6761
    @Published var longitude: Double = 12.5683
    @Published var locationName: String = "Finder lokation..."
    @Published var hasLocation: Bool = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.requestWhenInUseAuthorization()
    }

    func requestLocation() {
        manager.requestLocation()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        case .denied, .restricted:
            locationName = "København (standard)"
            hasLocation = true
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        latitude = location.coordinate.latitude
        longitude = location.coordinate.longitude
        hasLocation = true
        reverseGeocode(location)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        locationName = "København (standard)"
        hasLocation = true
    }

    private func reverseGeocode(_ location: CLLocation) {
        geocoder.reverseGeocodeLocation(location) { [weak self] placemarks, _ in
            DispatchQueue.main.async {
                if let placemark = placemarks?.first {
                    let city = placemark.locality ?? placemark.administrativeArea ?? "Ukendt"
                    let country = placemark.isoCountryCode ?? ""
                    self?.locationName = "\(city), \(country)"
                } else {
                    self?.locationName = String(format: "%.2f, %.2f", self?.latitude ?? 0, self?.longitude ?? 0)
                }
            }
        }
    }
}

// MARK: - Section 5: Sun Data Model

class SunDataModel: ObservableObject {

    struct DayData: Identifiable {
        let id = UUID()
        let date: Date
        let sunrise: Date?
        let sunset: Date?
        var weatherCode: Int?
        var tempMax: Double?
        var tempMin: Double?

        var dayLength: TimeInterval? {
            guard let sr = sunrise, let ss = sunset else { return nil }
            return ss.timeIntervalSince(sr)
        }

        var dayLengthFormatted: String {
            guard let length = dayLength else { return "--:--" }
            let hours = Int(length) / 3600
            let minutes = (Int(length) % 3600) / 60
            return String(format: "%d:%02d", hours, minutes)
        }
    }

    @Published var days: [DayData] = []
    let locationManager = LocationManager()
    let weatherService = WeatherService()
    private var cancellables = Set<AnyCancellable>()

    init() {
        // Naar lokation er klar: beregn sol + hent vejr
        locationManager.$hasLocation
            .filter { $0 }
            .first()
            .sink { [weak self] _ in
                self?.recalculate()
                self?.fetchWeather()
            }
            .store(in: &cancellables)

        // Naar lokation aendres
        locationManager.$latitude
            .dropFirst()
            .combineLatest(locationManager.$longitude.dropFirst())
            .debounce(for: .seconds(0.5), scheduler: RunLoop.main)
            .sink { [weak self] _, _ in
                self?.recalculate()
                self?.fetchWeather()
            }
            .store(in: &cancellables)

        // Naar vejrdata ankommer, opdater days
        weatherService.$daily
            .sink { [weak self] forecasts in
                guard let self = self, !forecasts.isEmpty else { return }
                for i in 0..<min(self.days.count, forecasts.count) {
                    self.days[i].weatherCode = forecasts[i].weatherCode
                    self.days[i].tempMax = forecasts[i].tempMax
                    self.days[i].tempMin = forecasts[i].tempMin
                }
                self.objectWillChange.send()
            }
            .store(in: &cancellables)
    }

    func recalculate() {
        let lat = locationManager.latitude
        let lon = locationManager.longitude
        let tz = TimeZone.current
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        var result: [DayData] = []
        for i in 0..<10 {
            guard let date = calendar.date(byAdding: .day, value: i, to: today) else { continue }
            let times = SolarCalculator.sunriseSunset(latitude: lat, longitude: lon, date: date, timeZone: tz)
            result.append(DayData(date: date, sunrise: times?.sunrise, sunset: times?.sunset))
        }
        days = result
    }

    func fetchWeather() {
        weatherService.fetch(latitude: locationManager.latitude, longitude: locationManager.longitude)
    }

    func refreshWeather() {
        weatherService.forceFetch(latitude: locationManager.latitude, longitude: locationManager.longitude)
    }
}

// MARK: - Section 6: SwiftUI Views

// Formatters
private let timeFormatter: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "HH:mm"
    f.timeZone = TimeZone.current
    return f
}()

private let dateFormatter: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "E d. MMM"
    f.locale = Locale(identifier: "da_DK")
    return f
}()

private let todayDateFormatter: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "EEEE d. MMMM"
    f.locale = Locale(identifier: "da_DK")
    return f
}()

// -- Today's Expanded View --

struct TodayWeatherView: View {
    let weather: CurrentWeather?
    let today: SunDataModel.DayData?
    let tomorrowSunrise: Date?

    @State private var now = Date()
    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var isNight: Bool {
        guard let sunrise = today?.sunrise, let sunset = today?.sunset else { return false }
        return now < sunrise || now > sunset
    }

    private var countdownTarget: (label: String, icon: String, date: Date)? {
        guard let today = today else { return nil }
        if let sunrise = today.sunrise, now < sunrise {
            return ("Solopgang om", "sunrise.fill", sunrise)
        } else if let sunset = today.sunset, now < sunset {
            return ("Solnedgang om", "sunset.fill", sunset)
        } else if let tmrw = tomorrowSunrise {
            return ("Solopgang om", "sunrise.fill", tmrw)
        }
        return nil
    }

    private func countdownString(to target: Date) -> String {
        let diff = max(0, target.timeIntervalSince(now))
        let h = Int(diff) / 3600
        let m = (Int(diff) % 3600) / 60
        let s = Int(diff) % 60
        return String(format: "%dt %02dm %02ds", h, m, s)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Dato header
            if let today = today {
                Text(todayDateFormatter.string(from: today.date).capitalized)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 6)
            }

            // Vejr sektion
            if let w = weather {
                let info = WeatherInfo.from(code: w.weatherCode, isNight: isNight)

                HStack(alignment: .center, spacing: 14) {
                    Image(systemName: info.symbol)
                        .font(.system(size: 36))
                        .foregroundColor(info.color)
                        .frame(width: 44)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(String(format: "%.0f°", w.temperature))
                                .font(.system(size: 32, weight: .light))
                            Text(info.description)
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)
                        }

                        HStack(spacing: 12) {
                            Label(
                                String(format: "Foeles som %.0f°", w.apparentTemperature),
                                systemImage: "thermometer.medium"
                            )
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)

                            Label(
                                String(format: "%.0f km/t %@", w.windSpeed, WeatherInfo.windDirection(w.windDirection)),
                                systemImage: "wind"
                            )
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)

                            Label(
                                String(format: "%.0f%%", w.humidity),
                                systemImage: "humidity.fill"
                            )
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 10)
            } else {
                HStack(spacing: 8) {
                    ProgressView()
                        .scaleEffect(0.7)
                    Text("Henter vejrdata...")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 16)
            }

            // Sol-tider bar
            if let today = today {
                HStack(spacing: 0) {
                    // Solopgang
                    VStack(spacing: 3) {
                        Image(systemName: "sunrise.fill")
                            .font(.system(size: 14))
                            .foregroundColor(.orange)
                        Text(today.sunrise.map { timeFormatter.string(from: $0) } ?? "--:--")
                            .font(.system(size: 16, weight: .semibold, design: .monospaced))
                    }
                    .frame(maxWidth: .infinity)

                    // Solnedgang
                    VStack(spacing: 3) {
                        Image(systemName: "sunset.fill")
                            .font(.system(size: 14))
                            .foregroundColor(.orange)
                        Text(today.sunset.map { timeFormatter.string(from: $0) } ?? "--:--")
                            .font(.system(size: 16, weight: .semibold, design: .monospaced))
                    }
                    .frame(maxWidth: .infinity)

                    // Dagslaengde
                    VStack(spacing: 3) {
                        Image(systemName: "hourglass")
                            .font(.system(size: 14))
                            .foregroundColor(.teal)
                        Text(today.dayLengthFormatted)
                            .font(.system(size: 16, weight: .semibold, design: .monospaced))
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
            }

            // Nedtaelling
            if let target = countdownTarget {
                HStack(spacing: 6) {
                    Image(systemName: target.icon)
                        .font(.system(size: 11))
                        .foregroundColor(.orange)
                    Text(target.label)
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                    Text(countdownString(to: target.date))
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundColor(.primary)
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 20)
            }
        }
        .onReceive(timer) { self.now = $0 }
    }
}

// -- Forecast Row (compact) --

struct ForecastColumnHeader: View {
    var body: some View {
        HStack(spacing: 0) {
            Text("")
                .frame(width: 80, alignment: .leading)
            Spacer()
            Image(systemName: "sunrise.fill")
                .foregroundColor(.orange)
                .font(.system(size: 12))
                .frame(width: 54)
            Image(systemName: "sunset.fill")
                .foregroundColor(.orange)
                .font(.system(size: 12))
                .frame(width: 54)
            Image(systemName: "hourglass")
                .foregroundColor(.teal)
                .font(.system(size: 12))
                .frame(width: 46)
            Text("")
                .frame(width: 28)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
    }
}

struct ForecastRowView: View {
    let day: SunDataModel.DayData
    let index: Int

    var body: some View {
        HStack(spacing: 0) {
            Text(dateFormatter.string(from: day.date))
                .frame(width: 80, alignment: .leading)
                .font(.system(size: 12))

            Spacer()

            Text(day.sunrise.map { timeFormatter.string(from: $0) } ?? "--:--")
                .frame(width: 54)
                .font(.system(size: 12, design: .monospaced))
                .monospacedDigit()

            Text(day.sunset.map { timeFormatter.string(from: $0) } ?? "--:--")
                .frame(width: 54)
                .font(.system(size: 12, design: .monospaced))
                .monospacedDigit()

            Text(day.dayLengthFormatted)
                .frame(width: 46)
                .font(.system(size: 12, design: .monospaced))
                .monospacedDigit()

            if let code = day.weatherCode {
                let info = WeatherInfo.from(code: code)
                Image(systemName: info.symbol)
                    .font(.system(size: 10))
                    .foregroundColor(info.color)
                    .frame(width: 28)
                    .help(info.description)
            } else {
                Text("")
                    .frame(width: 28)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .foregroundColor(.secondary)
        .background(index % 2 == 0 ? Color.clear : Color.gray.opacity(0.04))
    }
}

// -- Footer --

struct FooterView: View {
    let locationName: String
    let onRefresh: () -> Void
    let onQuit: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "location.fill")
                .foregroundColor(.secondary)
                .font(.system(size: 10))

            Text(locationName)
                .font(.system(size: 11))
                .foregroundColor(.secondary)

            Spacer()

            Button(action: onRefresh) {
                Image(systemName: "arrow.clockwise")
                    .foregroundColor(.secondary)
                    .font(.system(size: 11))
            }
            .buttonStyle(.plain)
            .help("Opdater vejrdata")

            Button(action: onQuit) {
                Image(systemName: "power")
                    .foregroundColor(.secondary)
                    .font(.system(size: 11))
            }
            .buttonStyle(.plain)
            .help("Luk SunTimes")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }
}

// -- Main Popover --

struct PopoverContentView: View {
    @ObservedObject var model: SunDataModel

    var body: some View {
        VStack(spacing: 0) {
            // Dagens udvidede sektion
            TodayWeatherView(
                weather: model.weatherService.current,
                today: model.days.first,
                tomorrowSunrise: model.days.count > 1 ? model.days[1].sunrise : nil
            )

            Divider()
                .padding(.horizontal, 12)

            // Forecast header
            ForecastColumnHeader()

            // Kommende dage (spring dag 0 = i dag over)
            let futureDays = Array(model.days.dropFirst())
            ForEach(Array(futureDays.enumerated()), id: \.element.id) { index, day in
                ForecastRowView(day: day, index: index)
            }

            Divider()
                .padding(.horizontal, 12)

            FooterView(
                locationName: model.locationManager.locationName,
                onRefresh: { model.refreshWeather() },
                onQuit: { NSApplication.shared.terminate(nil) }
            )
        }
        .frame(width: 360)
    }
}

// MARK: - Section 7: AppDelegate & Entry Point

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var popover: NSPopover!
    let model = SunDataModel()
    var eventMonitor: Any?
    var weatherTimer: Timer?
    var countdownTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "sun.max.fill", accessibilityDescription: "SunTimes")
            button.action = #selector(togglePopover(_:))
            button.target = self
        }

        popover = NSPopover()
        popover.contentSize = NSSize(width: 360, height: 500)
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(
            rootView: PopoverContentView(model: model)
        )

        eventMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            if let popover = self?.popover, popover.isShown {
                popover.performClose(nil)
            }
        }

        // Opdater vejr hvert 30. minut
        weatherTimer = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { [weak self] _ in
            self?.model.refreshWeather()
        }

        // Opdater menubar-nedtaelling hvert sekund
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.updateMenuBarTitle()
        }
        // Koer med det samme ogsaa
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            self?.updateMenuBarTitle()
        }
    }

    func updateMenuBarTitle() {
        guard let button = statusItem.button else { return }
        let now = Date()
        let days = model.days

        guard !days.isEmpty else { return }
        let today = days[0]

        var targetDate: Date?
        var icon: String = "sun.max.fill"

        if let sunrise = today.sunrise, now < sunrise {
            targetDate = sunrise
            icon = "sunrise.fill"
        } else if let sunset = today.sunset, now < sunset {
            targetDate = sunset
            icon = "sunset.fill"
        } else if days.count > 1, let tomorrowSunrise = days[1].sunrise {
            targetDate = tomorrowSunrise
            icon = "sunrise.fill"
        }

        if let target = targetDate {
            let diff = max(0, target.timeIntervalSince(now))
            let h = Int(diff) / 3600
            let m = (Int(diff) % 3600) / 60
            let s = Int(diff) % 60

            let text = String(format: " %d:%02d:%02d", h, m, s)

            button.image = NSImage(systemSymbolName: icon, accessibilityDescription: "SunTimes")
            button.title = text
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        }
    }

    @objc func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
        }
        weatherTimer?.invalidate()
        countdownTimer?.invalidate()
    }
}

// Entry point
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
