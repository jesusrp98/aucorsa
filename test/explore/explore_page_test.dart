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
    expect(bar.trailing, isNull);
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

  testWidgets('the titles look like the one of a line', (tester) async {
    await _launch(tester);
    TextStyle styleOf(Finder text) => tester
        .widget<RichText>(
          find.descendant(of: text, matching: find.byType(RichText)),
        )
        .text
        .style!;
    final section = styleOf(find.text('Líneas'));

    await tester.tap(find.text('Fátima - Tendillas'));
    await tester.pumpAndSettle();
    // The large title and the one it turns into when scrolling.
    final titles = find.descendant(
      of: find.byType(SliverAppBar),
      matching: find.text('Línea 1'),
    );
    expect(titles, findsNWidgets(2));
    final large = [
      styleOf(titles.first),
      styleOf(titles.last),
    ].reduce((a, b) => a.fontSize! > b.fontSize! ? a : b);
    expect(section.fontSize, large.fontSize);
    expect(section.fontWeight, large.fontWeight);
    expect(section.fontFamily, large.fontFamily);
    expect(section.height, large.height);
    expect(section.letterSpacing, large.letterSpacing);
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
}

Future<void> _launch(WidgetTester tester, {bool isLocated = false}) async {
  final geolocator = GeolocatorPlatform.instance;
  GeolocatorPlatform.instance = _Geolocator(isLocated: isLocated);
  HydratedBloc.storage = _MemoryStorage();
  await tester.binding.setSurfaceSize(const Size(430, 932));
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
  await tester.pumpAndSettle();

  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();
    GeolocatorPlatform.instance = geolocator;
    await tester.binding.setSurfaceSize(null);
  });
}

class _Geolocator extends GeolocatorPlatform {
  final bool isLocated;

  new({required this.isLocated});

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      isLocated ? LocationPermission.whileInUse : LocationPermission.denied;

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => null;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => Position(
    latitude: 37.8846,
    longitude: -4.7792,
    timestamp: DateTime(2026, 12, 30),
    accuracy: 5,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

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
