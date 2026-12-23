// The weather parts of the conditions form, shared by a round (record_screen.dart) and a final (finals_screen.dart).
// Port of the Weather button of both forms and `WeatherLine` in Packages/TrapApp/Sources/TrapApp/RecordScreen.swift.

import 'package:material_ui/material_ui.dart';
import 'package:trap_design/trap_design.dart';

import '../weather_model.dart';
import 'shared_views.dart';

/// The Weather button: fills the conditions from the phone's position (Swift: `Label("Weather", systemImage:
/// "location")`). The first tap asks for location.
class WeatherButton extends StatelessWidget {
  /// The button of the form [name] ("record", "finals"), the first part of its key.
  const WeatherButton({super.key, required this.name, required this.onPressed});

  /// The form it stands in.
  final String name;

  /// Starts the fill; not called while one is running.
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final bw = BW.of(context);
    return ListenableBuilder(
      listenable: app.weather,
      builder: (context, _) {
        final fetching = app.weather.state is WeatherFetching;
        return BWPressable(
          key: ValueKey('$name.weather'),
          semanticLabel: 'Weather',
          semanticHint: fetching ? 'Getting the weather' : 'Fill the conditions from your location',
          onPressed: fetching ? null : onPressed,
          builder: (context, pressed) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.near_me_outlined, color: fetching ? bw.textMuted : bw.tint, size: BWMetrics.s4),
              const SizedBox(width: BWMetrics.s1),
              Text(
                'Weather',
                style: BWFont.secondary.copyWith(color: fetching ? bw.textMuted : bw.tint, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// "Getting the weather…", the summary, or why it failed: a line of text, never a dialog.
class WeatherLine extends StatelessWidget {
  /// The line for the round or final [id], in the form [name].
  const WeatherLine({super.key, required this.id, required this.name});

  /// The round or final whose conditions stand below.
  final String id;

  /// The form it stands in.
  final String name;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final bw = BW.of(context);
    return ListenableBuilder(
      listenable: app.weather,
      builder: (context, _) {
        final (text, color) = switch (app.weather.stateFor(id)) {
          WeatherIdle() => (null, bw.textMuted),
          WeatherFetching() => ('Getting the weather…', bw.textMuted),
          WeatherFilled(:final line) => (line, bw.textSecondary),
          WeatherFailed(:final line) => (line, bw.danger.foreground),
        };
        if (text == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: BWMetrics.s2),
          child: Semantics(
            liveRegion: true,
            child: Text(
              text,
              key: ValueKey('$name.weatherLine'),
              style: BWFont.note.copyWith(color: color),
            ),
          ),
        );
      },
    );
  }
}

/// "Weather data by Open-Meteo.com", under the Weather button (licence requirement).
class WeatherCredit extends StatelessWidget {
  /// The credit in the form [name].
  const WeatherCredit({super.key, required this.name});

  /// The form it stands in.
  final String name;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: BWMetrics.s2),
    child: Text(
      WeatherModel.attribution,
      key: ValueKey('$name.weatherCredit'),
      style: BWFont.note.copyWith(color: BW.of(context).textMuted),
    ),
  );
}
