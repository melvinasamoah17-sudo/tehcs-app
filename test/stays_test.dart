import 'dart:convert';
import 'dart:typed_data';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tehcs_app/screens/stays/my_stays_screen.dart';
import 'package:tehcs_app/screens/stays/stay_book_screen.dart';
import 'package:tehcs_app/screens/stays/stay_calendar.dart';
import 'package:tehcs_app/screens/stays/stay_earnings_screen.dart';
import 'package:tehcs_app/screens/stays/stay_form.dart';
import 'package:tehcs_app/screens/stays/stay_owner_screen.dart';
import 'package:tehcs_app/screens/stays/stay_screen.dart';
import 'package:tehcs_app/screens/stays/stays_home_screen.dart';
import 'package:tehcs_app/services/payment_service.dart';
import 'package:tehcs_app/services/place_search.dart';
import 'package:tehcs_app/services/region_service.dart';
import 'package:tehcs_app/services/stay_booking.dart';
import 'package:tehcs_app/services/stay_money.dart';
import 'package:tehcs_app/services/stay_service.dart';

const _owner = StayOwner(id: 'ama', name: 'Ama Homes', status: 'approved');
const StayAddress _at = (
  detail: 'Flat 2',
  place: PickedPlace('1 Oxford Street, Osu', 5.55612, -0.18234)
);
const _flat = StayProperty(
  title: 'Bright 2-bedroom flat',
  type: 'Apartment',
  description: 'Close to the beach.',
  cityId: 'accra',
  city: 'Accra',
  region: 'Greater Accra Region',
  country: 'Ghana',
  currency: 'GHS',
  area: 'Osu',
  lengths: ['short', 'weekly', 'monthly'],
  facilities: ['Wi-Fi', 'Backup power'],
  nightly: 450,
  weekly: 2800,
  monthly: 9500,
  guests: 4,
  bedrooms: 2,
  beds: 3,
);

// A 1 by 1 pixel picture.
final _pixel = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

Future<void> settle(WidgetTester t) => t.pumpAndSettle(
    const Duration(milliseconds: 100),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 8));

