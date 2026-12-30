import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:tehcs_app/screens/booking_screen.dart';
import 'package:tehcs_app/screens/beauty/beauty_home_screen.dart';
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

  test('all sixteen services are counted', () {
    expect(ServicesScreen.countFor('Beauty Care'), 16);
  });

  for (final (width, scale) in [(390.0, 1.0), (320.0, 1.6)]) {
    testWidgets('every service fits and books ($width x$scale)',
        (tester) async {
      await open(tester, const BeautyHomeScreen(),
          size: Size(width, 844), scale: scale);
      for (final s in beautyServices) {
        await tester.ensureVisible(find.text(s['name']!));
        await tester.pumpAndSettle();
        await tester.tap(find.text(s['name']!));
        await tester.pumpAndSettle();
        final b = tester.widget<BookingScreen>(find.byType(BookingScreen));
        expect([b.service, b.category], [s['name'], 'Beauty Care']);
        expect(find.text('ADDRESS / LOCATION *'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('"Choose a service" scrolls to the services', (tester) async {
    await open(tester, const BeautyHomeScreen());
    await tester.tap(find.text('Choose a service'));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('Hairdressing')).top, lessThan(160));
  });

  testWidgets('the Beauty Care tab lists every service on its cards',
      (tester) async {
    await open(tester, const ServicesScreen(initialCategory: 'Beauty Care'),
        size: const Size(390, 1600)); // tall enough for every card
    final found = <String>{};
    for (final card in [
      'Hairdressing',
      'Barbering',
      'Makeup',
      'Nail Care',
      'Beauty Treatments'
    ]) {
      await tester.tap(find.text(card).first);
      await tester.pumpAndSettle();
      for (final s in beautyServices) {
        if (find.text(s['name']!).evaluate().isNotEmpty) found.add(s['name']!);
      }
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.arrow_forward_ios_rounded).last);
      await tester.pumpAndSettle();
    }
    expect(found, hasLength(16));
  });
}
