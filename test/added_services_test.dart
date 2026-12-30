import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:tehcs_app/screens/booking_screen.dart';
import 'package:tehcs_app/screens/cleaning/cleaning_home_screen.dart';
import 'package:tehcs_app/screens/construction/construction_home_screen.dart';
import 'package:tehcs_app/screens/delivery/delivery_home_screen.dart';
import 'package:tehcs_app/screens/homecare/homecare_home_screen.dart';
import 'package:tehcs_app/screens/beauty/beauty_home_screen.dart';
import 'package:tehcs_app/screens/laundry/laundry_home_screen.dart';
import 'package:tehcs_app/screens/services_screen.dart';
import 'package:tehcs_app/services/added_services.dart';

AddedService service(String name, String category) => AddedService(
    name: name, category: category, icon: '🧺', desc: 'About $name.');

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  tearDown(() => AddedServices.list.value = const []);

  test('reads what the admin typed and fills the gaps', () {
    final s =
        AddedService.fromMap({'name': ' Ironing ', 'division': 'Cleaning'});
    expect(s!.name, 'Ironing');
    expect([s.icon, s.duration], ['📋', 'Flexible']);
    expect(AddedService.fromMap({'name': ' ', 'division': 'Cleaning'}), isNull);
    expect(AddedService.fromMap({'name': 'Ironing'}), isNull);
    expect(
        AddedService.fromMap(
                {'name': 'A', 'division': 'Medical', 'icon': 'broom'})!
            .icon,
        '📋');
  });

  test('counts added services once', () {
    final before = ServicesScreen.countFor('Cleaning');
    AddedServices.list.value = [
      service('Curtain Washing', 'Cleaning'),
      service('curtain washing', 'Cleaning'),
      service('Deep Cleaning', 'Cleaning'), // built in already
      service('Pet Sitting', 'Non-Medical'),
    ];
    expect(ServicesScreen.countFor('Cleaning'), before + 1);
  });

  Future<void> open(WidgetTester tester, Widget page,
      {double scale = 1}) async {
    tester.view.physicalSize = const Size(390, 844);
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

  for (final (page, category) in [
    (const CleaningHomeScreen(), 'Cleaning'),
    (const HomecareHomeScreen(), 'Home Care'),
    (const LaundryHomeScreen(), 'Laundry'),
    (const DeliveryHomeScreen(), 'Delivery'),
    (const BeautyHomeScreen(), 'Beauty Care'),
    (const ConstructionHomeScreen(), 'Construction'),
  ]) {
    testWidgets('$category page shows one added while it is open',
        (tester) async {
      await open(tester, page);
      AddedServices.list.value = [
        service('Brand New Job', category),
        service('Elsewhere', 'Medical'),
      ];
      await tester.pump();
      await tester.scrollUntilVisible(find.text('Brand New Job'), 400,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('🧺'), findsOneWidget);
      expect(find.text('Elsewhere'), findsNothing);
    });
  }

  for (final category in AddedServices.categories) {
    testWidgets('$category tab: the added card opens booking', (tester) async {
      AddedServices.list.value = [service('Brand New Job', category)];
      await open(tester, ServicesScreen(initialCategory: category));
      // One step back from the first card is the last one.
      await tester.tap(find.byIcon(Icons.arrow_back_ios_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Brand New Job'));
      await tester.pumpAndSettle();
      final booking = tester.widget<BookingScreen>(find.byType(BookingScreen));
      expect([booking.service, booking.category], ['Brand New Job', category]);
    });
  }

  testWidgets('removing the card being looked at is safe', (tester) async {
    AddedServices.list.value = [
      service('One', 'Medical'),
      service('Two', 'Medical')
    ];
    await open(tester, const ServicesScreen(initialCategory: 'Medical'));
    await tester.tap(find.byIcon(Icons.arrow_back_ios_rounded));
    await tester.pumpAndSettle();
    expect(find.text('More Medical Services'), findsOneWidget);
    AddedServices.list.value = const [];
    await tester.pumpAndSettle();
    expect(find.text('More Medical Services'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('search in All finds it, and long text fits', (tester) async {
    AddedServices.list.value = [
      AddedService(
          name: 'Curtain Washing And Rehanging For Large Family Homes',
          category: 'Cleaning',
          desc: 'Long words here. ' * 18)
    ];
    await open(tester, const ServicesScreen());
    await tester.enterText(find.byType(TextField).first, 'curtain');
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Curtain Washing'), findsOneWidget);
    await open(tester,
        const ServicesScreen(key: ValueKey(2), initialCategory: 'Cleaning'),
        scale: 1.3);
    await tester.tap(find.byIcon(Icons.arrow_back_ios_rounded));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
