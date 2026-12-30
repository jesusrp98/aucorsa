import 'package:aucorsa/common/utils/bus_stop_utils.dart';
import 'package:aucorsa/explore/nearby_stops.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('gives the closest stops first', () {
    final position = BusStopUtils.resolveCoordinates(145)!.value;
    final stops = NearbyStops.around(position, limit: 3);
    double distanceTo(int stopId) => const Distance(roundResult: false)(
      position,
      BusStopUtils.resolveCoordinates(stopId)!.value,
    );

    expect(stops, hasLength(3));
    expect(stops.first, 145);
    expect(distanceTo(stops[1]), lessThanOrEqualTo(distanceTo(stops[2])));
  });

  test('gives nothing out of the city', () {
    expect(
      NearbyStops.around(const LatLng(40.4168, -3.7038), limit: 3),
      isEmpty,
    );
  });
}
