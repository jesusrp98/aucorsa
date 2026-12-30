import 'package:material_ui/material_ui.dart';

/// A title and what goes under it, from side to side of the screen.
class PageSection extends StatelessWidget {
  final String title;
  final Widget child;

  const new({required this.title, required this.child, super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          // In line with what the tiles start with.
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleLarge!
                  .copyWith(fontWeight: FontWeight.w500),
            ),
          ),
        ),
      ),
      child,
    ],
  );
}
