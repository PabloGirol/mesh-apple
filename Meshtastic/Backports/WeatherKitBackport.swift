//
//  WeatherKitBackport.swift
//  Meshtastic
//
//  iOS 15 backport of WeatherKit using OpenWeatherMap API
//  Provides compatible API surface with WeatherKit
//

import Foundation
import CoreLocation
import SwiftUI
import OSLog

@available(iOS 15.0, *)
public enum WeatherKitError: Error, LocalizedError {
    case invalidURL
    case networkError(Error)
    case invalidResponse
    case decodingError(Error)
    case apiError(String)
    case noAPIKey
    case locationUnavailable

    public var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid weather API URL"
        case .networkError(let error): return "Network error: \(error.localizedDescription)"
        case .invalidResponse: return "Invalid response from weather service"
        case .decodingError(let error): return "Failed to decode weather data: \(error.localizedDescription)"
        case .apiError(let message): return "Weather API error: \(message)"
        case .noAPIKey: return "Weather API key not configured"
        case .locationUnavailable: return "Location unavailable"
        }
    }
}

// MARK: - Weather Service

@available(iOS 15.0, *)
@MainActor
public final class WeatherService: ObservableObject {
    public static let shared = WeatherService()

    private let logger = Logger(subsystem: "meshtastic", category: "weather")
    private let session = URLSession.shared
    private var apiKey: String?
    private let baseURL = "https://api.openweathermap.org/data/2.5"

    private init() {
        // API key should be set via configuration
        // For now, we'll use a placeholder - in production, load from secure config
        self.apiKey = ProcessInfo.processInfo.environment["OPENWEATHER_API_KEY"]
    }

    public func setAPIKey(_ key: String) {
        self.apiKey = key
    }

    // MARK: - Current Weather

