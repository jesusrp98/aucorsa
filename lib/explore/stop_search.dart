import 'package:aucorsa/common/utils/bus_line_utils.dart';
import 'package:aucorsa/common/utils/bus_stop_utils.dart';

/// Finds stops by any part of their name or number.
abstract final class StopSearch {
  static final _stops = {for (final line in BusLineUtils.lines) ...line.stops}
      .toList();

  /// The stops that match [query], in the order the lines go through them.
  static List<int> find(String query) {
    final text = query.toLowerCase().trim();
    if (text.isEmpty) return const [];

    return [
      for (final stopId in _stops)
        if (BusStopUtils.resolveName(stopId).toLowerCase().contains(text) ||
            '$stopId'.contains(text))
          stopId,
    ];
  }
}
