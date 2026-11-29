/// The outcome of a user action (start, sync, save a setting, …): whether it
/// worked, and a message to show.
///
/// Replaces the old `String?` results, where `null` sometimes meant success
/// and sometimes "nothing happened", and callers had to guess from the text.
///
/// ```dart
/// final ActionResult result = await serverManager.exportWorldBackup(server);
/// if (result case ActionFailure(:final message)) { … }
/// ```
sealed class ActionResult {
  const ActionResult(this.message);

  /// User-facing text, suitable for a snackbar.
  final String message;

  bool get isSuccess => this is ActionSuccess;

  bool get isFailure => this is ActionFailure;

  @override
  String toString() => '${isSuccess ? 'Success' : 'Failure'}: $message';
}

final class ActionSuccess extends ActionResult {
  const ActionSuccess(super.message);
}

final class ActionFailure extends ActionResult {
  const ActionFailure(super.message);
}
