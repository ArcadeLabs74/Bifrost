/// Picks which bundled Java runtime (8, 17, 21 or 25) a server needs.
///
/// Pure Dart: no Flutter or platform dependencies, so it is unit tested in
/// `test/unit/java_runtime_resolver_test.dart`.
library;

/// The "feature" and "minor" parts of a Minecraft version string.
///
/// Handles both the classic scheme (`1.21.4` -> feature 21, minor 4) and the
/// year-based scheme (`26.1` -> feature 26, minor 1).
class MinecraftVersion {
  const MinecraftVersion({
    required this.featureVersion,
    required this.minorVersion,
  });

  /// Used when a version string contains no usable numbers.
  static const MinecraftVersion fallback = MinecraftVersion(
    featureVersion: 20,
    minorVersion: 0,
  );

  static final RegExp _digitPattern = RegExp(r'\d+');

  final int featureVersion;
  final int minorVersion;

  factory MinecraftVersion.parse(String version) {
    final List<int> parts = _digitPattern
        .allMatches(version)
        .map((RegExpMatch match) => int.tryParse(match.group(0) ?? '') ?? 0)
        .where((int value) => value > 0)
        .toList();
    if (parts.isEmpty) {
      return fallback;
    }

    if (parts.first == 1 && parts.length > 1) {
      return MinecraftVersion(
        featureVersion: parts[1],
        minorVersion: parts.length > 2 ? parts[2] : 0,
      );
    }

    return MinecraftVersion(
      featureVersion: parts.first,
      minorVersion: parts.length > 1 ? parts[1] : 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MinecraftVersion &&
      other.featureVersion == featureVersion &&
      other.minorVersion == minorVersion;

  @override
  int get hashCode => Object.hash(featureVersion, minorVersion);

  @override
  String toString() => 'MinecraftVersion($featureVersion.$minorVersion)';
}

class JavaRuntimeResolver {
  const JavaRuntimeResolver._();

  /// Java major version to launch [minecraftVersion] of [serverType] with.
  static int runtimeMajorFor({
    required String serverType,
    required String minecraftVersion,
  }) {
    final bool isPaper = serverType.toLowerCase() == 'paper';
    final MinecraftVersion version = MinecraftVersion.parse(minecraftVersion);

    if (isPaper) {
      // Paper 1.18 up to 26.0 is launched on Java 21. Older Paper follows
      // the vanilla rules below (Java 8 up to 1.16, Java 17 for 1.17).
      final bool modernPaper = version.featureVersion >= 18 &&
          (version.featureVersion < 26 ||
              (version.featureVersion == 26 && version.minorVersion < 1));
      if (modernPaper) {
        return 21;
      }
    }
    return runtimeMajorForFeatureVersion(version.featureVersion);
  }

  /// Java major version for a Minecraft feature version (vanilla rules).
  ///
  /// 1.17 needs Java 16 or newer, so it runs on the bundled Java 17.
  static int runtimeMajorForFeatureVersion(int minecraftFeatureVersion) {
    if (minecraftFeatureVersion >= 26) {
      return 25;
    }
    if (minecraftFeatureVersion >= 20) {
      return 21;
    }
    if (minecraftFeatureVersion >= 17) {
      return 17;
    }
    return 8;
  }
}
