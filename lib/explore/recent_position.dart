import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Where the user is, only when it is good enough to tell the stops around.
///
/// Assumes that the app is allowed to know.
abstract final class RecentPosition {
  static const _maximumAge = Duration(minutes: 5);

  /// In metres. Further than this, the closest stops would be a guess.
  static const _maximumError = 200.0;

  /// For all the attempts together.
  static const _timeLimit = Duration(seconds: 10);

  /// The first fixes after a while tend to come from the phone masts.
  static const _attempts = 3;
  static const _pause = Duration(seconds: 1);

  /// The one the device already has, if it is not an old one.
  static Future<LatLng?> known() async {
    try {
      final position = await Geolocator.getLastKnownPosition();
      if (position == null || !_isPrecise(position)) return null;

      final age = DateTime.now().difference(position.timestamp);
      return age <= _maximumAge ? _toLatLng(position) : null;
    } on Exception {
      return null;
    }
  }

  /// A new one, or null if it does not come in time.
  static Future<LatLng?> current() async {
    final elapsed = Stopwatch()..start();
    try {
      for (var attempt = 1; attempt <= _attempts; attempt++) {
        final position = await Geolocator.getCurrentPosition(
          locationSettings: LocationSettings(
            timeLimit: _timeLimit - elapsed.elapsed,
          ),
        );
        if (_isPrecise(position)) return _toLatLng(position);
        if (attempt < _attempts) await Future<void>.delayed(_pause);
      }
    } on Exception {
      // Off, not allowed any more or out of time.
    }
    return null;
  }

  static bool _isPrecise(Position position) =>
      position.accuracy <= _maximumError;

  static LatLng _toLatLng(Position position) =>
      LatLng(position.latitude, position.longitude);
}
