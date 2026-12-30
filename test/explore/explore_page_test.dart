import 'package:aucorsa/bus_lines/pages/bus_line_page.dart';
import 'package:aucorsa/common/cubits/bus_service_cubit.dart';
import 'package:aucorsa/common/cubits/bus_stop_custom_data_cubit.dart';
import 'package:aucorsa/common/models/bus_stop_line_estimation.dart';
import 'package:aucorsa/common/utils/aucorsa_router.dart';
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
    expect(find.text('Busca una línea o parada'), findsOneWidget);
    expect(find.text('Cerca de ti'), findsNothing);
    expect(find.text('Fátima - Tendillas').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the lines follow the three closest stops', (tester) async {
    await _launch(tester, isLocated: true);

    expect(find.text('Cerca de ti'), findsOneWidget);
    expect(find.byType(BusStopTile), findsNWidgets(3));
    expect(
      find.textContaining(RegExp(r'^\d min andando · Línea')),
      findsNWidgets(3),
    );
    expect(find.text('Fátima - Tendillas').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a line opens on top and leaves the search as it was', (
    tester,
  ) async {
    await _launch(tester);
    await tester.enterText(find.byType(TextField), 'línea 6');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Levante - Tejares - B. Guadalquivir'));
    await tester.pumpAndSettle();
    expect(find.byType(BusLinePage), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'línea 6'), findsOneWidget);
  });

  testWidgets('a stop shows its buses where it is found', (tester) async {
    await _launch(tester);
    await tester.enterText(find.byType(TextField), 'fatima');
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
    expect(find.text('No encuentro nada con ese nombre'), findsOneWidget);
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
