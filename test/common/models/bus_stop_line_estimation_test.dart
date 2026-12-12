import 'dart:io';

import 'package:aucorsa/common/models/bus_stop_line_estimation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Captured from the live endpoint and shared with the AucorsaKit and backend
/// parser tests.
String _fixture(String name) =>
    File('ios/AucorsaKit/Tests/AucorsaKitTests/Fixtures/$name.html')
        .readAsStringSync();

String _line(String id, {String? occupancyIcon}) => [
  '<div class="ppp-container"><div class="ppp-label">',
  '<div class="ppp-line-number" style="x">$id</div></div>',
  '<div class="ppp-estimations"><div class="ppp-estimation">',
  '<span>Pr&oacute;ximo: <strong>4 minutos</strong></span>',
  if (occupancyIcon != null)
    '<div><img class="imgocupationbus" src="https://aucorsa.es/x/$occupancyIcon" alt="?"></div>',
  '</div><div class="ppp-estimation">',
  '<span>Siguiente: <strong>20 minutos</strong></span></div></div></div>',
].join();

void main() {
  group('BusStopLineEstimation.fromHtml', () {
    test('reads the occupancy AUCORSA reports for the first bus', () {
      final estimations = BusStopLineEstimation.fromHtml(
        _fixture('estimations_populated'),
      );

      expect(estimations.map((line) => line.lineId), ['1', '2']);
      expect(
        estimations.map((line) => line.occupancy),
        everyElement(BusOccupancy.low),
      );
      expect(estimations.first.estimations, const [
        Duration(minutes: 12),
        Duration(minutes: 32),
      ]);
    });

    test('maps every icon level, and occ0 means no reading', () {
      BusOccupancy? parse(String icon) =>
          BusStopLineEstimation.fromHtml(_line('3', occupancyIcon: icon))
              .single
              .occupancy;

      expect(parse('occ0.png'), isNull);
      expect(parse('occ1.png'), BusOccupancy.low);
      expect(parse('occ2.png'), BusOccupancy.medium);
      expect(parse('occ3.png'), BusOccupancy.high);
      expect(parse('occ4.png'), BusOccupancy.veryHigh);
      expect(parse('occ5.png'), isNull);
    });

    test('a line without an occupancy icon has no occupancy', () {
      final line = BusStopLineEstimation.fromHtml(_line('3')).single;

      expect(line.occupancy, isNull);
      expect(line.estimations, hasLength(2));
    });
  });
}
