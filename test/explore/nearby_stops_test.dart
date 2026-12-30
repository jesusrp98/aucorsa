import 'package:aucorsa/common/utils/bus_stop_utils.dart';
import 'package:aucorsa/explore/nearby_stops.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('gives the closest stops first', () {
    final stops = NearbyStops.around(
      BusStopUtils.resolveCoordinates(145)!.value,
      limit: 3,
    );

    expect(stops, hasLength(3));
    expect(stops.first, (145, 0));
    expect(stops[1].$2, lessThanOrEqualTo(stops[2].$2));
  });

  test('gives nothing out of the city', () {
    expect(
      NearbyStops.around(const LatLng(40.4168, -3.7038), limit: 3),
      isEmpty,
    );
  });
}
