import 'package:bifrost/Services/Server/java_runtime_resolver.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MinecraftVersion.parse', () {
    test('classic 1.x versions', () {
      expect(
        MinecraftVersion.parse('1.21.4'),
        const MinecraftVersion(featureVersion: 21, minorVersion: 4),
      );
      expect(
        MinecraftVersion.parse('1.20'),
        const MinecraftVersion(featureVersion: 20, minorVersion: 0),
      );
    });

    test('year-based versions', () {
      expect(
        MinecraftVersion.parse('26.1'),
        const MinecraftVersion(featureVersion: 26, minorVersion: 1),
      );
    });

    test('falls back when there are no numbers', () {
      expect(MinecraftVersion.parse('Unknown'), MinecraftVersion.fallback);
    });
  });

  group('JavaRuntimeResolver.runtimeMajorFor (vanilla)', () {
    int vanilla(String version) => JavaRuntimeResolver.runtimeMajorFor(
          serverType: 'vanilla',
          minecraftVersion: version,
        );

    test('legacy versions use Java 8', () {
      expect(vanilla('1.12.2'), 8);
      expect(vanilla('1.16.5'), 8);
    });

    test('1.17 to 1.19 use Java 17 (1.17 needs Java 16+)', () {
      expect(vanilla('1.17.1'), 17);
      expect(vanilla('1.18.2'), 17);
      expect(vanilla('1.19.4'), 17);
    });

    test('1.20 and 1.21 use Java 21', () {
      expect(vanilla('1.20.4'), 21);
      expect(vanilla('1.21.4'), 21);
    });

    test('26.x uses Java 25', () {
      expect(vanilla('26.1'), 25);
    });
  });

  group('JavaRuntimeResolver.runtimeMajorFor (paper)', () {
    int paper(String version) => JavaRuntimeResolver.runtimeMajorFor(
          serverType: 'Paper',
          minecraftVersion: version,
        );

    test('modern Paper uses Java 21', () {
      expect(paper('1.21.4'), 21);
      expect(paper('1.20.6'), 21);
    });

    test('old Paper follows the vanilla rules', () {
      expect(paper('1.12.2'), 8);
      expect(paper('1.16.5'), 8);
      expect(paper('1.17.1'), 17);
    });

    test('Paper 26.0 stays on Java 21, 26.1+ moves to 25', () {
      expect(paper('26.0'), 21);
      expect(paper('26.1'), 25);
    });
  });
}
