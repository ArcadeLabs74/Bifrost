import 'package:bifrost/components/material_compat.dart';
import 'package:bifrost/components/readable_width.dart';
import 'package:bifrost/utils/error_text.dart';
import 'package:flutter/foundation.dart';

class LicensesPage extends StatefulWidget {
  const LicensesPage({super.key});

  @override
  State<LicensesPage> createState() => _LicensesPageState();
}

class _LicensesPageState extends State<LicensesPage> {
  late final Future<Map<String, List<LicenseEntry>>> _licenses =
      _loadLicenses();

  Future<Map<String, List<LicenseEntry>>> _loadLicenses() async {
    final Map<String, List<LicenseEntry>> licenses =
        <String, List<LicenseEntry>>{};
    await for (final LicenseEntry entry in LicenseRegistry.licenses) {
      for (final String package in entry.packages.toSet()) {
        (licenses[package] ??= <LicenseEntry>[]).add(entry);
      }
    }
    return licenses;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Licenses')),
      body: SafeArea(
        top: false,
        child: ReadableWidth(
          maxWidth: 640,
          child: FutureBuilder<Map<String, List<LicenseEntry>>>(
            future: _licenses,
            builder:
                (
                  BuildContext context,
                  AsyncSnapshot<Map<String, List<LicenseEntry>>> snapshot,
                ) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          describeError(snapshot.error!),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  }
                  final Map<String, List<LicenseEntry>>? licenses =
                      snapshot.data;
                  if (licenses == null) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (licenses.isEmpty) {
                    return const Center(child: Text('No licenses available.'));
                  }
                  final List<String> packages = licenses.keys.toList()
                    ..sort(
                      (String first, String second) =>
                          first.toLowerCase().compareTo(second.toLowerCase()),
                    );
                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    itemCount: packages.length + 1,
                    itemBuilder: (BuildContext context, int index) {
                      if (index == packages.length) {
                        return const Padding(
                          padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                          child: Text('© 2026 Arcade Labs'),
                        );
                      }
                      final String package = packages[index];
                      return ListTile(
                        title: Text(package),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () {
                          Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (BuildContext context) =>
                                  _PackageLicensesPage(
                                    package: package,
                                    licenses: licenses[package]!,
                                  ),
                            ),
                          );
                        },
                      );
                    },
                  );
                },
          ),
        ),
      ),
    );
  }
}

class _PackageLicensesPage extends StatelessWidget {
  const _PackageLicensesPage({required this.package, required this.licenses});

  final String package;
  final List<LicenseEntry> licenses;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(package)),
      body: SafeArea(
        top: false,
        child: ReadableWidth(
          maxWidth: 640,
          child: SelectionArea(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              itemCount: licenses.length,
              separatorBuilder: (BuildContext context, int index) =>
                  const Divider(height: 32),
              itemBuilder: (BuildContext context, int index) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (final LicenseParagraph paragraph
                        in licenses[index].paragraphs)
                      Padding(
                        padding: EdgeInsetsDirectional.only(
                          start: paragraph.indent.clamp(0, 4) * 8.0,
                          bottom: 8,
                        ),
                        child: Text(
                          paragraph.text,
                          textAlign:
                              paragraph.indent ==
                                  LicenseParagraph.centeredIndent
                              ? TextAlign.center
                              : TextAlign.start,
                          style: textTheme.bodyMedium?.copyWith(height: 1.45),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