    public func currentWeather(for location: CLLocation) async throws -> CurrentWeather {
        guard let apiKey = apiKey else { throw WeatherKitError.noAPIKey }

        let urlString = "\(baseURL)/weather?lat=\(location.coordinate.latitude)&lon=\(location.coordinate.longitude)&appid=\(apiKey)&units=metric"
        guard let url = URL(string: urlString) else { throw WeatherKitError.invalidURL }

        let (data, httpResponse) = try await session.data(from: url)

        guard let httpResponse = httpResponse as? HTTPURLResponse else {
            throw WeatherKitError.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            if let errorData = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let message = errorData["message"] as? String {
                throw WeatherKitError.apiError(message)
            }
            throw WeatherKitError.apiError("HTTP \(httpResponse.statusCode)")
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let currentResponse = try decoder.decode(OWMCurrentResponse.self, from: data)
        return currentResponse.toCurrentWeather()
    }

    // MARK: - Hourly Forecast

    public func hourlyForecast(for location: CLLocation, hours: Int = 48) async throws -> [HourlyWeather] {
        guard let apiKey = apiKey else { throw WeatherKitError.noAPIKey }

        let urlString = "\(baseURL)/forecast?lat=\(location.coordinate.latitude)&lon=\(location.coordinate.longitude)&appid=\(apiKey)&units=metric&cnt=\(hours/3)"
        guard let url = URL(string: urlString) else { throw WeatherKitError.invalidURL }

        let (data, httpResponse) = try await session.data(from: url)

        guard let httpResponse = httpResponse as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw WeatherKitError.invalidResponse
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let forecastResponse = try decoder.decode(OWMForecastResponse.self, from: data)
        return forecastResponse.list.map { $0.toHourlyWeather() }
    }

    // MARK: - Daily Forecast

    public func dailyForecast(for location: CLLocation, days: Int = 7) async throws -> [DailyWeather] {
        // Use One Call API 3.0 for daily forecasts
        guard let apiKey = apiKey else { throw WeatherKitError.noAPIKey }

        let urlString = "https://api.openweathermap.org/data/3.0/onecall?lat=\(location.coordinate.latitude)&lon=\(location.coordinate.longitude)&appid=\(apiKey)&units=metric&exclude=current,minutely,hourly,alerts"
        guard let url = URL(string: urlString) else { throw WeatherKitError.invalidURL }

        let (data, httpResponse) = try await session.data(from: url)

        guard let httpResponse = httpResponse as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            // Fallback to 5-day forecast
            return try await dailyForecastFallback(for: location, days: days)
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let oneCallResponse = try decoder.decode(OWMOneCallResponse.self, from: data)
        return oneCallResponse.daily.prefix(days).map { $0.toDailyWeather() }
    }

    private func dailyForecastFallback(for location: CLLocation, days: Int) async throws -> [DailyWeather] {
        guard let apiKey = apiKey else { throw WeatherKitError.noAPIKey }

        let urlString = "\(baseURL)/forecast/daily?lat=\(location.coordinate.latitude)&lon=\(location.coordinate.longitude)&appid=\(apiKey)&units=metric&cnt=\(days)"
        guard let url = URL(string: urlString) else { throw WeatherKitError.invalidURL }

        let (data, httpResponse) = try await session.data(from: url)

        guard let httpResponse = httpResponse as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw WeatherKitError.invalidResponse
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let dailyResponse = try decoder.decode(OWMDailyForecastResponse.self, from: data)
        return dailyResponse.list.map { $0.toDailyWeather() }
    }

    // MARK: - Weather Attribution

    public func attribution() async throws -> WeatherAttribution {
        // OpenWeatherMap attribution
        return WeatherAttribution(
            legalPageURL: URL(string: "https://openweathermap.org/legal")!,
            combinedMarkLightURL: URL(string: "https://openweathermap.org/themes/openweathermap/assets/vendor/owm/img/widgets/powered_by_owm_white.png")!,
            combinedMarkDarkURL: URL(string: "https://openweathermap.org/themes/openweathermap/assets/vendor/owm/img/widgets/powered_by_owm_white.png")!
        )
    }
}

// MARK: - WeatherKit-Compatible Types

@available(iOS 15.0, *)
public struct CurrentWeather {
    public let temperature: Measurement<UnitTemperature>
    public let condition: WeatherCondition
    public let humidity: Double
    public let pressure: Measurement<UnitPressure>
    public let wind: Wind
    public let dewPoint: Measurement<UnitTemperature>
    public let uvIndex: Int
    public let visibility: Measurement<UnitLength>
    public let date: Date
    public let symbolName: String

    public init(
        temperature: Measurement<UnitTemperature>,
        condition: WeatherCondition,
        humidity: Double,
        pressure: Measurement<UnitPressure>,
        wind: Wind,
        dewPoint: Measurement<UnitTemperature>,
        uvIndex: Int,
        visibility: Measurement<UnitLength>,
        date: Date,
        symbolName: String
    ) {
        self.temperature = temperature
        self.condition = condition
        self.humidity = humidity
        self.pressure = pressure
        self.wind = wind
        self.dewPoint = dewPoint
        self.uvIndex = uvIndex
        self.visibility = visibility
        self.date = date
        self.symbolName = symbolName
    }
}

@available(iOS 15.0, *)
public struct WeatherCondition: Equatable {
    public let description: String
    public let category: Category

    public enum Category: String, CaseIterable {
        case clear = "Clear"
        case clouds = "Clouds"
        case rain = "Rain"
        case drizzle = "Drizzle"
        case thunderstorm = "Thunderstorm"
        case snow = "Snow"
        case mist = "Mist"
        case smoke = "Smoke"
        case haze = "Haze"
        case dust = "Dust"
        case fog = "Fog"
        case sand = "Sand"
        case ash = "Ash"
        case squall = "Squall"
        case tornado = "Tornado"
    }

    public init(description: String, category: Category) {
        self.description = description
        self.category = category
    }
}

@available(iOS 15.0, *)
public struct Wind {
    public let speed: Measurement<UnitSpeed>
    public let direction: Measurement<UnitAngle>
    public let gust: Measurement<UnitSpeed>?

