import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:tehcs_app/screens/booking_screen.dart';
import 'package:tehcs_app/screens/laundry/laundry_home_screen.dart';
import 'package:tehcs_app/screens/services_screen.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> open(WidgetTester tester, Widget page,
      {Size size = const Size(390, 844), double scale = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!),
      home: page,
    ));
    await tester.pump(const Duration(seconds: 2));
  }

  test('all seven packages are counted', () {
    expect(ServicesScreen.countFor('Laundry'), 7);
  });

  for (final (width, scale) in [(390.0, 1.0), (320.0, 1.6)]) {
    testWidgets('every package fits and books ($width x$scale)',
        (tester) async {
      await open(tester, const LaundryHomeScreen(),
          size: Size(width, 844), scale: scale);
      for (final s in laundryServices) {
        await tester.ensureVisible(find.text(s['name']!));
        await tester.pumpAndSettle();
        await tester.tap(find.text(s['name']!));
        await tester.pumpAndSettle();
        final b = tester.widget<BookingScreen>(find.byType(BookingScreen));
        expect([b.service, b.category], [s['name'], 'Laundry']);
        expect(find.text('COLLECTION ADDRESS *'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('"Choose a package" scrolls to the packages', (tester) async {
    await open(tester, const LaundryHomeScreen());
    await tester.tap(find.text('Choose a package'));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('Our services')).top, lessThan(160));
  });

  testWidgets('the Laundry tab lists every package on its cards',
      (tester) async {
    await open(tester, const ServicesScreen(initialCategory: 'Laundry'));
    final found = <String>{};
    for (final card in [
      'Everyday Clothes',
      'Bedding & Household',
      'Express & Business'
    ]) {
      await tester.tap(find.text(card).first);
      await tester.pumpAndSettle();
      for (final s in laundryServices) {
        if (find.text(s['name']!).evaluate().isNotEmpty) found.add(s['name']!);
      }
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.arrow_forward_ios_rounded).last);
      await tester.pumpAndSettle();
    }
    expect(found, hasLength(7));
  });

  testWidgets('other services keep the usual booking wording', (tester) async {
    await open(
        tester,
        const BookingScreen(
            service: 'Deep Cleaning', icon: '✨', category: 'Cleaning'));
    expect(find.text('PREFERRED DATE *'), findsOneWidget);
    expect(find.text('ADDRESS / LOCATION *'), findsOneWidget);
  });
}
