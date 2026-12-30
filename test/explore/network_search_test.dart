import 'package:aucorsa/common/utils/bus_line_utils.dart';
import 'package:aucorsa/common/utils/bus_stop_utils.dart';
import 'package:aucorsa/explore/network_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<String> names(String query) => [
    for (final stopId in NetworkSearch.stops(query))
      BusStopUtils.resolveName(stopId),
  ];

  test('finds stops without accents, in any order and half typed', () {
    expect(names('fatima').first, 'Fátima');
    expect(names('barca calder'), contains('Calderón de la Barca'));
    expect(names('   '), isEmpty);
    expect(names('zzzz'), isEmpty);
  });

  test('finds stops by number and by the name the user gave them', () {
    expect(NetworkSearch.stops('145').first, 145);
    expect(
      NetworkSearch.stops(
        'dentista',
        customName: (stopId) => stopId == 145 ? 'El dentista' : null,
      ),
      [145],
    );
  });

  test('finds lines by number and by where they go', () {
    expect(NetworkSearch.lines('3'), ['3']);
    expect(NetworkSearch.lines('n1'), ['N1']);
    expect(NetworkSearch.lines('fuensanta'), contains('3'));
    expect(NetworkSearch.lines('de'), isEmpty);
    expect(NetworkSearch.lines('línea 3'), ['3']);
    expect(NetworkSearch.lines('Línea'), hasLength(BusLineUtils.lines.length));
  });

  test('every line can be found by its number', () {
    for (final line in BusLineUtils.lines) {
      expect(NetworkSearch.lines(line.id), contains(line.id));
    }
  });
}
