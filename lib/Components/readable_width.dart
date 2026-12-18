import 'package:bifrost/Components/material_compat.dart';

/// Centres [child] and limits its width on large screens (tablets,
/// foldables, landscape), so cards and text don't stretch edge to edge.
/// On phones in portrait it has no effect.
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({super.key, required this.child, this.maxWidth = 840});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
