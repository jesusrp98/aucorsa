import 'package:aucorsa/common/utils/app_localizations_extension.dart';
import 'package:aucorsa/common/widgets/aucorsa_shimmer.dart';
import 'package:aucorsa/common/widgets/bus_stop_tile.dart';
import 'package:aucorsa/common/widgets/list_view_section.dart';
import 'package:aucorsa/common/widgets/page_section.dart';
import 'package:material_ui/material_ui.dart';

/// The stops around the user, or nothing at all when there are none.
class NearbyStopsSection extends StatelessWidget {
  /// Few enough to leave the lines in sight.
  static const maximumStops = 3;

  /// Null while they are being looked for, which already takes their room so
  /// that what follows does not move under the finger once they are found.
  final List<int>? stopIds;

  const new({required this.stopIds, super.key});

  @override
  Widget build(BuildContext context) {
    final stopIds = this.stopIds;

    return AnimatedSwitcher(
      // Only leaving is animated.
      duration: Duration.zero,
      reverseDuration: Durations.medium2,
      switchOutCurve: Curves.easeInOutCubic,
      transitionBuilder: (child, animation) =>
          SizeTransition(sizeFactor: animation, child: child),
      child: stopIds != null && stopIds.isEmpty
          ? null
          : PageSection(
              title: context.l10n.nearbyStops,
              child: ListViewSection(
                children: stopIds == null
                    ? List.filled(maximumStops, const _StopPlaceholder())
                    : [
                        for (final stopId in stopIds)
                          BusStopTile(key: ValueKey(stopId), stopId: stopId),
                      ],
              ),
            ),
    );
  }
}

/// As tall as a closed [BusStopTile]. Only with a very large text may it be a
/// little taller, as the tile shrinks the names that do not fit.
class _StopPlaceholder extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AucorsaShimmer(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        leading: SizedBox.square(
          dimension: 40,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: Colors.white,
            ),
          ),
        ),
        title: const _TextPlaceholder(width: 160, height: 14),
        subtitle: const _TextPlaceholder(width: 96, height: 12),
      ),
    ),
  );
}

class _TextPlaceholder extends StatelessWidget {
  final double width;
  final double height;

  const new({required this.width, required this.height});

  @override
  Widget build(BuildContext context) => Stack(
    alignment: AlignmentDirectional.centerStart,
    children: [
      // Takes the height of a line of text.
      const Text(' '),
      Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          color: Colors.white,
        ),
      ),
    ],
  );
}
