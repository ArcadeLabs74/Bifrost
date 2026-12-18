import 'package:bifrost/Models/action_result.dart';
import 'package:bifrost/Components/material_compat.dart';

/// Shows [result] in a snackbar, replacing any snackbar already shown.
/// Failures use the theme's error colours so they stand out.
void showActionResult(BuildContext context, ActionResult result) {
  final ColorScheme colors = Theme.of(context).colorScheme;
  final bool failed = result.isFailure;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: failed ? colors.errorContainer : null,
        content: Text(
          result.message,
          style: failed ? TextStyle(color: colors.onErrorContainer) : null,
        ),
      ),
    );
}
