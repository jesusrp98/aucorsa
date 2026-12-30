import 'package:material_ui/material_ui.dart';

/// A title and what goes under it, with the margins every page shares.
class PageSection extends StatelessWidget {
  final String title;
  final Widget child;

  const new({required this.title, required this.child, super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 24, 12, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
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
