import 'package:aucorsa/bonobus/pages/bonobus_page.dart';
import 'package:aucorsa/common/utils/app_localizations_extension.dart';
import 'package:aucorsa/common/widgets/lucky_navigation_bar.dart';
import 'package:aucorsa/events/models/events_calendar.dart';
import 'package:aucorsa/explore/explore_page.dart';
import 'package:aucorsa/stops/cubits/favorite_stops_cubit.dart';
import 'package:aucorsa/stops/pages/favorite_stops_page.dart';
import 'package:aucorsa/stops/pages/stops_map_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/material_symbols_icons.dart';
import 'package:material_ui/material_ui.dart';

class HomePage extends StatefulWidget {
  static const path = '/';

  final Widget child;
  final GoRouterState state;

  const new({required this.child, required this.state, super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final destinations = {
    FavoriteStopsPage.path: NavigationDestination(
      icon: const Icon(Symbols.favorite_rounded),
      label: context.l10n.favoritesPageTitle,
    ),
    StopsMapPage.path: NavigationDestination(
      icon: const Icon(Symbols.map_rounded),
      label: context.l10n.stops,
    ),
    BonobusPage.path: NavigationDestination(
      icon: const Icon(Symbols.credit_card_rounded),
      label: context.l10n.bonobus,
    ),
    ExplorePage.path: NavigationDestination(
      icon: const Icon(Symbols.search_rounded),
      label: context.l10n.search,
    ),
  };

  int selectedIndex = 0;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // An activity link has an explicit destination, even with no favorites.
      if (widget.state.uri.path != FavoriteStopsPage.path ||
          widget.state.uri.queryParameters.containsKey('stop')) {
        return;
      }
      // Dont redirect if there are events scheduled
      if (EventsCalendar.currentEvents.isNotEmpty) return;

      if (context.read<FavoriteStopsCubit>().state.isEmpty) {
        context.go(destinations.keys.elementAt(1));
      }
    });
  }

  @override
  void didUpdateWidget(covariant HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.state.uri == oldWidget.state.uri) return;

    setState(
      () => selectedIndex = _calculateSelectedIndex(context, widget.state),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      // Each page makes its own room for the keyboard.
      resizeToAvoidBottomInset: false,
      body: widget.child,
      bottomNavigationBar: LuckyNavigationBar(
        destinations: destinations.values.toList(),
        onDestinationSelected: (index) => _onItemTapped(context, index),
        selectedIndex: selectedIndex,
      ),
    );
  }

  int _calculateSelectedIndex(BuildContext context, GoRouterState state) =>
      destinations.keys.toList().indexOf(state.uri.path);

  void _onItemTapped(BuildContext context, int index) =>
      context.go(destinations.keys.elementAt(index));
}
