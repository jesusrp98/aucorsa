import 'package:material_ui/material_ui.dart';

/// A title and what goes under it, from side to side of the screen.
class PageSection extends StatelessWidget {
  final String title;
  final Widget child;

  const new({required this.title, required this.child, super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [PageSectionTitle(title), child],
  );
}

/// The title of a [PageSection], for the lists too long to be its child.
class PageSectionTitle extends StatelessWidget {
  final String title;

  const new(this.title, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
    child: Semantics(
      header: true,
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleLarge!
            .copyWith(fontWeight: FontWeight.w600),
      ),
    ),
  );
}
