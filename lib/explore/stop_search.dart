import 'package:aucorsa/common/utils/bus_line_utils.dart';
import 'package:aucorsa/common/utils/bus_stop_utils.dart';

/// Finds stops by any part of their name, their number or the name the user
/// gave them.
abstract final class StopSearch {
  static final _stops = {for (final line in BusLineUtils.lines) ...line.stops}
      .toList();

  /// The stops that match [query], in the order the lines go through them but
  /// for the ones the user named so, which go first.
  static List<int> find(
    String query, {
    String? Function(int stopId)? customName,
  }) {
    final text = query.toLowerCase().trim();
    if (text.isEmpty) return const [];

    final named = {
      for (final stopId in _stops)
        if (customName?.call(stopId)?.toLowerCase().contains(text) ?? false)
          stopId,
    };

    return [
      ...named,
      for (final stopId in _stops)
        if (!named.contains(stopId) &&
            (BusStopUtils.resolveName(stopId).toLowerCase().contains(text) ||
                '$stopId'.contains(text)))
          stopId,
    ];
  }
}
