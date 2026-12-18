import 'package:bifrost/Components/material_compat.dart';

/// Pairs tiles when their text has room, and lets each tile grow vertically.
class ResponsiveTileGroup extends StatelessWidget {
  const ResponsiveTileGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    const double spacing = 10;
    final double minimumTileWidth =
        MediaQuery.textScalerOf(context).scale(16) * 10;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth;
        final double pairWidth = (width - spacing) / 2;
        final double tileWidth = pairWidth >= minimumTileWidth
            ? pairWidth
            : width;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: <Widget>[
            for (final Widget child in children)
              SizedBox(width: tileWidth, child: child),
          ],
        );
      },
    );
  }
}
