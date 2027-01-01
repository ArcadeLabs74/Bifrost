import 'package:bifrost/components/material_compat.dart';
import 'package:bifrost/pages/licenses_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('lists packages once and opens their full license text', (
    WidgetTester tester,
  ) async {
    LicenseRegistry.reset();
    addTearDown(LicenseRegistry.reset);
    LicenseRegistry.addLicense(
      () => Stream<LicenseEntry>.fromIterable(<LicenseEntry>[
        const LicenseEntryWithLineBreaks(<String>[
          'zebra',
          'alpha',
        ], 'Shared license text.'),
        const LicenseEntryWithLineBreaks(<String>[
          'alpha',
        ], 'Additional license text.'),
      ]),
    );

    await tester.pumpWidget(const MaterialApp(home: LicensesPage()));
    await tester.pumpAndSettle();

    final Finder alpha = find.text('alpha');
    final Finder zebra = find.text('zebra');
    expect(alpha, findsOneWidget);
    expect(zebra, findsOneWidget);
    expect(tester.getTopLeft(alpha).dy, lessThan(tester.getTopLeft(zebra).dy));
    expect(find.text('Shared license text.'), findsNothing);

    await tester.tap(alpha);
    await tester.pumpAndSettle();
    expect(find.text('Shared license text.'), findsOneWidget);
    expect(find.text('Additional license text.'), findsOneWidget);
    expect(find.byType(SelectionArea), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(zebra);
    await tester.pumpAndSettle();
    expect(find.text('Shared license text.'), findsOneWidget);
    expect(find.text('Additional license text.'), findsNothing);
  });
}