    public var compassDirection: CompassDirection {
        let degrees = direction.value
        let directions = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
        let index = Int((degrees + 11.25) / 22.5) % 16
        return CompassDirection(rawValue: directions[index]) ?? .north
    }

    public init(speed: Measurement<UnitSpeed>, direction: Measurement<UnitAngle>, gust: Measurement<UnitSpeed>? = nil) {
        self.speed = speed
        self.direction = direction
        self.gust = gust
    }
}

@available(iOS 15.0, *)
public enum CompassDirection: String, CaseIterable {
    case north = "N"
    case northNorthEast = "NNE"
    case northEast = "NE"
    case eastNorthEast = "ENE"
    case east = "E"
    case eastSouthEast = "ESE"
    case southEast = "SE"
    case southSouthEast = "SSE"
    case south = "S"
    case southSouthWest = "SSW"
    case southWest = "SW"
    case westSouthWest = "WSW"
    case west = "W"
    case westNorthWest = "WNW"
    case northWest = "NW"
    case northNorthWest = "NNW"
}

@available(iOS 15.0, *)
public struct HourlyWeather {
    public let date: Date
    public let temperature: Measurement<UnitTemperature>
    public let condition: WeatherCondition
    public let humidity: Double
    public let wind: Wind
    public let precipitationChance: Double
    public let precipitationAmount: Measurement<UnitLength>
    public let symbolName: String
    public let isDaylight: Bool

    public init(date: Date, temperature: Measurement<UnitTemperature>, condition: WeatherCondition, humidity: Double, wind: Wind, precipitationChance: Double, precipitationAmount: Measurement<UnitLength>, symbolName: String, isDaylight: Bool) {
        self.date = date
        self.temperature = temperature
        self.condition = condition
        self.humidity = humidity
        self.wind = wind
        self.precipitationChance = precipitationChance
        self.precipitationAmount = precipitationAmount
        self.symbolName = symbolName
        self.isDaylight = isDaylight
    }
}

@available(iOS 15.0, *)
public struct DailyWeather {
    public let date: Date
    public let highTemperature: Measurement<UnitTemperature>
    public let lowTemperature: Measurement<UnitTemperature>
    public let condition: WeatherCondition
    public let humidity: Double
    public let wind: Wind
    public let precipitationChance: Double
    public let precipitationAmount: Measurement<UnitLength>
    public let uvIndex: Int
    public let sunrise: Date
    public let sunset: Date
    public let symbolName: String

    public init(date: Date, highTemperature: Measurement<UnitTemperature>, lowTemperature: Measurement<UnitTemperature>, condition: WeatherCondition, humidity: Double, wind: Wind, precipitationChance: Double, precipitationAmount: Measurement<UnitLength>, uvIndex: Int, sunrise: Date, sunset: Date, symbolName: String) {
        self.date = date
        self.highTemperature = highTemperature
        self.lowTemperature = lowTemperature
        self.condition = condition
        self.humidity = humidity
        self.wind = wind
        self.precipitationChance = precipitationChance
        self.precipitationAmount = precipitationAmount
        self.uvIndex = uvIndex
        self.sunrise = sunrise
        self.sunset = sunset
        self.symbolName = symbolName
    }
}

@available(iOS 15.0, *)
public struct WeatherAttribution {
    public let legalPageURL: URL
    public let combinedMarkLightURL: URL
    public let combinedMarkDarkURL: URL

    public init(legalPageURL: URL, combinedMarkLightURL: URL, combinedMarkDarkURL: URL) {
        self.legalPageURL = legalPageURL
        self.combinedMarkLightURL = combinedMarkLightURL
        self.combinedMarkDarkURL = combinedMarkDarkURL
    }
}

// MARK: - OpenWeatherMap Response Models

private struct OWMCurrentResponse: Codable {
    let coord: Coord
    let weather: [OWMWeather]
    let main: OWMMain
    let visibility: Int?
    let wind: OWMWind
    let clouds: OWMClouds?
    let dt: TimeInterval
    let sys: OWMSys
    let timezone: Int
    let name: String

