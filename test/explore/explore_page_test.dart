import 'dart:async';

import 'package:aucorsa/bus_lines/pages/bus_line_page.dart';
import 'package:aucorsa/common/cubits/bus_service_cubit.dart';
import 'package:aucorsa/common/cubits/bus_stop_custom_data_cubit.dart';
import 'package:aucorsa/common/models/bus_stop_line_estimation.dart';
import 'package:aucorsa/common/utils/aucorsa_router.dart';
import 'package:aucorsa/common/utils/aucorsa_theme.dart';
import 'package:aucorsa/common/widgets/bus_line_tile.dart';
import 'package:aucorsa/common/widgets/bus_stop_tile.dart';
import 'package:aucorsa/common/widgets/lucky_navigation_bar.dart';
import 'package:aucorsa/explore/explore_page.dart';
import 'package:aucorsa/l10n/app_localizations.dart';
import 'package:aucorsa/live_activity/live_activity_cubit.dart';
import 'package:aucorsa/stops/cubits/favorite_stops_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('is the last tab and has every line without a location', (
    tester,
  ) async {
    await _launch(tester);

    expect(find.byType(ExplorePage), findsOneWidget);
    final bar = tester.widget<LuckyNavigationBar>(
      find.byType(LuckyNavigationBar),
    );
    expect(bar.selectedIndex, bar.destinations.length - 1);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(find.text('Busca una parada'), findsOneWidget);
    expect(find.text('Cerca de ti'), findsNothing);
    expect(find.text('Fátima - Tendillas').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the lines follow the three closest stops', (tester) async {
    await _launch(tester, isLocated: true);

    expect(find.text('Cerca de ti'), findsOneWidget);
    expect(find.byType(BusStopTile), findsNWidgets(3));
    expect(find.text('Fátima - Tendillas').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a line has the same room on every side and opens on top', (
    tester,
  ) async {
    await _launch(tester);
    final line = find.ancestor(
      of: find.text('Fátima - Tendillas'),
      matching: find.byType(BusLineTile),
    );
    final badge = find.descendant(
      of: line,
      matching: find.byType(CircleAvatar),
    );
    final room = tester.getRect(badge).topLeft - tester.getRect(line).topLeft;
    expect(room, const Offset(16, 16));
    expect(tester.getRect(line).bottom - tester.getRect(badge).bottom, 16);

    await tester.tap(line);
    await tester.pumpAndSettle();
    expect(find.byType(BusLinePage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the titles are in line with the tiles', (tester) async {
    await _launch(tester, isLocated: true);
    final nearby = tester.getRect(find.text('Cerca de ti'));
    final lines = tester.getRect(find.text('Líneas'));
    final icon = tester.getRect(
      find
          .ancestor(
            of: find.byIcon(Symbols.directions_bus_rounded).first,
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    expect(nearby.left, icon.left);
    expect(lines.left, icon.left);

    final bar = tester.getRect(find.byType(SearchBar));
    final stops = find.byType(BusStopTile);
    expect(nearby.top - bar.bottom, 24);
    expect(tester.getRect(stops.first).top - nearby.bottom, 12);
    expect(lines.top - tester.getRect(stops.last).bottom, 24);
  });

  testWidgets('the page scrolls under the search bar', (tester) async {
    await _launch(tester);
    final title = find.text('Líneas');
    final bar = tester.getRect(find.byType(SearchBar));
    expect(tester.getRect(title).top, greaterThan(bar.bottom));

    await tester.drag(find.byType(ListView), const Offset(0, -60));
    await tester.pumpAndSettle();
    expect(tester.getRect(title).overlaps(bar), isTrue);
    expect(tester.getRect(find.byType(SearchBar)), bar);
    expect(find.byType(SearchBar).hitTestable(), findsOneWidget);
  });

  testWidgets('searching only gives stops', (tester) async {
    await _launch(tester, isLocated: true);
    await tester.enterText(find.byType(TextField), 'a');
    await tester.pumpAndSettle();

    // Just the name of the other tab: the results need no title.
    expect(find.text('Paradas'), findsOneWidget);
    expect(find.text('Líneas'), findsNothing);
    expect(find.text('Cerca de ti'), findsNothing);
    expect(find.byType(BusLineTile).hitTestable(), findsNothing);
    // Only the ones on the screen, out of hundreds.
    expect(tester.widgetList(find.byType(BusStopTile)).length, lessThan(30));
    expect(tester.takeException(), isNull);
  });

  testWidgets('finds a stop by the name the user gave it', (tester) async {
    await _launch(tester);
    tester
        .element(find.byType(ExplorePage))
        .read<BusStopCustomDataCubit>()
        .set(stopId: 145, name: 'Casa');
    await tester.enterText(find.byType(TextField), 'casa');
    await tester.pumpAndSettle();

    final first = tester.widget<BusStopTile>(find.byType(BusStopTile).first);
    expect(first.stopId, 145);
    expect(find.text('Casa').hitTestable(), findsOneWidget);
  });

  testWidgets('goes on under the keyboard and scrolls clear of it', (
    tester,
  ) async {
    await _launch(tester);
    tester.view.viewInsets = FakeViewPadding(
      bottom: 300 * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(ListView)).bottom, 932);

    final suggestions = tester.widget<ListView>(find.byType(ListView));
    expect(suggestions.padding!.resolve(TextDirection.ltr).bottom, 324);

    await tester.enterText(find.byType(TextField), 'a');
    await tester.pumpAndSettle();
    final results = find.byType(CustomScrollView);
    expect(tester.getRect(results).bottom, 932);
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: results, matching: find.byType(Scrollable)).first,
        )
        .position;
    // Lazy lists only guess their length until the end is built.
    while (position.pixels < position.maxScrollExtent) {
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
    }
    expect(
      tester.getRect(find.byType(BusStopTile).last).bottom,
      lessThanOrEqualTo(932 - 300),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a stop shows its buses where it is found', (tester) async {
    await _launch(tester);
    await tester.enterText(find.byType(TextField), 'fátima');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fátima').first);
    await tester.pumpAndSettle();

    expect(find.byType(ExplorePage), findsOneWidget);
    expect(find.text('Favorito').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('says so when nothing is found', (tester) async {
    await _launch(tester);
    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pumpAndSettle();
    expect(
      find.text('No encuentro ninguna parada con ese nombre'),
      findsOneWidget,
    );
  });

  testWidgets('an old position is not shown, even if no other comes', (
    tester,
  ) async {
    await _launch(
      tester,
      location: _Geolocator(known: _position(age: const Duration(hours: 2))),
    );
    expect(find.byType(BusStopTile), findsNothing);
    expect(find.text('Cerca de ti'), findsOneWidget);

    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.text('Cerca de ti'), findsNothing);
    expect(find.text('Fátima - Tendillas').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a recent position is shown while a new one comes', (
    tester,
  ) async {
    await _launch(
      tester,
      location: _Geolocator(known: _position(age: const Duration(minutes: 1))),
    );
    expect(find.byType(BusStopTile), findsNWidgets(3));

    // And stays if it never does.
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.byType(BusStopTile), findsNWidgets(3));
  });

  testWidgets('the lines stay where they are when the stops arrive', (
    tester,
  ) async {
    for (final scale in [1.0, 1.2]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final location = _Geolocator();
      await _launch(tester, location: location);
      final lines = tester.getRect(find.text('Líneas'));
      expect(find.byType(BusStopTile), findsNothing);

      location.answer(_position());
      await tester.pump();
      await tester.pump();
      expect(find.byType(BusStopTile), findsNWidgets(3));
      expect(tester.getRect(find.text('Líneas')), lines);
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text('Líneas')), lines);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('the room of the stops closes little by little', (tester) async {
    final location = _Geolocator();
    await _launch(tester, location: location);
    final before = tester.getRect(find.text('Líneas')).top;

    location.fail();
    await tester.pump();
    await tester.pump();
    expect(tester.getRect(find.text('Líneas')).top, before);
    await tester.pump(const Duration(milliseconds: 150));
    final during = tester.getRect(find.text('Líneas')).top;
    await tester.pumpAndSettle();
    final after = tester.getRect(find.text('Líneas')).top;
    expect(during, lessThan(before));
    expect(during, greaterThan(after));
    expect(find.text('Cerca de ti'), findsNothing);
  });

  testWidgets('a position with a large error does not count', (tester) async {
    final location = _Geolocator(known: _position(accuracy: 3000))
      ..answer(_position(accuracy: 3000));
    await _launch(tester, location: location);
    expect(find.byType(BusStopTile), findsNothing);

    // A better one may follow.
    location
      ..forget()
      ..answer(_position());
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(BusStopTile), findsNWidgets(3));
  });

  testWidgets('gives up when every position has a large error', (tester) async {
    final location = _Geolocator()..answer(_position(accuracy: 3000));
    await _launch(tester, location: location);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(location.requests, 3);
    expect(find.text('Cerca de ti'), findsNothing);
  });

  testWidgets('the stops go when the location is not allowed any more', (
    tester,
  ) async {
    final location = _Geolocator()..answer(_position());
    await _launch(tester, location: location);
    expect(find.byType(BusStopTile), findsNWidgets(3));

    location.isAllowed = false;
    _resume(tester);
    await tester.pumpAndSettle();
    expect(find.byType(BusStopTile), findsNothing);
    expect(find.text('Cerca de ti'), findsNothing);
  });

  testWidgets('follows the user, and only the last time it asked', (
    tester,
  ) async {
    final location = _Geolocator()..answer(_position());
    await _launch(tester, location: location);
    final before = _nearby(tester);

    location.forget();
    _resume(tester);
    await tester.pump();
    final late = location._fix;
    location
      ..forget()
      ..answer(_position(latitude: 37.8916, longitude: -4.7897));
    _resume(tester);
    await tester.pumpAndSettle();
    final after = _nearby(tester);
    expect(after, hasLength(3));
    expect(after, isNot(before));

    late.complete(_position());
    await tester.pumpAndSettle();
    expect(_nearby(tester), after);
  });

  testWidgets('the keyboard does not come back after a line', (tester) async {
    await _launch(tester);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);

    await tester.tap(find.text('Fátima - Tendillas'));
    await tester.pumpAndSettle();
    expect(find.byType(BusLinePage), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);

    Navigator.of(tester.element(find.byType(BusLinePage))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(BusLinePage), findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('another query starts from its first stop', (tester) async {
    await _launch(tester);
    await tester.enterText(find.byType(TextField), 'a');
    await tester.pumpAndSettle();
    final top = tester.getRect(find.byType(BusStopTile).first).top;
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'av');
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(BusStopTile).first).top, top);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the titles keep clear of the notch, like the tiles', (
    tester,
  ) async {
    tester.view.padding = FakeViewPadding(
      left: 59 * tester.view.devicePixelRatio,
      right: 59 * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetPadding);
    await _launch(tester, size: const Size(932, 430));
    final badge = find
        .descendant(
          of: find.byType(BusLineTile),
          matching: find.byType(CircleAvatar),
        )
        .first;
    expect(tester.getRect(find.text('Líneas')).left, 59 + 16);
    expect(tester.getRect(badge).left, 59 + 16);
  });

  testWidgets('the search bar is as wide as a tablet', (tester) async {
    await _launch(tester, size: const Size(1366, 1024));
    final bar = tester.getRect(find.byType(SearchBar));
    expect(bar.left, 16);
    expect(bar.right, 1366 - 16);
    expect(bar.height, 56);
  });
}

/// Goes to the background and comes back.
void _resume(WidgetTester tester) {
  const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ].forEach(tester.binding.handleAppLifecycleStateChanged);
}

List<int> _nearby(WidgetTester tester) => [
  for (final tile in tester.widgetList<BusStopTile>(find.byType(BusStopTile)))
    tile.stopId,
];

Future<void> _launch(
  WidgetTester tester, {
  bool isLocated = false,
  _Geolocator? location,
  Size size = const Size(430, 932),
}) async {
  final geolocator = GeolocatorPlatform.instance;
  GeolocatorPlatform.instance =
      location ?? (_Geolocator(isAllowed: isLocated)..answer(_position()));
  HydratedBloc.storage = _MemoryStorage();
  await tester.binding.setSurfaceSize(size);
  final router = AucorsaRouter.initialize();

  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<BusServiceCubit>(create: (_) => _BusService()),
        BlocProvider(create: (_) => FavoriteStopsCubit()..add(141)),
        BlocProvider(create: (_) => BusStopCustomDataCubit()),
        BlocProvider(create: (_) => LiveActivityCubit()),
      ],
      child: MaterialApp.router(
        locale: const Locale('es'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
        theme: AucorsaTheme.from(
          colorScheme: AucorsaTheme.defaultLightColorScheme,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Buscar'));
  // The placeholders of the stops never settle.
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));

  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();
    GeolocatorPlatform.instance = geolocator;
    await tester.binding.setSurfaceSize(null);
  });
}

