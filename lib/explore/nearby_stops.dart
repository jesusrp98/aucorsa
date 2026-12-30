import 'package:aucorsa/common/utils/bus_line_utils.dart';
import 'package:aucorsa/common/utils/bus_stop_utils.dart';
import 'package:latlong2/latlong.dart';

/// The stops the user can walk to.
abstract final class NearbyStops {
  /// In metres.
  static const _maximumDistance = 1000.0;

  static const _distance = Distance(roundResult: false);

  static final _stops = {for (final line in BusLineUtils.lines) ...line.stops}
      .map(BusStopUtils.resolveCoordinates)
      .nonNulls
      .toList();

  /// Up to [limit] stops, closest first.
  static List<int> around(LatLng position, {required int limit}) {
    final stops = [
      for (final MapEntry(key: stopId, value: point) in _stops)
        if (_distance(position, point) case final metres
            when metres <= _maximumDistance)
          (stopId, metres),
    ]..sort((a, b) => a.$2.compareTo(b.$2));

    return [for (final (stopId, _) in stops.take(limit)) stopId];
  }
}