    struct Coord: Codable { let lon: Double, lat: Double }
    struct OWMWeather: Codable { let id: Int, main: String, description: String, icon: String }
    struct OWMMain: Codable { let temp: Double, feels_like: Double, pressure: Int, humidity: Int, temp_min: Double, temp_max: Double }
    struct OWMWind: Codable { let speed: Double, deg: Int, gust: Double? }
    struct OWMClouds: Codable { let all: Int }
    struct OWMSys: Codable { let type: Int?, id: Int?, country: String, sunrise: TimeInterval, sunset: TimeInterval }

    func toCurrentWeather() -> CurrentWeather {
        let weather = weather.first ?? OWMWeather(id: 800, main: "Clear", description: "clear sky", icon: "01d")
        let main = self.main
        let wind = self.wind

        let conditionCategory = WeatherCondition.Category(rawValue: weather.main) ?? .clear
        let condition = WeatherCondition(description: weather.description.capitalized, category: conditionCategory)

        let temperature = Measurement(value: main.temp, unit: UnitTemperature.celsius)
        let pressure = Measurement(value: Double(main.pressure), unit: UnitPressure.hectopascals)
        let windSpeed = Measurement(value: wind.speed, unit: UnitSpeed.metersPerSecond)
        let windDirection = Measurement(value: Double(wind.deg), unit: UnitAngle.degrees)
        let windGust = wind.gust.map { Measurement(value: $0, unit: UnitSpeed.metersPerSecond) }
        let windStruct = Wind(speed: windSpeed, direction: windDirection, gust: windGust)

        // Calculate dew point
        let dewPointC = main.temp - ((100 - Double(main.humidity)) / 5)
        let dewPoint = Measurement(value: dewPointC, unit: UnitTemperature.celsius)

        let visibility = Measurement(value: Double(visibility ?? 10000), unit: UnitLength.meters)
        let date = Date(timeIntervalSince1970: dt)

        // Map OWM icon to SF Symbol
        let symbolName = mapIconToSymbol(weather.icon)

        return CurrentWeather(
            temperature: temperature,
            condition: condition,
            humidity: Double(main.humidity) / 100.0,
            pressure: pressure,
            wind: windStruct,
            dewPoint: dewPoint,
            uvIndex: 0, // Not available in current weather
            visibility: visibility,
            date: date,
            symbolName: symbolName
        )
    }

    func mapIconToSymbol(_ icon: String) -> String {
        let base = String(icon.dropLast()) // Remove 'd' or 'n'
        let isNight = icon.hasSuffix("n")

        switch base {
        case "01": return isNight ? "moon.stars.fill" : "sun.max.fill"
        case "02": return isNight ? "cloud.moon.fill" : "cloud.sun.fill"
        case "03": return "cloud.fill"
        case "04": return "cloud.fill"
        case "09": return "cloud.rain.fill"
        case "10": return isNight ? "cloud.moon.rain.fill" : "cloud.sun.rain.fill"
        case "11": return "cloud.bolt.rain.fill"
        case "13": return "cloud.snow.fill"
        case "50": return "cloud.fog.fill"
        default: return "cloud.fill"
        }
    }

    static func mapIconToSymbolStatic(_ icon: String) -> String {
        let base = String(icon.dropLast()) // Remove 'd' or 'n'
        let isNight = icon.hasSuffix("n")

        switch base {
        case "01": return isNight ? "moon.stars.fill" : "sun.max.fill"
        case "02": return isNight ? "cloud.moon.fill" : "cloud.sun.fill"
        case "03": return "cloud.fill"
        case "04": return "cloud.fill"
        case "09": return "cloud.rain.fill"
        case "10": return isNight ? "cloud.moon.rain.fill" : "cloud.sun.rain.fill"
        case "11": return "cloud.bolt.rain.fill"
        case "13": return "cloud.snow.fill"
        case "50": return "cloud.fog.fill"
        default: return "cloud.fill"
        }
    }
}

private struct OWMForecastResponse: Codable {
    let list: [OWMForecastItem]
    let city: OWMCity

