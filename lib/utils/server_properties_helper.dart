class ServerPropertyParser {
  const ServerPropertyParser._();

  static bool parseBool(
    Map<String, String> properties,
    String key, {
    bool fallback = false,
  }) {
    final String? val = properties[key]?.toLowerCase();
    if (val == null) return fallback;
    return val == 'true';
  }

  static String parseChoice(
    Map<String, String> properties,
    String key,
    List<String> allowed, {
    required String fallback,
  }) {
    final String val = properties[key]?.toLowerCase() ?? fallback;
    return allowed.contains(val) ? val : fallback;
  }
}
