/// Maps the native runtime's state strings to UI labels.
///
/// The labels and rules now live in [ServerPhase]; this class remains as a
/// thin, string-based view of it for existing callers and tests.
library;

import 'package:bifrost/Models/server_phase.dart';

class ServerStateLabels {
  const ServerStateLabels._();

  /// Label stored in `BifrostServer.status`.
  static String status(String state) => ServerPhase.fromNative(state).label;

  /// Label stored in `BifrostServer.consoleLabel`.
  static String console(String state) => ServerPhase.fromNative(state).consoleLabel;

  /// True while a JVM process exists (or is being brought up or torn down).
  /// The server monitor keeps polling only while this is true.
  static bool isActive(String state) => ServerPhase.fromNative(state).isActive;

  /// True when the console may have new output worth fetching.
  static bool hasConsole(String state) {
    return state != 'idle' && state != 'stopped';
  }
}
