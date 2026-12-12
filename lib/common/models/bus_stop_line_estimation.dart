import 'package:aucorsa/common/utils/bus_line_utils.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart';

/// How full AUCORSA reports a bus to be, from its door passenger counters.
///
/// The website shows one of `occ1.png` to `occ4.png`; `occ0.png` means it has
/// no reading, which is kept as a `null` occupancy rather than a level.
enum BusOccupancy {
  low,
  medium,
  high,
  veryHigh;

  static final _iconRegExp = RegExp(r'occ(\d)\.png');

  /// Reads the level from the icon AUCORSA uses, not from its `alt` text,
  /// which has only been seen for the lower levels.
  static BusOccupancy? fromIconUrl(String? url) {
    final level = int.tryParse(
      _iconRegExp.firstMatch(url ?? '')?.group(1) ?? '',
    );
    if (level == null || level < 1 || level > values.length) return null;

    return values[level - 1];
  }
}

class BusStopLineEstimation implements Comparable<BusStopLineEstimation> {
  static final estimationTimeRegExp = RegExp('^([0-9]*)');

  final String lineId;
  final List<Duration> estimations;

  /// How full the next bus is. AUCORSA only reports it for the first bus.
  final BusOccupancy? occupancy;

  const new({required this.lineId, required this.estimations, this.occupancy});

  /// Parse the HTML response from the API
  /// and return a list of [BusStopLineEstimation].
  ///
  /// This implementation is directly tied to the HTML file returned by the API.
  static List<BusStopLineEstimation> fromHtml(String rawDocument) {
    final containers = parse(rawDocument).querySelectorAll('.ppp-container');

    final estimationList = <BusStopLineEstimation>[];

    for (final container in containers) {
      final line = container.querySelector('.ppp-line-number')!.text;
      final estimations = container.querySelectorAll('.ppp-estimation');

      estimationList.add(
        BusStopLineEstimation(
          lineId: line,
          estimations: [
            for (final estimation in estimations)
              _parseDuration(estimation.querySelector('strong')!.text),
          ],
          occupancy: _parseOccupancy(estimations),
        ),
      );
    }

    return estimationList..sort();
  }

  static BusOccupancy? _parseOccupancy(List<Element> estimations) {
    if (estimations.isEmpty) return null;

    return BusOccupancy.fromIconUrl(
      estimations.first.querySelector('img.imgocupationbus')?.attributes['src'],
    );
  }

  static Duration _parseDuration(String data) {
    final parsedMinutes = int.tryParse(
      estimationTimeRegExp.firstMatch(data)!.group(1)!,
    );

    if (parsedMinutes != null) {
      return Duration(minutes: parsedMinutes);
    }

    return Duration.zero;
  }

  @override
  int compareTo(BusStopLineEstimation other) => BusLineUtils.getLineIndex(
    lineId,
  ).compareTo(BusLineUtils.getLineIndex(other.lineId));
}
