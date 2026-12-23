/// The optional conditions a round and a final both carry: typed by the shooter or filled by the weather service.
public protocol WeatherConditions {
    /// `Sky` raw value, empty when not given.
    var sky: String { get set }
    /// `Wind` raw value, empty when not given.
    var wind: String { get set }
    /// °C.
    var temperature: Double? { get set }
    /// Percent.
    var humidity: Double? { get set }
}

extension Round: WeatherConditions {}
extension FinalsRound: WeatherConditions {}
