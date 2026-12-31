import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:tehcs_app/models/booking.dart';
import 'package:tehcs_app/screens/admin_panel.dart';
import 'package:tehcs_app/screens/booking_screen.dart';
import 'package:tehcs_app/screens/delivery/delivery_home_screen.dart';
import 'package:tehcs_app/screens/services_screen.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> open(WidgetTester tester, Widget page,
      {Size size = const Size(390, 1400), double scale = 1}) async {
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

  Widget form(String service) =>
      BookingScreen(service: service, icon: '🚚', category: 'Delivery');

  test('every service is listed once and has a vehicle', () {
    expect({for (final s in deliveryServices) s['name']}, hasLength(20));
    expect(ServicesScreen.countFor('Delivery'), 20);
    for (final s in deliveryServices) {
      expect(vehicleFor(s['name']!), isNotNull);
    }
    expect(vehicleFor('Added by the admin'), isNull);
  });

  test('the journey and details are written out for staff', () {
    expect(journeyText(' 1 High St ', 'Accra Mall'),
        'From: 1 High St  →  To: Accra Mall');
    expect(
        deliveryNotes(
            load: 'One room',
            help: true,
            vehicle: Vehicle.van,
            notes: ' 2nd floor '),
        'Load: One room\nPacking or moving help wanted\n2nd floor');
    expect(deliveryNotes(details: 'Rice', vehicle: Vehicle.motorbike),
        'To collect: Rice');
    // Other services save only the customer's own notes.
    expect(deliveryNotes(notes: ' Ring the bell '), 'Ring the bell');
    expect(deliveryNotes(), '');
  });

  test('a price shows once the admin has agreed it', () {
    expect(Booking.priceText('', 'pending'), 'To be agreed');
    expect(Booking.priceText('£25', 'active'), '£25');
    expect(Booking.priceText('', 'complete'), '–');
    expect(Booking.priceOf({}), '');
  });

  for (final (width, scale) in [(390.0, 1.0), (320.0, 1.6)]) {
    testWidgets('every service fits and books ($width x$scale)',
        (tester) async {
      await open(tester, const DeliveryHomeScreen(),
          size: Size(width, 844), scale: scale);
      for (final s in deliveryServices) {
        await tester.ensureVisible(find.text(s['name']!));
        await tester.pumpAndSettle();
        await tester.tap(find.text(s['name']!));
        await tester.pumpAndSettle();
        final b = tester.widget<BookingScreen>(find.byType(BookingScreen));
        expect([b.service, b.category], [s['name'], 'Delivery']);
        expect(find.text('PICKUP LOCATION *'), findsOneWidget);
        expect(find.text('DESTINATION *'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();
      }
    });
  }

  for (final (service, wanted, others) in [
    (
      'Food & Restaurant Pickup',
      ['Type your list or add a photo of it'],
      ['Please select a pickup time', 'Please choose the size of your load']
    ),
    (
      'Airport Transfer',
      ['Please select a pickup time'],
      ['Type your list or add a photo of it', 'Please choose the size of your load']
    ),
    (
      'House Moving',
      ['Please choose the size of your load'],
      ['Please select a pickup time', 'Type your list or add a photo of it']
    ),
  ]) {
    testWidgets('$service asks for what it needs', (tester) async {
      await open(tester, form(service));
      await tester.tap(find.text('Send Booking'));
      await tester.pump();
      for (final m in [
        'Please pin the pickup location on the map',
        'Please pin the destination on the map',
        ...wanted
      ]) {
        expect(find.text(m), findsOneWidget);
      }
      for (final m in others) {
        expect(find.text(m), findsNothing);
      }
    });
  }

  testWidgets('the size of the load can be chosen', (tester) async {
    await open(tester, form('House Moving'));
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('One room').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    expect(find.text('One room'), findsOneWidget);
    expect(tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isTrue);
  });

  testWidgets('the admin types the agreed price', (tester) async {
    String? saved;
    await open(
        tester,
        Builder(
            builder: (context) => TextButton(
                onPressed: () async => saved = await showDialog<String>(
                    context: context,
                    builder: (_) => const PriceDialog(current: '£20')),
                child: const Text('open'))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Pounds (£)'), findsOneWidget);
    expect(find.text('20'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'about 80');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('only the amount'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cedis (GH₵)').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), ' 80 ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(saved, 'GH₵ 80');
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(saved, isNull);
  });
}
