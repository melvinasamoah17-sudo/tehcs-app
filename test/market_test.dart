import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tehcs_app/screens/market/market_basket_screen.dart';
import 'package:tehcs_app/screens/market/market_home_screen.dart';
import 'package:tehcs_app/screens/market/market_orders_screen.dart';
import 'package:tehcs_app/services/market_service.dart';
import 'package:tehcs_app/services/payment_service.dart';
import 'package:tehcs_app/services/place_search.dart';

const _slot = '09:00 to 12:00';
const _place = PickedPlace('1 Oxford Street, Osu', 5.55612, -0.18234);

Future<void> settle(WidgetTester t) => t.pumpAndSettle(
    const Duration(milliseconds: 100),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 8));

void main() {
  late FakeFirebaseFirestore db;
  late MarketService market;
  late MarketBasket basket;
  // A Monday morning.
  late DateTime now;

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = FakeFirebaseFirestore();
    now = DateTime.utc(2027, 1, 4, 9);
    market = MarketService(
        db: db,
        uid: () => 'efua',
        email: () => 'efua@example.com',
        now: () => now);
    basket = MarketBasket();
    await db.collection('clients').doc('efua').set(
        {'name': 'Efua Asante', 'phone': '0241234567'});
    await db.collection('market_settings').doc('main').set({
      'open': true, 'expressOn': true, 'feePercent': 10, 'feeMin': 20, //
      'expressFee': 15, 'expressUntil': '15:00', 'expressHours': 4,
      'slots': [_slot, '14:00 to 17:00'], 'closedDays': [7],
      'scheduleDays': 7, 'prebookDays': 30,
    });
    await db.collection('market_areas').doc('osu').set(
        {'name': 'Osu', 'city': 'Accra', 'fee': 30, 'active': true});
    await db.collection('market_areas').doc('far').set(
        {'name': 'Far away', 'city': 'Accra', 'fee': 90, 'active': false});
    for (final (id, name, category, price, unit, more) in [
      ('tom', 'Tomatoes', 'vegetables', 45.5, '1 olonka', {}),
      ('yam', 'Yam', 'staples', 120, '3 tubers', {}),
      ('okra', 'Okra', 'vegetables', 10, '1 bowl', {'available': false}),
      ('kobi', 'Kobi', 'fish', null, '', {}),
      ('gone', 'Hidden thing', 'fish', 5, '1', {'active': false}),
    ]) {
      await db.collection('market_products').doc(id).set({
        'name': name, 'category': category, 'price': price, 'unit': unit, //
        'active': true, 'available': true, ...more
      });
    }
  });

  Future<List<MarketProduct>> products() => market.products().first;
  Future<Map<String, dynamic>> only() async =>
      (await db.collection('market_orders').get()).docs.single.data();
  Future<MarketCheckout> checkout(
          {int day = 5, String slot = _slot, bool express = false}) async =>
      MarketCheckout(
          name: 'Efua Asante',
          phone: '0241234567',
          place: _place,
          detail: 'Blue gate',
          area: (await market.areas().first).single,
          day: DateTime.utc(2027, 1, day),
          slot: slot,
          express: express,
          payment: 'MTN MoMo');

  Future<void> open(WidgetTester t, Widget page,
      {Size size = const Size(400, 3000), double scale = 1}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(
                size: size, textScaler: TextScaler.linear(scale)),
            child: page)));
    await settle(t);
  }

  test('closed until the admin opens it', () async {
    await db.collection('market_settings').doc('main').delete();
    final s = await market.settings().first;
    expect([s.open, s.expressOn, s.slots.isEmpty], [false, false, true]);
  });

  test('the shopping fee is 10%, at least GH₵ 20', () {
    const s = MarketSettings();
    expect([for (final n in [0.0, 50.0, 200.0, 200.1, 455.55]) s.shoppingFee(n)],
        [0, 20, 20, 20.01, 45.56]);
  });

  test('scheduled, pre-booked and days without delivery', () {
    const s = MarketSettings(closedDays: [7]);
    String? at(int month, int day) =>
        s.kindOf(DateTime.utc(2027, month, day), now);
    expect(at(1, 3), isNull); // yesterday
    expect(at(1, 4), isNull); // today is only for express
    expect(at(1, 5), 'scheduled');
    expect(at(1, 10), isNull); // a Sunday
    expect(at(1, 11), 'scheduled');
    expect(at(1, 12), 'prebooked');
    expect(at(2, 3), 'prebooked');
    expect(at(2, 4), isNull);
  });

  test('express stops at the time the admin set', () {
    const s = MarketSettings(expressOn: true, closedDays: [7]);
    expect(s.expressNow(DateTime.utc(2027, 1, 4, 14, 59)), isTrue);
    expect(s.expressNow(DateTime.utc(2027, 1, 4, 15)), isFalse);
    expect(s.expressNow(DateTime.utc(2027, 1, 3, 9)), isFalse);
    expect(const MarketSettings().expressNow(now), isFalse);
  });

  test('only products with a price and a unit are shown', () async {
    expect([for (final p in await products()) p.name],
        ['Okra', 'Tomatoes', 'Yam']);
  });

  test('an order keeps prices, fees and the delivery', () async {
    basket.set('tom', 3);
    basket.set('yam', 1);
    await market.order(basket.lines(await products()), await checkout(), 312.15);
    final o = await only();
    expect(o['itemsTotal'], 256.5);
    expect(o['shoppingFee'], 25.65);
    expect([o['deliveryFee'], o['expressFee'], o['total']], [30, 0, 312.15]);
    expect([o['kind'], o['day'], o['slot']], ['scheduled', '2027-01-05', _slot]);
    expect(o['address'], 'Blue gate, 1 Oxford Street, Osu');
    expect([o['status'], o['uid'], o['area']], ['placed', 'efua', 'Osu']);
    expect(o['items'][0], {
      'productId': 'tom', 'name': 'Tomatoes', 'unit': '1 olonka', //
      'price': 45.5, 'qty': 3
    });
    expect((o['ref'] as String).length, 6);
  });

  test('nothing is ordered when something changed', () async {
    basket.set('yam', 1);
    final lines = basket.lines(await products());
    final c = await checkout();
    Future<void> refused(MarketCheckout c, String text, [double sum = 170]) =>
        expectLater(
            market.order(lines, c, sum),
            throwsA(isA<MarketException>()
                .having((e) => e.message, 'message', contains(text))));
    await refused(await checkout(day: 10), 'another time');
    await refused(await checkout(slot: 'midnight'), 'another time');
    final express = await checkout(day: 4, express: true);
    now = DateTime.utc(2027, 1, 4, 16);
    await refused(express, 'another time', 185);
    final yam = db.collection('market_products').doc('yam');
    await yam.update({'price': 130});
    await refused(c, 'The new total is GH₵ 180.00');
    await yam.update({'available': false});
    await refused(c, 'Yam is not at the market now');
    await yam.update({'available': true, 'price': 120});
    await db.collection('market_areas').doc('osu').update({'active': false});
    await refused(c, 'area');
    expect((await db.collection('market_orders').get()).docs, isEmpty);
    expect(await market.hasOrders(), isFalse);
  });

  test('the basket is still there after closing the app', () async {
    basket.set('tom', 2);
    basket.set('yam', 99);
    await Future<void>.delayed(Duration.zero);
    final again = MarketBasket();
    await again.load();
    expect([again.of('tom'), again.of('yam')], [2, marketMaxOfOne]);
  });

  testWidgets('choose, order and see the order', (t) async {
    await open(t, MarketHomeScreen(service: market, basket: basket));
    expect(find.text('Kobi'), findsNothing);
    expect(find.text('Not at the market now'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'yam');
    await settle(t);
    expect(find.text('Tomatoes'), findsNothing);
    await t.tap(find.text('Add'));
    await settle(t);
    await t.tap(find.byTooltip('One more Yam'));
    await settle(t);
    expect(find.text('Basket: 2 items, about GH₵ 240.00'), findsOneWidget);

    var asked = 0;
    await open(
        t,
        MarketBasketScreen(
            service: market,
            basket: basket,
            pick: (_, __, ___) async => _place,
            askForAlerts: () async => asked++));
    await t.tap(find.text('Send order'));
    await settle(t);
    for (final missing in [
      'Please choose your area.',
      'Please pin the place on the map.',
      'Please choose a day.',
      'Please choose a time.',
      'Please choose how to pay.',
    ]) {
      expect(find.text(missing), findsOneWidget, reason: missing);
    }
    expect((await db.collection('market_orders').get()).docs, isEmpty);

    await t.tap(find.text('Area'));
    await settle(t);
    expect(find.textContaining('Far away'), findsNothing);
    await t.tap(find.text('Osu, GH₵ 30.00').last);
    await settle(t);
    await t.tap(find.text('Tap to pin it on the map'));
    await settle(t);
    await t.tap(find.text('Choose the day'));
    await settle(t);
    await t.tap(find.text('OK'));
    await settle(t);
    expect(find.text('Tue 5 January'), findsOneWidget);
    await t.tap(find.text(_slot));
    await t.tap(find.text('MTN MoMo'));
    await t.tap(find.text('Leave it out'));
    await settle(t);
    expect(find.text('GH₵ 294.00'), findsOneWidget); // 240 + 24 + 30
    await t.tap(find.text('Send order'));
    await settle(t);
    expect(find.textContaining('Your order was sent.'), findsOneWidget);
    final o = await only();
    expect([o['total'], o['ask'], o['customerName']], [294, false, 'Efua Asante']);
    expect([asked, basket.of('yam')], [1, 0]);
    expect(await market.hasOrders(), isTrue);
  });

  testWidgets('express today costs extra and is gone after the time',
      (t) async {
    basket.set('yam', 1);
    Widget page() => MarketBasketScreen(
        service: market,
        basket: basket,
        pick: (_, __, ___) async => _place,
        askForAlerts: () async {});
    await open(t, page());
    await t.tap(find.text('Area'));
    await settle(t);
    await t.tap(find.text('Osu, GH₵ 30.00').last);
    await settle(t);
    await t.tap(find.text('Tap to pin it on the map'));
    await settle(t);
    await t.tap(find.text('Express today, + GH₵ 15.00'));
    await t.tap(find.text('Bank transfer'));
    await settle(t);
    await t.tap(find.text('Send order'));
    await settle(t);
    final o = await only();
    expect([o['kind'], o['day'], o['slot'], o['expressFee'], o['total']],
        ['express', '2027-01-04', '', 15, 185]);
    now = DateTime.utc(2027, 1, 4, 15, 1);
    basket.set('yam', 1);
    await open(t, page());
    expect(find.textContaining('Express today'), findsNothing);
  });

  testWidgets('pay, follow and cancel an order', (t) async {
    basket.set('yam', 1);
    await market.order(basket.lines(await products()), await checkout(), 170);
    final d = (await db.collection('market_orders').get()).docs.single.reference;
    await open(t,
        MarketOrdersScreen(service: market, payments: PaymentService(db: db)));
    expect(find.text('Waiting for TEHCS'), findsOneWidget);
    await d.update({'status': 'confirmed', 'payInfo': 'MoMo 055'});
    await settle(t);
    expect(find.text('Please pay'), findsOneWidget);
    expect(find.text('MoMo 055'), findsOneWidget);
    expect(find.text('Cancel order'), findsOneWidget);
    await d.update({
      'payState': {
        'id': 'p', 'by': 'manual', 'status': 'paid', 'amount': 17000, //
        'currency': 'GHS', 'refunded': 0, 'test': false
      }
    });
    await settle(t);
    expect(find.text('Paid. We shop soon'), findsOneWidget);
    expect(find.text('MoMo 055'), findsNothing);
    expect(find.text('Cancel order'), findsNothing);
    await d.update({'status': 'on_the_way'});
    await settle(t);
    expect(find.text('On the way to you'), findsOneWidget);
    await d.update({'status': 'placed', 'payState': null});
    await settle(t);
    await t.tap(find.text('Cancel order'));
    await settle(t);
    await t.tap(find.text('Cancel the order'));
    await settle(t);
    final o = await only();
    expect([o['status'], (o['history'] as List).length], ['cancelled', 2]);
  });

  testWidgets('closed, and the admin preview', (t) async {
    await db.collection('market_settings').doc('main').update({'open': false});
    await open(t, MarketHomeScreen(service: market, basket: basket));
    expect(find.textContaining('The market is closed'), findsOneWidget);
    await open(
        t, MarketHomeScreen(service: market, basket: basket, preview: true));
    expect(find.text('Tomatoes'), findsOneWidget);
  });

  testWidgets('everything fits a small phone with large text', (t) async {
    basket.set('yam', 50);
    basket.set('tom', 2);
    await market.order(basket.lines(await products()), await checkout(),
        marketItems(basket.lines(await products())) * 1.1 + 30);
    await (await db.collection('market_orders').get())
        .docs
        .single
        .reference
        .update({'status': 'confirmed', 'payInfo': 'MTN MoMo 0551234567 TEHCS'});
    for (final page in [
      MarketHomeScreen(service: market, basket: basket),
      MarketBasketScreen(service: market, basket: basket),
      MarketOrdersScreen(service: market, payments: PaymentService(db: db)),
    ]) {
      await open(t, page, size: const Size(320, 568), scale: 1.6);
      expect(t.takeException(), isNull, reason: '$page');
      for (var i = 0; i < 8; i++) {
        await t.drag(find.byType(Scrollable).first, const Offset(0, -450));
        await settle(t);
        expect(t.takeException(), isNull, reason: '$page scrolled');
      }
    }
  });
}
