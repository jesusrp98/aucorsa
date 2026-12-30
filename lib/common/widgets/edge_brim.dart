import 'package:material_ui/material_ui.dart';

/// Fades what scrolls under a floating bar into the [edge] of the screen.
class EdgeBrim extends StatelessWidget {
  final Alignment edge;

  const new({required this.edge, super.key});

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;

    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: edge,
            end: -edge,
            colors: [surface, surface.withAlpha(0)],
          ),
        ),
      ),
    );
  }
}
