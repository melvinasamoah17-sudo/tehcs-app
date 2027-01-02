import 'dart:convert';
import 'dart:typed_data';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tehcs_app/screens/stays/stay_form.dart';
import 'package:tehcs_app/screens/stays/stay_owner_screen.dart';
import 'package:tehcs_app/screens/stays/stay_screen.dart';
import 'package:tehcs_app/screens/stays/stays_home_screen.dart';
import 'package:tehcs_app/services/place_search.dart';
import 'package:tehcs_app/services/region_service.dart';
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
    expect(find.text('Ask TEHCS about this place'), findsOneWidget);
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
    const on = StaySettings(open: true, ownersOpen: true, monthly: true);
    for (final page in [
      StaysHomeScreen(service: stays),
      StayScreen(property: p, settings: on),
      StayOwnerScreen(service: stays),
      StayForm(service: stays, owner: _owner, settings: on, property: p),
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
