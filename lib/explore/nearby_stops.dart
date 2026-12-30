import 'package:aucorsa/common/utils/bus_line_utils.dart';
import 'package:aucorsa/common/utils/bus_stop_utils.dart';
import 'package:latlong2/latlong.dart';

/// The stops the user can walk to.
abstract final class NearbyStops {
  static const _maximumDistance = 1000.0;

  /// Metres per second in a straight line, slow enough to make up for the
  /// corners.
  static const _walkingSpeed = 1.15;

  static const _distance = Distance(roundResult: false);

  static final _stops = {for (final line in BusLineUtils.lines) ...line.stops}
      .map(BusStopUtils.resolveCoordinates)
      .nonNulls
      .toList();

  /// Up to [limit] stops and the minutes it takes to walk there, closest first.
  static List<(int stopId, int minutes)> around(
    LatLng position, {
    required int limit,
  }) {
    final stops = [
      for (final MapEntry(key: stopId, value: point) in _stops)
        if (_distance(position, point) case final metres
            when metres <= _maximumDistance)
          (stopId, metres),
    ]..sort((a, b) => a.$2.compareTo(b.$2));

    return [
      for (final (stopId, metres) in stops.take(limit))
        (stopId, (metres / _walkingSpeed / 60).ceil()),
    ];
  }
}
