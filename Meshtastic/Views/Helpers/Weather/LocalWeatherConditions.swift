import SwiftUI
import MapKit
import OSLog

#if os(iOS) && !targetEnvironment(macCatalyst)
#if !MESHTASTIC_IOS15
import WeatherKit
#endif
#endif

#if MESHTASTIC_IOS15
extension Wind {
	var compassDirection: CompassDirection {
		let directions = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
		let index = Int((direction.value + 11.25) / 22.5) % 16
		return CompassDirection(rawValue: directions[index]) ?? .N
	}
}
#endif

struct LocalWeatherConditions: View {
	@State var location: CLLocation?
	/// Weather
	/// The current weather condition for the city.
	@State private var conditionDescription: String = "??"
	@State private var temperature: String = ""
	@State private var dewPoint: String = ""
	@State private var humidity: Int?
	@State private var pressure: Measurement<UnitPressure>?
	@State private var windSpeed: String = ""
	@State private var windGust: String = ""
	@State private var windDirection: Measurement<UnitAngle>?
	@State private var windCompassDirection: String = ""
	@State private var symbolName: String = "cloud.fill"
	@State private var attributionLink: URL?
	@State private var attributionLogo: URL?
	@Environment(\.colorScheme) var colorScheme: ColorScheme
	@Environment(\.horizontalSizeClass) private var horizontalSizeClass

	var body: some View {
		if location != nil {
			VStack(alignment: .center) {
				// Column count from the size class so this view sizes to its content. A root
				// GeometryReader is greedy (reports no intrinsic height), which forced the parent
				// to feed a measured height back in — a layout feedback loop that pinned the CPU.
				let columns = horizontalSizeClass == .regular ? 4 : 2
				let gridItemLayout = Array(repeating: GridItem(.flexible(), spacing: 20), count: columns)

				LazyVGrid(columns: gridItemLayout) {
					WeatherConditionsCompactWidget(temperature: temperature, symbolName: symbolName, description: conditionDescription.uppercased())
						.padding(.bottom, columns == 2 ? 10 : 0)
					HumidityCompactWidget(humidity: humidity ?? 0, dewPoint: dewPoint)
						.padding(.bottom, columns == 2 ? 10 : 0)
					PressureCompactWidget(pressure: pressure?.value.formatted(.number.precision(.fractionLength(2))) ?? "--", unit: pressure?.unit.symbol ?? "??", low: pressure?.value ?? 0.0 <= 1009.144)
					WindCompactWidget(speed: windSpeed, gust: windGust, direction: windCompassDirection)
				}

				HStack {
					AsyncImage(url: attributionLogo) { image in
						image
							.resizable()
							.scaledToFit()
						    .frame(height: 10)
					} placeholder: {
						ProgressView()
#if !MESHTASTIC_IOS15
							.ifAvailable(.init(iOS: 16, macOS: 13)) { view in
								view.controlSize(.mini)
							}
#endif
					}
					Link("Other data sources", destination: attributionLink ?? URL(string: "https://weather-data.apple.com/legal-attribution.html")!)
						.font(.caption2)
				}
				.offset(y: -2)
				.padding(.bottom, -15)
			}
			.task {
				await fetchWeather()
			}
		}
	}

	private func fetchWeather() async {
		do {
			if location != nil {
				let weather = try await WeatherService.shared.currentWeather(for: location!)
				let numFormatter = NumberFormatter()
				let measurementFormatter = MeasurementFormatter()
				numFormatter.maximumFractionDigits = 0
				measurementFormatter.numberFormatter = numFormatter
				measurementFormatter.unitStyle = .short
				measurementFormatter.locale = Locale.current
				conditionDescription = weather.condition.description
				temperature = measurementFormatter.string(from: weather.temperature)
				dewPoint = measurementFormatter.string(from: weather.dewPoint)
				humidity = Int(weather.humidity * 100)
				pressure = weather.pressure
				windSpeed = measurementFormatter.string(from: weather.wind.speed)
				windGust = weather.wind.gust.map { measurementFormatter.string(from: $0) } ?? ""
				windDirection = weather.wind.direction
				windCompassDirection = weather.wind.compassDirection.description
				symbolName = weather.symbolName
				let attribution = try await WeatherService.shared.attribution()
				attributionLink = attribution.legalPageURL
				attributionLogo = colorScheme == .light ? attribution.combinedMarkLightURL : attribution.combinedMarkDarkURL
			}
		} catch {
			Logger.services.error("Could not gather weather information: \(error.localizedDescription, privacy: .public)")
			conditionDescription = "Clear"
			symbolName = "cloud.fill"
		}
	}
}

/// Magnus Formula
func calculateDewPoint(temp: Float, relativeHumidity: Float, convertToLocale: Bool = true) -> Double {
	let a: Float = 17.27
	let b: Float = 237.7
	let alpha = ((a * temp) / (b + temp)) + log(relativeHumidity / 100.0)
	let dewPoint = (b * alpha) / (a - alpha)
	let dewPointUnit = Measurement<UnitTemperature>(value: Double(dewPoint), unit: .celsius)
	
	if !convertToLocale {
		return Double(dewPoint)
	}
	
	// Otherwise convert to locale units, default behavior
	let locale = NSLocale.current as NSLocale
	let localeUnit = locale.object(forKey: NSLocale.Key(rawValue: "kCFLocaleTemperatureUnitKey"))
	var format: UnitTemperature = .celsius

	if (localeUnit as? String) == "Fahrenheit" {
		format = .fahrenheit
	}
	return dewPointUnit.converted(to: format).value
}

#Preview {
	LocalWeatherConditions(location: CLLocation(latitude: 47.6062, longitude: -122.3321))
}
