// The interface half of Packages/TrapWeather/Sources/TrapWeather/LocationOnce.swift. The Android half (Kotlin
// `LocationManager`, coarse location, asked at the first weather action) is `ChannelLocation` in trap_platform, so
// no Android code lives here (fixed decision 9).

/// A position on the earth.
final class Coordinates {
  /// [latitude], [longitude] in degrees.
  const Coordinates(this.latitude, this.longitude);

  /// Degrees north.
  final double latitude;

  /// Degrees east.
  final double longitude;
}

/// One location, once per round, kilometre accuracy, 25 s limit (the port of 7.0.7's `LocationFetcher`).
/// Permission is asked the first time the shooter, or the automatic fill, wants the weather. Throws a
/// `WeatherError`: `locationDenied`, `locationUnavailable` or `timeout`.
abstract interface class LocationOnce {
  /// True when the shooter refused location for this app.
  Future<bool> get isDenied;

  /// The phone's position, asking for permission first if it was never asked.
  Future<Coordinates> fetch({Duration timeout = const Duration(seconds: 25)});
}
