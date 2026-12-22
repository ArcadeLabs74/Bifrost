import 'package:bifrost/Components/bifrost_bounce.dart';
import 'package:bifrost/Components/bifrost_spring_reveal.dart';
import 'package:bifrost/Components/dashboard_empty_state.dart';
import 'package:bifrost/Components/expressive_motion.dart';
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

  test('ExpressiveMotion spatial overshoots and effects stay bounded', () {
    for (final Curve curve in <Curve>[
      ExpressiveMotion.fastSpatial,
      ExpressiveMotion.defaultSpatial,
      ExpressiveMotion.slowSpatial,
      ExpressiveMotion.fastEffects,
      ExpressiveMotion.defaultEffects,
      ExpressiveMotion.slowEffects,
    ]) {
      expect(curve.transform(0.0), 0.0);
      expect(curve.transform(1.0), 1.0);
    }

    expect(ExpressiveMotion.fastSpatial.transform(0.4), greaterThan(1.0));

    for (final Curve curve in <Curve>[
      ExpressiveMotion.fastEffects,
      ExpressiveMotion.defaultEffects,
      ExpressiveMotion.slowEffects,
    ]) {
      double previous = 0.0;
      for (int i = 1; i <= 20; i++) {
        final double value = curve.transform(i / 20);
        expect(value, inInclusiveRange(previous, 1.0));
        previous = value;
      }
    }
  });

  testWidgets('BifrostBounce scales smoothly and respects reduced motion', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: BifrostBounce(
              child: ColoredBox(
                color: Colors.blue,
                child: SizedBox(width: 80, height: 40),
              ),
            ),
          ),
        ),
      ),
    );
    final Finder scale = find.descendant(
      of: find.byType(BifrostBounce),
      matching: find.byType(AnimatedScale),
    );
    expect(tester.widget<AnimatedScale>(scale).curve, ExpressiveMotion.fastSpatial);
    final TestGesture touch = await tester.startGesture(
      tester.getCenter(find.byType(BifrostBounce)),
    );
    await tester.pump(const Duration(milliseconds: 20));
    expect(tester.widget<AnimatedScale>(scale).scale, 0.96);
    await touch.up();
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedScale>(scale).scale, 1.0);

    AppSettings.disableAnimations = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: BifrostBounce(
              key: UniqueKey(),
              child: const ColoredBox(
                color: Colors.blue,
                child: SizedBox(width: 80, height: 40),
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.widget<AnimatedScale>(scale).duration, Duration.zero);
    expect(tester.takeException(), isNull);
  });
}
