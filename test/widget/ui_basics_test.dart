import 'package:bifrost/Components/action_result_snack_bar.dart';
import 'package:bifrost/Components/readable_width.dart';
import 'package:bifrost/Components/theme.dart';
import 'package:bifrost/Models/action_result.dart';
import 'package:bifrost/Components/material_compat.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ReadableWidth', () {
    testWidgets('limits width on a wide screen', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const MaterialApp(
          home: ReadableWidth(child: SizedBox.expand(key: Key('content'))),
        ),
      );

      expect(tester.getSize(find.byKey(const Key('content'))).width, 840);
    });

    testWidgets('uses the full width on a phone', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const MaterialApp(
          home: ReadableWidth(child: SizedBox.expand(key: Key('content'))),
        ),
      );

      expect(tester.getSize(find.byKey(const Key('content'))).width, 400);
    });
  });

  group('showActionResult', () {
    Future<void> show(WidgetTester tester, ActionResult result) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (BuildContext context) => TextButton(
                onPressed: () => showActionResult(context, result),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pump();
    }

    testWidgets('shows the message', (WidgetTester tester) async {
      await show(tester, const ActionSuccess('World exported'));
      expect(find.text('World exported'), findsOneWidget);
    });

    testWidgets('uses error colours for failures', (WidgetTester tester) async {
      await show(tester, const ActionFailure('Disk is full.'));
      final SnackBar bar = tester.widget<SnackBar>(find.byType(SnackBar));
      final BuildContext context = tester.element(find.byType(Scaffold));
      expect(bar.backgroundColor, Theme.of(context).colorScheme.errorContainer);
    });
  });

  group('AppTheme', () {
    test('dark is the default, light is available for every theme', () {
      for (final BifrostTheme theme in AppTheme.allThemes) {
        expect(AppTheme.buildTheme(theme.id).brightness, Brightness.dark, reason: theme.id);
        expect(
          AppTheme.buildTheme(theme.id, brightness: Brightness.light).brightness,
          Brightness.light,
          reason: theme.id,
        );
      }
    });

    test('Material You uses the wallpaper scheme when there is one', () {
      final ColorScheme wallpaper = ColorScheme.fromSeed(
        seedColor: Colors.purple,
        brightness: Brightness.dark,
      );
      final ThemeData theme = AppTheme.buildTheme(
        AppTheme.dynamicThemeId,
        dynamicScheme: wallpaper,
      );
      expect(theme.colorScheme.primary, wallpaper.primary);
    });

    test('theme mode setting maps to ThemeMode, defaulting to dark', () {
      expect(AppTheme.themeModeFrom('light'), ThemeMode.light);
      expect(AppTheme.themeModeFrom('system'), ThemeMode.system);
      expect(AppTheme.themeModeFrom('dark'), ThemeMode.dark);
      expect(AppTheme.themeModeFrom('anything else'), ThemeMode.dark);
    });
  });
}
