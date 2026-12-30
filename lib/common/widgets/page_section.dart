import 'package:material_ui/material_ui.dart';

/// A title and what goes under it, from side to side of the screen.
class PageSection extends StatelessWidget {
  final String title;
  final Widget child;

  const new({required this.title, required this.child, super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleLarge!
                  .copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ),
        child,
      ],
    ),
  );
}