class _Geolocator extends GeolocatorPlatform {
  bool isAllowed;
  Position? known;
  int requests = 0;

  var _fix = Completer<Position>();

  new({this.isAllowed = true, this.known});

  void answer(Position position) => _fix.complete(position);

  void fail() => _fix.completeError(const LocationServiceDisabledException());

  /// The next request has to wait for its own answer.
  void forget() => _fix = Completer();

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      isAllowed ? LocationPermission.whileInUse : LocationPermission.denied;

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => known;

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) {
    requests++;
    final timeLimit = locationSettings?.timeLimit;
    return timeLimit == null ? _fix.future : _fix.future.timeout(timeLimit);
  }
}

Position _position({
  double latitude = 37.8846,
  double longitude = -4.7792,
  Duration age = Duration.zero,
  double accuracy = 5,
}) => Position(
  latitude: latitude,
  longitude: longitude,
  timestamp: DateTime.now().subtract(age),
  accuracy: accuracy,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

class _BusService extends BusServiceCubit {
  @override
  Future<List<BusStopLineEstimation>> requestBusStopData(int stopId) async =>
      const [
        BusStopLineEstimation(lineId: '5', estimations: [Duration(minutes: 7)]),
      ];
}

class _MemoryStorage implements Storage {
  final _values = <String, dynamic>{};

  @override
  dynamic read(String key) => _values[key];

  @override
  Future<void> write(String key, dynamic value) async => _values[key] = value;

  @override
  Future<void> delete(String key) async => _values.remove(key);

  @override
  Future<void> clear() async => _values.clear();

  @override
  Future<void> close() async {}
}
