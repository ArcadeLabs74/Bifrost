import 'package:bifrost/Components/bifrost_spring_reveal.dart';
import 'package:bifrost/Components/dashboard_empty_state.dart';
import 'package:bifrost/Components/material_expressive_button.dart';
import 'package:bifrost/Components/theme.dart';
import 'package:bifrost/Utils/settings_repository.dart';
import 'package:bifrost/Components/material_compat.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    AppSettings.disableAnimations = false;
    AppSettings.systemDisabledAnimations = false;
  });

  testWidgets('one-shot Expressive reveal settles fully visible', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: BifrostSpringReveal(child: Text('Welcome'))),
    );
    final Finder opacity = find.descendant(
      of: find.byType(BifrostSpringReveal),
      matching: find.byType(Opacity),
    );
    expect(tester.widget<Opacity>(opacity).opacity, 0);
    await tester.pump(const Duration(milliseconds: 70));
    expect(tester.widget<Opacity>(opacity).opacity, greaterThan(0));
    await tester.pumpAndSettle();
    expect(tester.widget<Opacity>(opacity).opacity, 1);
  });

  testWidgets('empty dashboard fits a narrow screen with enlarged text', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.buildTheme('teal', brightness: Brightness.light),
        home: const Scaffold(
          body: MediaQuery(
            data: MediaQueryData(
              size: Size(320, 480),
              textScaler: TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: CustomScrollView(
              slivers: <Widget>[
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: DashboardEmptyState(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('No servers yet'), findsOneWidget);
    expect(find.textContaining('Tap New Server'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(BifrostSpringReveal),
        matching: find.byType(Opacity),
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion keeps the button steady and tappable', (
    WidgetTester tester,
  ) async {
    AppSettings.disableAnimations = true;
    int presses = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: MaterialExpressiveButton(
              icon: const Icon(Icons.play_arrow),
              label: const Text('Start'),
              onPressed: () => presses++,
              backgroundColor: Colors.blue,
              foregroundColor: Colors.white,
              pressedBackgroundColor: Colors.lightBlue,
              pressedForegroundColor: Colors.black,
            ),
          ),
        ),
      ),
    );
    final Finder button = find.byType(MaterialExpressiveButton);
    final Finder transforms = find.descendant(
      of: button,
      matching: find.byType(Transform),
    );
    final TestGesture touch = await tester.startGesture(
      tester.getCenter(button),
    );
    await tester.pump(const Duration(milliseconds: 150));
    expect(
      tester.widgetList<Transform>(transforms).every((Transform transform) {
        return transform.transform.entry(0, 0) == 1 &&
            transform.transform.entry(0, 3) == 0;
      }),
      isTrue,
    );
    await touch.up();
    await tester.pumpAndSettle();
    expect(presses, 1);
    expect(tester.takeException(), isNull);
  });
}
