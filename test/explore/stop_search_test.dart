import 'package:aucorsa/common/utils/bus_line_utils.dart';
import 'package:aucorsa/common/utils/bus_stop_utils.dart';
import 'package:aucorsa/explore/stop_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('finds stops by any part of their name', () {
    expect(
      StopSearch.find(' FÁTI ').map(BusStopUtils.resolveName),
      everyElement(contains('Fáti')),
    );
    expect(StopSearch.find(' FÁTI '), isNotEmpty);
    expect(StopSearch.find('zzzz'), isEmpty);
    expect(StopSearch.find('  '), isEmpty);
  });

  test('finds stops by any part of their number', () {
    expect(StopSearch.find('14'), containsAll([14, 145, 141]));
  });

  test('finds first the stops the user named so', () {
    String? customName(int stopId) => stopId == 145 ? 'Mi Casa' : null;

    expect(StopSearch.find('casa', customName: customName).first, 145);
    expect(
      StopSearch.find('casa', customName: customName).skip(1),
      StopSearch.find('casa'),
    );
    // Once, though both of its names match.
    final name = BusStopUtils.resolveName(145);
    expect(
      StopSearch.find(name, customName: (_) => name).toSet().length,
      StopSearch.find(name, customName: (_) => name).length,
    );
  });

  test('keeps the order of the lines and leaves nothing out', () {
    final stops = [
      for (final stopId in {
        for (final line in BusLineUtils.lines) ...line.stops,
      })
        if (BusStopUtils.resolveName(stopId).toLowerCase().contains('a'))
          stopId,
    ];
    expect(StopSearch.find('a'), stops);
  });
}