    struct OWMForecastItem: Codable {
        let dt: TimeInterval
        let main: OWMMain
        let weather: [OWMWeather]
        let clouds: OWMClouds
        let wind: OWMWind
        let visibility: Int?
        let pop: Double // Probability of precipitation
        let rain: OWMRain?
        let snow: OWMSnow?

        struct OWMMain: Codable { let temp: Double, feels_like: Double, pressure: Int, humidity: Int, temp_min: Double, temp_max: Double }
        struct OWMWeather: Codable { let id: Int, main: String, description: String, icon: String }
        struct OWMClouds: Codable { let all: Int }
        struct OWMWind: Codable { let speed: Double, deg: Int, gust: Double? }
        struct OWMRain: Codable { let threeH: Double?; enum CodingKeys: String, CodingKey { case threeH = "3h" } }
        struct OWMSnow: Codable { let threeH: Double?; enum CodingKeys: String, CodingKey { case threeH = "3h" } }

        func toHourlyWeather() -> HourlyWeather {
            let weather = weather.first ?? OWMWeather(id: 800, main: "Clear", description: "clear sky", icon: "01d")
            let main = self.main
            let wind = self.wind

            let conditionCategory = WeatherCondition.Category(rawValue: weather.main) ?? .clear
            let condition = WeatherCondition(description: weather.description.capitalized, category: conditionCategory)

            let temperature = Measurement(value: main.temp, unit: UnitTemperature.celsius)
            let windSpeed = Measurement(value: wind.speed, unit: UnitSpeed.metersPerSecond)
            let windDirection = Measurement(value: Double(wind.deg), unit: UnitAngle.degrees)
            let windGust = wind.gust.map { Measurement(value: $0, unit: UnitSpeed.metersPerSecond) }
            let windStruct = Wind(speed: windSpeed, direction: windDirection, gust: windGust)

            let rainAmount = rain?.threeH ?? 0
            let snowAmount = snow?.threeH ?? 0
            let precipAmount = Measurement(value: rainAmount + snowAmount, unit: UnitLength.millimeters)

            let date = Date(timeIntervalSince1970: dt)
            let hour = Calendar.current.component(.hour, from: date)
            let isDaylight = hour >= 6 && hour < 20

            let symbolName = OWMCurrentResponse.mapIconToSymbolStatic(weather.icon)

            return HourlyWeather(
                date: date,
                temperature: temperature,
                condition: condition,
                humidity: Double(main.humidity) / 100.0,
                wind: windStruct,
                precipitationChance: pop,
                precipitationAmount: precipAmount,
                symbolName: symbolName,
                isDaylight: isDaylight
            )
        }
    }

    struct OWMCity: Codable { let id: Int, name: String, coord: OWMCoord, country: String, population: Int, timezone: Int, sunrise: TimeInterval, sunset: TimeInterval }
    struct OWMCoord: Codable { let lat: Double, lon: Double }
}

private struct OWMOneCallResponse: Codable {
    let daily: [OWMDailyItem]

    struct OWMDailyItem: Codable {
        let dt: TimeInterval
        let sunrise: TimeInterval
        let sunset: TimeInterval
        let temp: OWMTemp
        let weather: [OWMWeather]
        let humidity: Int
        let wind_speed: Double
        let wind_deg: Int
        let wind_gust: Double?
        let pop: Double
        let rain: Double?
        let snow: Double?
        let uvi: Double

        struct OWMTemp: Codable { let day: Double, min: Double, max: Double, night: Double, eve: Double, morn: Double }
        struct OWMWeather: Codable { let id: Int, main: String, description: String, icon: String }

