/// One entry in a server's activity log (shown on its dashboard).
///
/// The log makes background events visible: status changes, refused or
/// failed actions, Google Drive sync results, and Discord webhook failures
/// that would otherwise only reach the debug console.
class ServerActivity {
  const ServerActivity({
    required this.at,
    required this.message,
    this.isError = false,
  });

  final DateTime at;
  final String message;
  final bool isError;
}