void main() {
  late FakeFirebaseFirestore db;
  late StayService stays;
  late String user;
  late List<String> deleted;

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    RegionService.notifier.value = AppRegion.ghana;
    db = FakeFirebaseFirestore();
    user = 'ama';
    deleted = [];
    var photo = 0;
    stays = StayService(
        db: db,
        uid: () => user,
        email: () => '$user@example.com',
        upload: (path, _) async {
          expect(path, startsWith('stays/$user/'));
          return 'https://example.com/${photo++}.jpg';
        },
        deletePhoto: (u) async => deleted.add(u));
    for (final (id, name, country, currency, active) in [
      ('accra', 'Accra', 'Ghana', 'GHS', true),
      ('kumasi', 'Kumasi', 'Ghana', 'GHS', true),
      ('london', 'London', 'United Kingdom', 'GBP', true),
      ('old', 'Closed city', 'Ghana', 'GHS', false),
    ]) {
      await db.collection('stay_cities').doc(id).set({
        'name': name,
        'region': id == 'accra' ? 'Greater Accra Region' : 'Region',
        'country': country,
        'currency': currency,
        'active': active
      });
    }
  });

  Future<void> set(Map<String, dynamic> m) =>
      db.collection('stay_settings').doc('main').set(m);
  Future<Map<String, dynamic>> only(String path) async =>
      (await db.collection(path).get()).docs.single.data();
  Map<String, dynamic> paid(int amount, [Map<String, dynamic> x = const {}]) => {
        'id': 'pay', 'by': 'manual', 'status': 'paid', 'amount': amount, //
        'currency': 'GHS', 'refunded': 0, 'test': false, ...x
      };
  Future<StayProperty> add({String status = 'approved'}) async {
    await stays.save(_flat, _owner, _at, newPhotos: [_pixel]);
    final d = (await db.collection('stay_properties').get()).docs.last;
    await d.reference.update({'status': status});
    return StayProperty.fromMap(d.id, {...d.data(), 'status': status});
  }

  Future<void> open(WidgetTester t, Widget page,
      {Size size = const Size(400, 3400), double scale = 1}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(
                size: size, textScaler: TextScaler.linear(scale)),
            child: page)));
    await settle(t);
  }

  test('everything is off until the admin switches it on', () async {
    final s = await stays.settings().first;
    expect([s.open, s.ownersOpen, s.monthly], [false, false, false]);
    expect([s.commissionShort, s.commissionMonthly], [12, 8]);
    expect(s.cancellation, contains('7 days before check-in'));
    expect(s.cancellation, contains('2 days before and you get half back'));
    expect(s.commission, isNot(contains('8%')));
  });

  test('a new place waits for TEHCS and hides its exact address', () async {
    expect(await stays.save(_flat, _owner, _at, newPhotos: [_pixel]), true);
    final p = await only('stay_properties');
    expect([p['status'], p['ownerId'], p['ownerName'], p['ownerOk']],
        ['pending', 'ama', 'Ama Homes', true]);
    expect([p['lat'], p['lng']], [5.56, -0.18]);
    expect(p.values.join(), isNot(contains('Oxford')));
    expect(p['images'], ['https://example.com/0.jpg']);
    final a = await only('stay_private');
    expect([a['address'], a['detail'], a['lat']],
        ['1 Oxford Street, Osu', 'Flat 2', 5.55612]);
    expect(await stays.find(cityId: 'accra'), isEmpty);
  });

  test('a new price stays visible, new words are checked again', () async {
    final p = await add();
    StayProperty edit(Map<String, dynamic> m) =>
        StayProperty.fromMap(p.id, {...p.toMap(), ...m});
    final at = await stays.address(p.id);
    expect(at!.detail, 'Flat 2');
    expect(
        await stays.save(edit({'nightly': 500}), _owner, at,
            old: p, oldAt: at),
        false);
    expect((await stays.find(cityId: 'accra')).single.nightly, 500);
    expect(await stays.find(country: 'Ghana'), hasLength(1));
    expect(await stays.find(cityId: 'kumasi'), isEmpty);

    expect(
        await stays.save(edit({'title': 'Palace'}), _owner, at,
            old: p, oldAt: at),
        true);
    expect((await only('stay_properties'))['status'], 'pending');
    await db.doc('stay_properties/${p.id}').update({'status': 'approved'});
    // Another address on its own counts too.
    expect(
        await stays.save(edit({}), _owner, (detail: 'Flat 9', place: at.place),
            old: p, oldAt: at),
        true);
    expect((await only('stay_private'))['detail'], 'Flat 9');
  });

  test('photos are cleaned up after a failure and after deleting', () async {
    final broken = StayService(
        db: db,
        uid: () => 'ama',
        email: () => '',
        upload: (path, b) async =>
            b.isEmpty ? throw Exception('no') : 'https://example.com/x.jpg',
        deletePhoto: (u) async => deleted.add(u));
    await expectLater(
        broken.save(_flat, _owner, _at, newPhotos: [_pixel, Uint8List(0)]),
        throwsException);
    expect(deleted, ['https://example.com/x.jpg']);
    expect((await db.collection('stay_properties').get()).docs, isEmpty);

    await add();
    await db.collection('stay_owners').doc('ama').set({'name': 'Ama'});
    await stays.deleteAllMine();
    for (final c in ['stay_properties', 'stay_private', 'stay_owners']) {
      expect((await db.collection(c).get()).docs, isEmpty);
    }
    expect(deleted, hasLength(2));
  });

  test('monthly prices show only while TEHCS offers them', () {
    const off = StaySettings(), on = StaySettings(monthly: true);
    expect(_flat.prices(off),
        [('GH₵ 450', 'night'), ('GH₵ 2,800', 'week')]);
    expect(_flat.prices(on).last, ('GH₵ 9,500', 'month'));
    expect(_flat.offered(off), ['short', 'weekly']);
    expect(stayMoney(1234567.5, 'GBP'), '£1,234,567.50');
    expect(stayMoney(100, 'NGN'), 'NGN 100');
  });

  StayDates inDays(int a, int b) => StayDates(
      stayToday().add(Duration(days: a)), stayToday().add(Duration(days: b)));
  Future<void> ask(StayProperty p, StayDates d) =>
      stays.request(p, const StaySettings(), d,
          guests: 2,
          name: 'Efua',
          phone: '0241234567',
          note: 'Late',
          total: stayTotal(p, const StaySettings(), d.nights)!);

  test('the price follows the length of stay', () {
    const off = StaySettings(), on = StaySettings(monthly: true);
    double? cost(List<String> lengths, int n, [StaySettings s = off]) =>
        stayTotal(
            StayProperty.fromMap('', {..._flat.toMap(), 'lengths': lengths}),
            s,
            n);
    expect(cost(['short'], 3), 1350);
    expect(cost(['short'], 28), null);
    expect(cost(['short', 'weekly'], 6), 2700);
    expect(cost(['short', 'weekly'], 7), 2800);
    expect(cost(['short', 'weekly'], 10), 4000);
    expect(cost(['weekly'], 5), null);
    expect(cost(['extended'], 13), null);
    expect(cost(['extended'], 35), 14000);
    expect(cost(['extended', 'monthly'], 30), 12000);
    expect(cost(['extended', 'monthly'], 30, on), 9500);
    final two = StayProperty.fromMap('', {..._flat.toMap(), 'minNights': 2});
    expect(stayTotal(two, off, 1), null);
    expect(stayWhyNot(two, off, 1), contains('at least 2'));
  });

  test('nights are days, also when the clock changes', () {
    final d = StayDates(stayParse('2027-03-27')!, stayParse('2027-03-30')!);
    expect(d.list, ['2027-03-27', '2027-03-28', '2027-03-29']);
    // Arriving on the day another guest leaves is fine.
    expect(d.free({'2027-03-26', '2027-03-30'}), true);
    expect(d.free({'2027-03-29'}), false);
  });

  test('a request keeps the phone away from the owner', () async {
    final p = await add();
    user = 'efua';
    await ask(p, inDays(10, 13));
    final b = await only('stay_bookings');
    expect([b['status'], b['ownerId'], b['nights'], b['total']],
        ['requested', 'ama', 3, 1350]);
    expect(b.values.join(), isNot(contains('0241234567')));
    expect((await only('stay_contacts'))['phone'], '0241234567');
    expect((await stays.myStays().first).single.coming, true);

    // Nights that went in the meantime, and a new price.
    await db.doc('stay_calendar/${p.id}').set({
      'booked': {stayIso(inDays(11, 12).from): 'x'}
    });
    await expectLater(ask(p, inDays(10, 13)), throwsA(isA<StayException>()));
    await ask(p, inDays(12, 13));
    await db.doc('stay_properties/${p.id}').update({'nightly': 999});
    await expectLater(ask(p, inDays(12, 13)), throwsA(isA<StayException>()));
    // The owner can't remove a place with guests.
    user = 'ama';
    await expectLater(stays.delete(p), throwsA(isA<StayException>()));
    expect((await db.collection('stay_properties').get()).docs, hasLength(1));
  });

  testWidgets('a guest finds free dates and asks for a stay', (t) async {
    final p = await add();
    await set({'open': true});
    user = 'efua';
    await db.doc('clients/efua').set({'name': 'Efua', 'phone': '0241234567'});
    final start = DateTime.utc(stayToday().year, stayToday().month + 1);
    String on(int day) => stayIso(start.add(Duration(days: day - 1)));
    await db.doc('stay_calendar/${p.id}').set({
      'booked': {on(10): 'x'}
    });
    await open(t, StaysHomeScreen(service: stays));
    Future<void> tap(Finder f) async {
      await t.tap(f);
      await settle(t);
    }

    Future<void> choose(int a, int b) async {
      await tap(find.byIcon(Icons.calendar_month_outlined));
      if (find.byKey(ValueKey(on(a))).evaluate().isEmpty) {
        await tap(find.byTooltip('Next month'));
      }
      await tap(find.byKey(ValueKey(on(a))));
      await tap(find.byKey(ValueKey(on(b))));
      await tap(find.text('Use these dates'));
    }

    await choose(8, 12);
    expect(find.textContaining('No place here fits'), findsOneWidget);
    await choose(11, 13);
    expect(find.textContaining('for 2 nights', findRichText: true),
        findsOneWidget);
    await tap(find.text(_flat.title));
    await tap(find.text('Choose dates'));
    expect(find.text('GH₵ 900'), findsOneWidget);
    // Across the taken night, then up to it.
    await tap(find.byKey(ValueKey(on(8))));
    await tap(find.byKey(ValueKey(on(12))));
    expect(find.textContaining('Some nights in between'), findsOneWidget);
    await tap(find.byKey(ValueKey(on(10))));
    expect(find.text('GH₵ 900'), findsOneWidget);
    await tap(find.text('Send request'));
    expect(find.textContaining('Your request was sent'), findsOneWidget);
    expect(find.text('Waiting for TEHCS'), findsOneWidget);
    final d = (await db.collection('stay_bookings').get()).docs.single;
    expect([d['checkIn'], d['checkOut']], [on(8), on(10)]);

    // The same page, with payments that the test can reach.
    await t.pumpWidget(const SizedBox());
    await open(
        t, MyStaysScreen(service: stays, payments: PaymentService(db: db)));
    await d.reference.update({
      'status': 'confirmed',
      'address': 'Flat 2, 1 Oxford Street',
      'payInfo': 'MoMo 055'
    });
    await settle(t);
    expect(find.text('Flat 2, 1 Oxford Street'), findsOneWidget);
    expect(find.text('MoMo 055'), findsOneWidget);
    await d.reference.update({'payState': paid(90000)});
    await settle(t);
    expect(find.text('MoMo 055'), findsNothing);
    await tap(find.text('Cancel'));
    expect(find.textContaining('You get back half').evaluate().length +
        find.textContaining('everything you paid').evaluate().length +
        find.textContaining('too late').evaluate().length, 1);
    await tap(find.text('Cancel the stay'));
    expect(find.text('You asked to cancel'), findsOneWidget);
    expect((await only('stay_bookings'))['cancelAskedAt'], isNotNull);
  });

  testWidgets('the owner answers, and closes nights', (t) async {
    await db.doc('stay_owners/ama').set({'name': 'Ama', 'status': 'approved'});
    final p = await add();
    user = 'efua';
    await ask(p, inDays(10, 12));
    user = 'ama';
    await open(t, StayOwnerScreen(service: stays));
    await t.tap(find.text('1 guest waits for your answer'));
    await settle(t);
    expect(find.text('Guest: Efua'), findsOneWidget);
    expect(find.textContaining('0241234567'), findsNothing);
    await t.tap(find.text('Yes, it is free'));
    await settle(t);
    expect((await only('stay_bookings'))['ownerSays'], 'yes');

    await t.pumpWidget(const SizedBox());
    await open(t, StayOwnerCalendar(property: p, service: stays));
    await t.tap(find.byTooltip('Next month'));
    await settle(t);
    final night = stayIso(DateTime.utc(stayToday().year, stayToday().month + 1, 9));
    await t.tap(find.byKey(ValueKey(night)));
    await settle(t);
    expect((await stays.taken([p.id]))[p.id], {night});
    await t.tap(find.byKey(ValueKey(night)));
    await settle(t);
    expect((await stays.taken([p.id]))[p.id], isEmpty);
  });

  testWidgets('a guest pays by card, then tells a problem and reviews',
      (t) async {
    await add();
    user = 'efua';
    await db.doc('payment_settings/main').set({'GBP': true});
    final stay = db.doc('stay_bookings/b');
    await stay.set({
      'ref': 'ABC234', 'uid': 'efua', 'guestName': 'Efua Mensah', //
      'propertyId': 'p', 'ownerId': 'ama', 'title': 'Soho studio',
      'city': 'London', 'currency': 'GBP', 'status': 'requested',
      'checkIn': stayIso(inDays(10, 12).from),
      'checkOut': stayIso(inDays(10, 12).to), 'guests': 1, 'total': 300.5,
    });
    final asked = <Object?>[];
    final payments = PaymentService(
        db: db,
        uid: () => 'efua',
        call: (name, data) async {
          asked.addAll([name, data['kind'], data['id']]);
          return {'url': 'https://pay.example.com', 'paymentId': 'q'};
        },
        open: (_) async => true);
    await open(t, MyStaysScreen(service: stays, payments: payments));
    Future<void> tap(String s) async {
      await t.tap(find.text(s));
      await settle(t);
    }

    expect(find.textContaining('by card'), findsNothing);
    expect(find.text('Report a problem'), findsNothing);
    await stay.update({'status': 'confirmed'});
    await settle(t);
    await tap('Pay £300.50 now by card');
    expect(asked, ['startPayment', 'stay', 'b']);
    await stay.update({
      'payState': paid(30050, {'currency': 'GBP', 'by': 'stripe'})
    });
    await settle(t);
    expect(find.textContaining('Paid: £300.50'), findsOneWidget);
    expect(find.text('Review your stay'), findsNothing);

    await tap('Report a problem');
    await tap('Send');
    expect(find.text('Please choose one.'), findsOneWidget);
    await tap('What is wrong?');
    await t.tap(find.text('It is not clean').last);
    await settle(t);
    await t.enterText(find.byType(TextFormField).last, 'Dust everywhere');
    await tap('Send');
    final c = await only('stay_complaints');
    expect([c['bookingId'], c['kind'], c['text'], c['status'], c['uid']],
        ['b', 'It is not clean', 'Dust everywhere', 'open', 'efua']);
    final doc = (await db.collection('stay_complaints').get()).docs.single;
    await doc.reference.update({'status': 'solved', 'answer': 'We clean now.'});
    await settle(t);
    expect(find.text('TEHCS: We clean now.'), findsOneWidget);

    await stay.update({
      'checkIn': stayIso(inDays(-3, 0).from),
      'checkOut': stayIso(inDays(-3, -1).to)
    });
    await settle(t);
    await tap('Review your stay');
    await tap('Send review');
    expect(find.text('Please tap the stars first.'), findsOneWidget);
    await t.tap(find.byTooltip('4 stars'));
    await t.enterText(find.byType(TextField), 'Lovely');
    await tap('Send review');
    final r = (await db.doc('stay_reviews/b').get()).data()!;
    expect([r['rating'], r['comment'], r['name'], r['hidden']],
        [4, 'Lovely', 'Efua', false]);
    await tap('Change your review');
    await t.tap(find.byTooltip('5 stars'));
    await settle(t);
    await tap('Send review');
    expect((await db.doc('stay_reviews/b').get())['rating'], 5);

    // Cancelled: what comes back, then what came back.
    await stay.update({
      'status': 'cancelled', 'refundDue': 15025, //
      'checkIn': stayIso(inDays(3, 5).from),
      'checkOut': stayIso(inDays(3, 5).to)
    });
    await settle(t);
    expect(find.text('You get back £150.25.'), findsOneWidget);
    await stay.update({
      'payState': paid(30050, {
        'currency': 'GBP', 'by': 'stripe', //
        'refunded': 15025, 'status': 'part_refunded'
      })
    });
    await settle(t);
    expect(find.text('You get back £150.25.'), findsNothing);
    expect(find.textContaining('£150.25 given back'), findsOneWidget);
    // Nothing of a guest's review stays after deleting the account.
    await stays.deleteAllMine();
    expect((await db.collection('stay_reviews').get()).docs, isEmpty);
  });

  test('the share of the owner', () {
    StayBooking b(Map<String, dynamic> pay, {String status = 'confirmed'}) =>
        StayBooking(
            id: 'b', dates: inDays(1, 4), status: status,
            payState: PayState.of(pay));
    StayPayout p(Map<String, dynamic> x) => StayPayout.fromMap('b', {
          'currency': 'GHS', 'status': 'open', 'rate': 12, //
          'base': 1350, 'total': 1350, ...x
        });
    // The same numbers as in the tests of the management page.
    expect(p({}).share(b(paid(135000))).amount, 118800);
    expect(p({}).share(b({})).amount, 118800, reason: 'before paying');
    expect(
        p({}).share(b(paid(135000, {'refunded': 67500}))).amount, 59400);
    expect(
        p({})
            .share(b(paid(135000, {'refunded': 67500}), status: 'cancelled'))
            .amount,
        67500, reason: 'no commission on a cancelled stay');
    // Three months: 8% of the first month only.
    expect(
        p({'rate': 8, 'base': 9500, 'total': 28500})
            .share(b(paid(2850000)))
            .amount,
        2850000 - 76000);
    expect(p({'status': 'paid', 'amount': 5}).share(b({})).amount, 5);
  });

  testWidgets('the owner sees the earnings and says where to pay', (t) async {
    await db.doc('stay_owners/ama').set({'name': 'Ama', 'status': 'approved'});
    final p = await add();
    user = 'efua';
    await ask(p, inDays(10, 13));
    final doc = (await db.collection('stay_bookings').get()).docs.single;
    await doc.reference.update({'status': 'confirmed'});
    final pay = db.doc('stay_payouts/${doc.id}');
    await pay.set({
      'ownerId': 'ama', 'currency': 'GHS', 'status': 'open', //
      'rate': 12, 'base': 1350, 'total': 1350
    });
    user = 'ama';
    await open(t, StayOwnerScreen(service: stays));
    await t.tap(find.text('My earnings'));
    await settle(t);
    expect(find.text('You get GH₵ 1188.00'), findsOneWidget);
    expect(find.textContaining('has not paid TEHCS yet'), findsOneWidget);
    expect(find.textContaining('TEHCS still pays you'), findsNothing);
    await doc.reference.update({'payState': paid(135000)});
    await settle(t);
    expect(find.text('TEHCS still pays you GH₵ 1188.00'), findsOneWidget);
    await expectLater(stays.deleteAllMine(), throwsA(isA<StayException>()));
    await pay.update({
      'status': 'paid', 'amount': 118800, 'method': 'MTN MoMo', //
      'note': 'TX 77'
    });
    await settle(t);
    expect(find.text('You got GH₵ 1188.00'), findsOneWidget);
    expect(find.text('Paid by MTN MoMo (TX 77)'), findsOneWidget);
    await t.tap(find.text('Fill in'));
    await settle(t);
    await t.enterText(find.byType(TextFormField), 'MoMo 0241234567, Ama');
    await t.tap(find.text('Save'));
    await settle(t);
    expect((await only('stay_pay_to'))['text'], 'MoMo 0241234567, Ama');
    expect(find.text('MoMo 0241234567, Ama'), findsOneWidget);
  });

  testWidgets('a place shows its rating and visible reviews', (t) async {
    final p = await add();
    for (final (id, hidden) in [('a', false), ('b', false), ('c', true)]) {
      await db.doc('stay_reviews/$id').set({
        'propertyId': p.id, 'name': 'Kofi', 'rating': 4, //
        'comment': 'Comment $id', 'hidden': hidden
      });
    }
    final m = (await db.doc('stay_properties/${p.id}').get()).data()!;
    final rated = StayProperty.fromMap(p.id, {...m, 'rating': 4, 'reviews': 2});
    await open(
        t,
        StayScreen(
            property: rated, settings: const StaySettings(), service: stays));
    expect(find.text('4.0 (2 reviews)'), findsOneWidget);
    expect(find.text('Comment a'), findsOneWidget);
    expect(find.text('Comment c'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await open(t,
        StayScreen(property: p, settings: const StaySettings(), service: stays));
    expect(find.text('What guests say'), findsNothing);
  });

  testWidgets('customers see nothing until it opens, the admin can look',
      (t) async {
    await add();
    user = 'efua';
    await open(t, StaysHomeScreen(service: stays));
    expect(find.textContaining('not open yet'), findsOneWidget);
    expect(find.text(_flat.title), findsNothing);

    await t.pumpWidget(const SizedBox());
    await open(t, StaysHomeScreen(service: stays, preview: true));
    expect(find.textContaining('Only you can see this page'), findsOneWidget);
    expect(find.text(_flat.title), findsOneWidget);

    await t.pumpWidget(const SizedBox());
    await set({'open': true});
    await open(t, StaysHomeScreen(service: stays));
    expect(find.text('Anywhere in Ghana'), findsOneWidget);
    expect(find.text('List your own property'), findsNothing);
    expect(find.text('Monthly furnished rentals'), findsNothing);
    // Too many guests for the only place.
    for (var i = 0; i < 3; i++) {
      await t.tap(find.byTooltip('One more guest'));
      await settle(t);
    }
    expect(find.textContaining('No place here fits'), findsOneWidget);
    await t.tap(find.byTooltip('One fewer guest'));
    await settle(t);
    await t.tap(find.text('Extended stays'));
    await settle(t);
    expect(find.textContaining('No place here fits'), findsOneWidget);
    await t.tap(find.text('Weekly stays'));
    await settle(t);
    await t.tap(find.text(_flat.title));
    await settle(t);
    expect(find.text('Choose dates'), findsOneWidget);
    expect(find.text('Backup power'), findsOneWidget);
    expect(find.textContaining('Oxford'), findsNothing);
  });

  testWidgets('an owner registers, is approved and adds a place', (t) async {
    await open(t, StayOwnerScreen(service: stays));
    expect(find.textContaining('can’t list a property yet'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await set({'ownersOpen': true});
    await open(t, StayOwnerScreen(service: stays));
    await t.tap(find.text('Send request'));
    await settle(t);
    expect(find.text('Please tick this to go on.'), findsOneWidget);

    Future<void> type(String label, String text) =>
        t.enterText(find.widgetWithText(TextFormField, label), text);
    await type('Your name or business name', 'TEHCS Homes');
    await type('Phone number', '0241234567');
    await type('Which city and country?', 'Accra, Ghana');
    await type('What do you want to let?', 'Two flats');
    await t.tap(find.text('Who are you?'));
    await settle(t);
    await t.tap(find.text(stayOwnerKinds.first).last);
    await settle(t);
    await t.tap(find.byType(Checkbox));
    await settle(t);
    await t.tap(find.text('Send request'));
    await settle(t);
    expect(find.textContaining('without TEHCS'), findsOneWidget);
    await type('Your name or business name', 'Ama Homes');
    await t.tap(find.text('Send request'));
    await settle(t);
    expect(find.textContaining('TEHCS is checking your request'),
        findsOneWidget);
    expect((await only('stay_owners'))['status'], 'pending');

    await db.doc('stay_owners/ama').update({'status': 'approved'});
    await settle(t);
    expect(find.textContaining('You have no places yet'), findsOneWidget);

    // The same form "Add a place" opens, with a pretend map and camera.
    await t.pumpWidget(const SizedBox());
    await open(
        t,
        StayForm(
            service: stays,
            owner: _owner,
            settings: const StaySettings(),
            pick: (_, __, ___) async => _at.place,
            pickPhotos: (_, room) async => [_pixel]));
    await t.tap(find.text('Save'));
    await settle(t);
    expect(find.text('Please check the boxes marked in red.'), findsOneWidget);
    expect(find.text('Please pin the property on the map.'), findsOneWidget);
    expect(find.text('Monthly furnished rentals'), findsNothing);

    await type('Name of the place', 'My flat');
    await type('Describe it', 'Nice');
    await type('Neighbourhood', 'Osu');
    await type('Price a night', '1,200.50');
    await t.tap(find.text('What is it?'));
    await settle(t);
    await t.tap(find.text('Apartment').last);
    await settle(t);
    await t.tap(find.text('City'));
    await settle(t);
    expect(find.text('Closed city, Ghana'), findsNothing);
    await t.tap(find.text('London, United Kingdom').last);
    await settle(t);
    await t.tap(find.text('Tap to pin it on the map'));
    await settle(t);
    await t.tap(find.text('Weekly stays'));
    await settle(t);
    expect(find.text('Price a week'), findsOneWidget);
    await t.tap(find.text('Weekly stays'));
    await t.tap(find.text('Wi-Fi'));
    await settle(t);
    await t.tap(find.text('Save'));
    await settle(t);
    expect(find.text('Please add at least one photo.'), findsOneWidget);
    await t.tap(find.text('Choose photos'));
    await settle(t);
    await t.tap(find.text('Save'));
    await settle(t);
    final p = await only('stay_properties');
    expect([p['title'], p['city'], p['currency'], p['nightly'], p['weekly']],
        ['My flat', 'London', 'GBP', 1200.5, null]);
    expect([p['lengths'], p['facilities'], p['status']],
        [['short'], ['Wi-Fi'], 'pending']);
  });

  testWidgets('the owner hides, and sees why a place was refused', (t) async {
    await db.doc('stay_owners/ama').set({'name': 'Ama', 'status': 'approved'});
    final p = await add();
    await open(t, StayOwnerScreen(service: stays));
    await t.tap(find.text('Hide'));
    await settle(t);
    expect(find.text('Hidden by you'), findsOneWidget);
    expect(await stays.find(cityId: 'accra'), isEmpty);
    await db
        .doc('stay_properties/${p.id}')
        .update({'status': 'rejected', 'reason': 'The photos are too dark.'});
    await settle(t);
    expect(find.text('The photos are too dark.'), findsOneWidget);
    await t.tap(find.text('Delete'));
    await settle(t);
    await t.tap(find.text('Delete').last);
    await settle(t);
    expect((await db.collection('stay_properties').get()).docs, isEmpty);
  });

  testWidgets('fits a small phone with large text', (t) async {
    await set({'open': true, 'ownersOpen': true, 'monthly': true});
    final p = await add();
    await db.doc('stay_owners/ama').set({'name': 'Ama', 'status': 'approved'});
    await ask(p, inDays(10, 12));
    final b = (await db.collection('stay_bookings').get()).docs.single;
    await b.reference.update({
      'status': 'confirmed',
      'payState': paid(90000, {'status': 'part_refunded', 'refunded': 45000})
    });
    await db.doc('stay_payouts/${b.id}').set({
      'ownerId': 'ama', 'currency': 'GHS', 'status': 'paid', 'rate': 12, //
      'amount': 39600, 'method': 'AirtelTigo Money', 'note': 'TX 123456789'
    });
    await db.collection('stay_complaints').add({
      'uid': 'ama', 'bookingId': b.id, 'kind': stayProblems.first, //
      'text': 'Long words about it', 'answer': 'We are looking at it.'
    });
    const on = StaySettings(open: true, ownersOpen: true, monthly: true);
    for (final page in [
      StaysHomeScreen(service: stays),
      StayScreen(property: p, settings: on),
      StayOwnerScreen(service: stays),
      StayForm(service: stays, owner: _owner, settings: on, property: p),
      StayBookScreen(
          service: stays, property: p, settings: on, dates: inDays(10, 19)),
      MyStaysScreen(service: stays, settings: on, justSent: true),
      StayRequestsScreen(service: stays),
      StayOwnerCalendar(property: p, service: stays),
      StayEarningsScreen(service: stays),
      MyStaysScreen(
          service: stays, settings: on, payments: PaymentService(db: db)),
    ]) {
      await t.pumpWidget(const SizedBox());
      await open(t, page, size: const Size(320, 568), scale: 1.6);
      expect(t.takeException(), isNull, reason: '$page');
      for (var i = 0; i < 8; i++) {
        await t.drag(find.byType(Scrollable).first, const Offset(0, -450));
        await settle(t);
        expect(t.takeException(), isNull, reason: '$page scrolled');
      }
    }
    user = 'new';
    await t.pumpWidget(const SizedBox());
    await open(t, StayOwnerScreen(service: stays),
        size: const Size(320, 568), scale: 1.6);
    expect(t.takeException(), isNull);
  });
}