        func toDailyWeather() -> DailyWeather {
            let weather = weather.first ?? OWMWeather(id: 800, main: "Clear", description: "clear sky", icon: "01d")

            let conditionCategory = WeatherCondition.Category(rawValue: weather.main) ?? .clear
            let condition = WeatherCondition(description: weather.description.capitalized, category: conditionCategory)

            let highTemp = Measurement(value: temp.max, unit: UnitTemperature.celsius)
            let lowTemp = Measurement(value: temp.min, unit: UnitTemperature.celsius)

            let windSpeed = Measurement(value: wind_speed, unit: UnitSpeed.metersPerSecond)
            let windDirection = Measurement(value: Double(wind_deg), unit: UnitAngle.degrees)
            let windGust = wind_gust.map { Measurement(value: $0, unit: UnitSpeed.metersPerSecond) }
            let windStruct = Wind(speed: windSpeed, direction: windDirection, gust: windGust)

            let precipAmount = Measurement(value: (rain ?? 0) + (snow ?? 0), unit: UnitLength.millimeters)

            let date = Date(timeIntervalSince1970: dt)
            let sunrise = Date(timeIntervalSince1970: sunrise)
            let sunset = Date(timeIntervalSince1970: sunset)

            let symbolName = OWMCurrentResponse.mapIconToSymbolStatic(weather.icon)

            return DailyWeather(
                date: date,
                highTemperature: highTemp,
                lowTemperature: lowTemp,
                condition: condition,
                humidity: Double(humidity) / 100.0,
                wind: windStruct,
                precipitationChance: pop,
                precipitationAmount: precipAmount,
                uvIndex: Int(uvi.rounded()),
                sunrise: sunrise,
                sunset: sunset,
                symbolName: symbolName
            )
        }
    }
}

private struct OWMDailyForecastResponse: Codable {
    let list: [OWMDailyForecastItem]

    struct OWMDailyForecastItem: Codable {
        let dt: TimeInterval
        let temp: OWMTemp
        let weather: [OWMWeather]
        let humidity: Int
        let speed: Double
        let deg: Int
        let gust: Double?
        let pop: Double
        let rain: Double?
        let snow: Double?

        struct OWMTemp: Codable { let day: Double, min: Double, max: Double, night: Double, eve: Double, morn: Double }
        struct OWMWeather: Codable { let id: Int, main: String, description: String, icon: String }

        func toDailyWeather() -> DailyWeather {
            let weather = weather.first ?? OWMWeather(id: 800, main: "Clear", description: "clear sky", icon: "01d")

            let conditionCategory = WeatherCondition.Category(rawValue: weather.main) ?? .clear
            let condition = WeatherCondition(description: weather.description.capitalized, category: conditionCategory)

            let highTemp = Measurement(value: temp.max, unit: UnitTemperature.celsius)
            let lowTemp = Measurement(value: temp.min, unit: UnitTemperature.celsius)

            let windSpeed = Measurement(value: speed, unit: UnitSpeed.metersPerSecond)
            let windDirection = Measurement(value: Double(deg), unit: UnitAngle.degrees)
            let windGust = gust.map { Measurement(value: $0, unit: UnitSpeed.metersPerSecond) }
            let windStruct = Wind(speed: windSpeed, direction: windDirection, gust: windGust)

            let precipAmount = Measurement(value: (rain ?? 0) + (snow ?? 0), unit: UnitLength.millimeters)

            let date = Date(timeIntervalSince1970: dt)
            let sunrise = date // Approximate
            let sunset = date.addingTimeInterval(12 * 3600) // Approximate

            let symbolName = OWMCurrentResponse.mapIconToSymbolStatic(weather.icon)

            return DailyWeather(
                date: date,
                highTemperature: highTemp,
                lowTemperature: lowTemp,
                condition: condition,
                humidity: Double(humidity) / 100.0,
                wind: windStruct,
                precipitationChance: pop,
                precipitationAmount: precipAmount,
                uvIndex: 0,
                sunrise: sunrise,
                sunset: sunset,
                symbolName: symbolName
            )
        }
    }
}