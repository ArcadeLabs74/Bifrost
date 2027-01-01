import 'dart:math';

/// Maps a server's folder path to the stable key its saved settings use.
///
/// Settings (Drive link, Discord webhook, known players, …) used to be keyed
/// by the folder path, so renaming or moving a folder outside Bifrost lost
/// them. Each server now has a random `id` in its `bifrost_server.json`;
/// `ServerManagerService.loadStoredServers` registers `path → id` here, and
/// every settings key builder calls [of]. Callers keep passing paths.
///
/// Unregistered paths (tests, or before the list has loaded) map to the path
/// itself, which is exactly the old behaviour.
class ServerKeys {
  const ServerKeys._();

  static final Map<String, String> _keyByPath = <String, String>{};

  /// Prefix that marks an id-based key, so it can never equal a path.
  static const String idPrefix = 'sid:';

  /// The settings key for [serverPath].
  static String of(String serverPath) => _keyByPath[serverPath] ?? serverPath;

  /// Records that [serverPath] belongs to the server with [id].
  static void register(String serverPath, String id) {
    if (id.isEmpty || id == serverPath) {
      _keyByPath.remove(serverPath);
      return;
    }
    _keyByPath[serverPath] = '$idPrefix$id';
  }

  static void unregister(String serverPath) => _keyByPath.remove(serverPath);

  /// After a folder move: [newPath] uses the same key as [oldPath].
  static void copy(String oldPath, String newPath) {
    final String? key = _keyByPath[oldPath];
    if (key != null) {
      _keyByPath[newPath] = key;
    }
  }

  /// For tests.
  static void clear() => _keyByPath.clear();

  /// A new random server id (128 bits, hex).
  static String newId() {
    final Random random = Random.secure();
    return List<String>.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }
}
