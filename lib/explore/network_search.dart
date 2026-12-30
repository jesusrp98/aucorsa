import 'package:aucorsa/common/utils/bus_line_utils.dart';
import 'package:aucorsa/common/utils/bus_stop_utils.dart';

/// Finds stops and lines by any of their words, however they are typed.
abstract final class NetworkSearch {
  static const _maximumStops = 40;

  /// People write "línea 3" as much as "3".
  static const _lineWords = {'linea', 'lineas', 'line', 'lines'};

  static final _stops = {for (final line in BusLineUtils.lines) ...line.stops}
      .where((stopId) => BusStopUtils.resolveName(stopId).isNotEmpty)
      .toList();

  static List<int> stops(
    String query, {
    String? Function(int stopId)? customName,
  }) {
    final words = _split(query);
    if (words.isEmpty) return const [];

    final matches = <(int stopId, int rank)>[];
    for (final stopId in _stops) {
      if (query.trim() == '$stopId') {
        matches.add((stopId, 0));
        continue;
      }
      final names = _split(
        '${customName?.call(stopId) ?? ''} ${BusStopUtils.resolveName(stopId)}',
      );
      if (!words.every((word) => names.any((name) => name.contains(word)))) {
        continue;
      }
      final startsWord = words.every(
        (word) => names.any((name) => name.startsWith(word)),
      );
      matches.add((stopId, startsWord ? 1 : 2));
    }
    matches.sort((a, b) {
      final byRank = a.$2.compareTo(b.$2);
      return byRank != 0
          ? byRank
          : BusStopUtils.resolveName(a.$1)
                .compareTo(BusStopUtils.resolveName(b.$1));
    });
    return [for (final (stopId, _) in matches.take(_maximumStops)) stopId];
  }

  static List<String> lines(String query) {
    final typed = _split(query);
    if (typed.isEmpty) return const [];
    final words = typed.where((word) => !_lineWords.contains(word)).toList();

    return [
      for (final line in BusLineUtils.lines)
        if (normalize(line.id) == words.join() ||
            words.every(
              (word) =>
                  word.length > 2 &&
                  _split(line.name).any((name) => name.startsWith(word)),
            ))
          line.id,
    ];
  }

  /// Nobody types accents while running for the bus.
  static String normalize(String text) {
    const from = 'áàäéèëíìïóòöúùüñç';
    const to = 'aaaeeeiiiooouuunc';
    return String.fromCharCodes([
      for (final rune in text.toLowerCase().runes)
        switch (from.indexOf(String.fromCharCode(rune))) {
          -1 => rune,
          final index => to.codeUnitAt(index),
        },
    ]);
  }

  static List<String> _split(String text) =>
      normalize(text)
          .split(RegExp('[^a-z0-9]+'))
          .where((word) => word.isNotEmpty)
          .toList();
}
