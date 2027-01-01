import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:tehcs_app/models/booking.dart';
import 'package:tehcs_app/screens/payment/payment_screen.dart';
import 'package:tehcs_app/services/fashion_service.dart';
import 'package:tehcs_app/services/payment_service.dart';
import 'package:tehcs_app/widgets/pay_box.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late FakeFirebaseFirestore db;
  setUp(() => db = FakeFirebaseFirestore());

  Map<String, dynamic> payment([Map<String, dynamic> x = const {}]) => {
        'ref': 'ABCD2345',
        'uid': 'u1',
        'what': 'Deep Cleaning',
        'customer': 'Ama',
        'method': 'Card ending 4242',
        'status': 'paid',
        'amount': 120050,
        'refunded': 0,
        'currency': 'GBP',
        'test': false,
        'parts': [],
        'createdAt': Timestamp.now(),
        'paidAt': Timestamp.now(),
        ...x
      };

  // The same list is checked against functions/payments.js.
  test('only one clear amount counts as a price', () {
    const cases = {
      '£25': '£25.00',
      '25 GBP': '£25.00',
      '£1,200.50': '£1200.50',
      '£25.5': '£25.50',
      'GH₵ 80': 'GH₵ 80.00',
      'ghs 80.00': 'GH₵ 80.00',
      '80': 'null',
      '£25 per hour': 'null',
      '£25-30': 'null',
      '£0': 'null',
      '£1,20': 'null',
      '£25 GBP': 'null',
      '': 'null',
      '-£5': 'null',
      '£1.234': 'null',
    };
    cases.forEach((text, want) =>
        expect('${Money.parse(text)}', want, reason: text));
  });

  test('a booking can be paid once its price is agreed', () async {
    Future<Booking> booking(Map<String, dynamic> d) async {
      await db.doc('bookings/b').set(d);
      return Booking.fromFirestore(await db.doc('bookings/b').get());
    }

    expect((await booking({'uid': 'u1'})).due, isNull);
    expect('${(await booking({'agreedPrice': '£25'})).due}', '£25.00');
    expect(
        (await booking({'agreedPrice': '£25', 'status': 'cancelled'})).due,
        isNull);
    final paid = await booking({
      'agreedPrice': '£25',
      'payState': {'status': 'paid', 'amount': 2500, 'by': 'stripe'}
    });
    expect([paid.pay.paid, paid.pay.byCard], [true, true]);
  });

  Future<void> show(WidgetTester t, Widget w, {double scale = 1}) async {
    t.view.physicalSize = const Size(320, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
        builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!),
        home: w is PayBox ? Scaffold(body: w) : w));
    await t.pumpAndSettle();
  }

  testWidgets('Pay now shows only while it is switched on', (t) async {
    await db.doc('payment_settings/main').set({'GBP': false});
    await show(
        t,
        PayBox(
            kind: 'booking',
            id: 'b',
            state: const PayState(),
            due: const Money(2500, 'GBP'),
            service: PaymentService(db: db, uid: () => 'u1')));
    expect(find.byType(FilledButton), findsNothing);
    expect(find.text('Arrange payment on WhatsApp'), findsOneWidget);
    await db.doc('payment_settings/main').set({'GBP': true});
    await t.pumpAndSettle();
    expect(find.text('Pay £25.00 now by card'), findsOneWidget);
  });

  testWidgets('paying opens the page and checks when the customer is back',
      (t) async {
    await db.doc('payment_settings/main').set({'GBP': true});
    final calls = <String>[];
    final links = <Uri>[];
    var status = 'pending';
    await show(
        t,
        scale: 1.6,
        PayBox(
            kind: 'booking',
            id: 'b',
            state: const PayState(),
            due: const Money(2500, 'GBP'),
            name: 'order ABC234',
            openLink: (_, l) async {
              links.add(l);
              return true;
            },
            service: PaymentService(
                db: db,
                uid: () => 'u1',
                open: (u) async {
                  calls.add('$u');
                  return true;
                },
                call: (name, data) async {
                  calls.add('$name $data');
                  return name == 'startPayment'
                      ? {'url': 'https://checkout/x', 'paymentId': 'p1'}
                      : {'status': status};
                })));
    await t.tap(find.text('Arrange payment on WhatsApp'));
    expect(links.single.path, '/447448468070');
    expect(links.single.queryParameters['text'],
        contains('pay £25.00 for my order ABC234'));
    await t.tap(find.byType(FilledButton));
    await t.pumpAndSettle();
    expect(calls,
        ['startPayment {kind: booking, id: b}', 'https://checkout/x']);
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await t.pumpAndSettle();
    expect(calls.last, 'checkPayment {paymentId: p1}');
    expect(find.textContaining('not paid yet'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a payment that takes days cannot be paid twice', (t) async {
    await db.doc('payment_settings/main').set({'GBP': true});
    final calls = <String>[];
    await show(
        t,
        scale: 1.6,
        PayBox(
            kind: 'fashion',
            id: 'o',
            state: PayState.of({
              'id': 'p9',
              'by': 'stripe',
              'status': 'processing',
              'amount': 800,
              'currency': 'GBP'
            }),
            due: const Money(800, 'GBP'),
            service: PaymentService(
                db: db,
                uid: () => 'u1',
                call: (name, data) async {
                  calls.add('$name $data');
                  return {'status': 'processing'};
                })));
    expect(find.byType(FilledButton), findsNothing);
    expect(find.textContaining('£8.00 is on its way'), findsOneWidget);
    await t.tap(find.text('Check again'));
    await t.pumpAndSettle();
    expect(calls, ['checkPayment {paymentId: p9}']);
    expect(t.takeException(), isNull);
  });

  testWidgets('a page that is not https is never opened', (t) async {
    final s = PaymentService(
        db: db,
        uid: () => 'u1',
        open: (_) async => fail('opened'),
        call: (_, __) async => {'url': 'http://x', 'paymentId': 'p'});
    await expectLater(s.pay('booking', 'b'), throwsA(isA<PaymentException>()));
  });

  testWidgets('receipt and list show what was paid', (t) async {
    final s = PaymentService(db: db, uid: () => 'u1');
    await db.doc('payments/p1').set(payment({'refunded': 50, 'status': 'part_refunded', 'test': true}));
    await db.doc('payments/p2').set(payment({'status': 'expired', 'what': 'Not finished'}));
    await db.doc('payments/p3').set(payment({'uid': 'u2', 'what': 'Someone else'}));
    await show(t, MyPaymentsScreen(service: s), scale: 1.6);
    expect(find.text('Deep Cleaning'), findsOneWidget);
    expect(find.text('Not finished'), findsNothing);
    expect(find.text('Someone else'), findsNothing);
    await t.tap(find.text('Deep Cleaning'));
    await t.pumpAndSettle();
    expect(find.text('ABCD2345'), findsOneWidget);
    expect(find.text('£0.50'), findsOneWidget);
    expect(find.textContaining('No real money'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('the finance page adds up each country without tests',
      (t) async {
    await db.doc('payments/a').set(payment({'refunded': 50, 'status': 'part_refunded'}));
    await db.doc('payments/b').set(payment({'amount': 1000}));
    await db.doc('payments/c').set(payment({'test': true}));
    await db.doc('payments/d').set(payment({'status': 'pending'}));
    await db.doc('payments/e').set(payment({'currency': 'GHS', 'amount': 8000}));
    await show(
        t,
        Scaffold(
            body: PaymentsOverview(
                service: PaymentService(db: db, uid: () => 'admin'))));
    expect(find.text('£1210.00'), findsOneWidget);
    expect(find.text('GH₵ 80.00'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  test('an order paid by hand gets a payment record, and it can be undone',
      () async {
    final shop = FashionService(db: db, uid: () => 'admin', email: () => '');
    Future<void> order(Map<String, dynamic> x) => db.doc('fashion_orders/o').set({
          'ref': 'ABC234',
          'uid': 'u1',
          'currency': 'GBP',
          'delivery': true,
          'payment': 'Bank transfer',
          'items': [],
          'itemsTotal': 49.99,
          'deliveryFee': 4.5,
          'status': 'confirmed',
          'paid': false,
          ...x
        });
    Future<FashionOrder> now() async => (await shop.orderNow('o'))!;
    await order({'deliveryFee': null});
    expect((await now()).due, isNull);
    await order({});
    expect('${(await now()).due}', '£54.49');
    await shop.setPaid(await now(), true);
    var o = await now();
    expect([o.paid, o.pay.by, o.pay.amount, o.due], [true, 'manual', 5449, null]);
    final p = (await db.doc('payments/${o.pay.id}').get()).data()!;
    expect([p['provider'], p['status'], p['amount'], p['uid']],
        ['manual', 'paid', 5449, 'u1']);
    await shop.setPaid(o, false);
    o = await now();
    expect([o.paid, o.pay.id], [false, '']);
    expect((await db.collection('payments').get()).docs.single['status'], 'void');

    await order({
      'paid': true,
      'payState': {'id': 'x', 'by': 'stripe', 'status': 'paid', 'amount': 5449}
    });
    await expectLater(shop.setPaid(await now(), false),
        throwsA(isA<FashionException>()));
  });
}
