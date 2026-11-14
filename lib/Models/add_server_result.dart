class AddServerResult {
  const AddServerResult({
    required this.name,
    required this.version,
    required this.serverType,
    required this.memoryLabel,
  });

  final String name;
  final String version;
  final String serverType;
  final String memoryLabel;
}
