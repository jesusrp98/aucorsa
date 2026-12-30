import 'dart:async';
import 'dart:math';

import 'package:aucorsa/bus_lines/pages/bus_line_page.dart';
import 'package:aucorsa/common/cubits/bus_stop_custom_data_cubit.dart';
import 'package:aucorsa/common/utils/app_localizations_extension.dart';
import 'package:aucorsa/common/utils/bus_line_utils.dart';
import 'package:aucorsa/common/widgets/bus_line_tile.dart';
import 'package:aucorsa/common/widgets/bus_stop_list_view.dart';
import 'package:aucorsa/common/widgets/bus_stop_tile.dart';
import 'package:aucorsa/common/widgets/edge_brim.dart';
import 'package:aucorsa/common/widgets/list_view_section.dart';
import 'package:aucorsa/common/widgets/lucky_navigation_bar.dart';
import 'package:aucorsa/common/widgets/page_section.dart';
import 'package:aucorsa/explore/nearby_stops.dart';
import 'package:aucorsa/explore/stop_search.dart';
import 'package:aucorsa/stops/utils/location_permission_utils.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

/// The lines, the stops around, and anything else that has to be looked up.
class ExplorePage extends StatefulWidget {
  static const path = '/explore';

  const new({super.key});

  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> with WidgetsBindingObserver {
  /// Few enough to leave the lines in sight.
  static const _maximumNearby = 3;

  final _controller = TextEditingController();
  List<(int stopId, int minutes)> _nearby = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_locate());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_locate());
  }

  /// Never asks for permission: that is up to the map, when the user wants to
  /// be seen on it.
  Future<void> _locate() async {
    try {
      if (!await LocationPermissionUtils.resolve(context: context)) return;

      final known = await Geolocator.getLastKnownPosition();
      if (known != null) _update(known);
      _update(await Geolocator.getCurrentPosition());
    } on Exception {
      // The lines do not need a location.
    }
  }

  void _update(Position position) {
    if (!mounted) return;
    setState(
      () => _nearby = NearbyStops.around(
        LatLng(position.latitude, position.longitude),
        limit: _maximumNearby,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      // The page goes on under the keyboard, whose corners are round.
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        titleSpacing: 16,
        toolbarHeight: _SearchBarBrim.margin * 2 + 56,
        scrolledUnderElevation: 0,
        // Still the surface, as the status bar takes its contrast from here.
        backgroundColor: Theme.of(context).colorScheme.surface.withAlpha(0),
        flexibleSpace: const _SearchBarBrim(),
        title: SearchBar(
          controller: _controller,
          hintText: context.l10n.searchHint,
          // Flat, as in the expressive take on Material 3.
          elevation: const WidgetStatePropertyAll(0),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.only(left: 16, right: 4),
          ),
          leading: const Icon(Symbols.search_rounded),
          trailing: [
            if (_controller.text.isNotEmpty)
              IconButton(
                tooltip: MaterialLocalizations.of(context).clearButtonTooltip,
                icon: const Icon(Symbols.close_rounded),
                onPressed: () => setState(_controller.clear),
              ),
          ],
          textInputAction: TextInputAction.search,
          onChanged: (_) => setState(() {}),
        ),
      ),
      body: _BarsAndKeyboardPadding(
        builder: (context) => _controller.text.trim().isEmpty
            ? _buildSuggestions(context)
            : _buildResults(context),
      ),
    );
  }

  Widget _buildSuggestions(BuildContext context) => ListView(
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    padding: EdgeInsets.only(
      top: MediaQuery.paddingOf(context).top,
      bottom: 24 + MediaQuery.paddingOf(context).bottom,
    ),
    children: [
      if (_nearby.isNotEmpty)
        PageSection(
          title: context.l10n.nearbyStops,
          child: ListViewSection(
            children: [
              for (final (stopId, minutes) in _nearby)
                BusStopTile(
                  key: ValueKey(stopId),
                  stopId: stopId,
                  detail: context.l10n.walkMinutes(minutes),
                ),
            ],
          ),
        ),
      PageSection(
        title: context.l10n.busLines,
        child: ListViewSection(
          children: [
            for (final line in BusLineUtils.lines)
              BusLineTile(
                lineId: line.id,
                // With the 8 of the tile itself, as much room above and below
                // as at the sides.
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                trailing: Icon(
                  Symbols.chevron_forward_rounded,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                onTap: () => context.push(BusLinePage.path, extra: line.id),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _buildResults(BuildContext context) {
    final customData = context.watch<BusStopCustomDataCubit>();
    final stops = StopSearch.find(
      _controller.text,
      customName: (stopId) => customData.get(stopId)?.name,
    );
    if (stops.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(32)
            .copyWith(top: 32 + MediaQuery.paddingOf(context).top),
        child: Align(
          alignment: Alignment.topCenter,
          child: Text(context.l10n.searchEmpty, textAlign: TextAlign.center),
        ),
      );
    }

    // A single letter matches hundreds of stops, so they are built lazily.
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.only(top: 8 + MediaQuery.paddingOf(context).top),
          sliver: BusStopListView(
            stopIds: stops,
            stopBuilder: (_, stopId) =>
                BusStopTile(key: ValueKey(stopId), stopId: stopId),
          ),
        ),
      ],
    );
  }
}

/// Counts the keyboard among what covers the page, so that its lists scroll
/// until their last item is in sight.
class _BarsAndKeyboardPadding extends StatelessWidget {
  final WidgetBuilder builder;

  const new({required this.builder});

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);

    return MediaQuery(
      data: media.copyWith(
        padding: media.padding.copyWith(
          bottom: max(media.padding.bottom, media.viewInsets.bottom),
        ),
      ),
      child: Builder(builder: builder),
    );
  }
}

/// As long as the brim of the navigation bar, and solid from there up to leave
/// the clock alone.
class _SearchBarBrim extends StatelessWidget {
  /// Between the search bar and the end of the app bar.
  static const margin = 8.0;
  static const _extent =
      LuckyNavigationBar.height + LuckyNavigationBar.paddingValue;

  const new();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: margin),
    child: Stack(
      children: [
        Positioned.fill(
          bottom: _extent,
          child: ColoredBox(color: Theme.of(context).colorScheme.surface),
        ),
        const Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: _extent,
          child: EdgeBrim(edge: Alignment.topCenter),
        ),
      ],
    ),
  );
}
