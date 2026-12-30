import 'dart:async';

import 'package:aucorsa/bus_lines/pages/bus_line_page.dart';
import 'package:aucorsa/common/cubits/bus_stop_custom_data_cubit.dart';
import 'package:aucorsa/common/utils/app_localizations_extension.dart';
import 'package:aucorsa/common/utils/bus_line_utils.dart';
import 'package:aucorsa/common/widgets/bus_line_tile.dart';
import 'package:aucorsa/common/widgets/bus_stop_tile.dart';
import 'package:aucorsa/common/widgets/list_view_section.dart';
import 'package:aucorsa/common/widgets/page_section.dart';
import 'package:aucorsa/explore/nearby_stops.dart';
import 'package:aucorsa/explore/network_search.dart';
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
  static const _border = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(28)),
    borderSide: BorderSide.none,
  );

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
      appBar: AppBar(
        titleSpacing: 16,
        toolbarHeight: 72,
        title: TextField(
          controller: _controller,
          textInputAction: TextInputAction.search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: context.l10n.searchHint,
            enabledBorder: _border,
            focusedBorder: _border,
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            suffixIcon: _controller.text.isEmpty
                ? null
                : IconButton(
                    tooltip: MaterialLocalizations.of(context)
                        .clearButtonTooltip,
                    icon: const Icon(Symbols.close_rounded),
                    onPressed: () => setState(_controller.clear),
                  ),
          ),
        ),
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.only(
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: _controller.text.trim().isEmpty
            ? _buildSuggestions()
            : _buildResults(),
      ),
    );
  }

  List<Widget> _buildSuggestions() => [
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
    _buildLines([for (final line in BusLineUtils.lines) line.id]),
  ];

  List<Widget> _buildResults() {
    final customData = context.read<BusStopCustomDataCubit>();
    final lines = NetworkSearch.lines(_controller.text);
    final stops = NetworkSearch.stops(
      _controller.text,
      customName: (stopId) => customData.get(stopId)?.name,
    );

    return [
      if (lines.isNotEmpty) _buildLines(lines),
      if (stops.isNotEmpty)
        PageSection(
          title: context.l10n.stops,
          child: ListViewSection(
            children: [
              for (final stopId in stops)
                BusStopTile(key: ValueKey(stopId), stopId: stopId),
            ],
          ),
        ),
      if (stops.isEmpty && lines.isEmpty)
        Padding(
          padding: const EdgeInsets.all(32),
          child: Text(context.l10n.searchEmpty, textAlign: TextAlign.center),
        ),
    ];
  }

  Widget _buildLines(List<String> lineIds) => PageSection(
    title: context.l10n.busLines,
    child: ListViewSection(
      children: [
        for (final lineId in lineIds)
          BusLineTile(
            lineId: lineId,
            trailing: Icon(
              Symbols.chevron_forward_rounded,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            onTap: () => context.push(BusLinePage.path, extra: lineId),
          ),
      ],
    ),
  );
}
