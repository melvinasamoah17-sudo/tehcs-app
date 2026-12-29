import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tehcs_app/models/booking.dart';
import 'package:tehcs_app/screens/booking_screen.dart';
import 'package:tehcs_app/screens/delivery/delivery_home_screen.dart';
import 'package:tehcs_app/screens/map/map_picker_screen.dart';
import 'package:tehcs_app/widgets/list_photos.dart';
import 'package:tehcs_app/widgets/place_field.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> open(WidgetTester tester, Widget page,
      {Size size = const Size(390, 1600), double scale = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!),
        home: page));
    await tester.pump(const Duration(seconds: 1));
  }

  const mall = PickedPlace('Accra Mall, Accra', 5.62, -0.17);

  test('buying and collecting services ask for a list, others do not', () {
    for (final s in motorbikeServices) {
      expect(asksForList(s['name']!, 'Delivery'), isTrue);
    }
    for (final s in [...carServices, ...vanServices]) {
      expect(asksForList(s['name']!, 'Delivery'), isFalse);
    }
    for (final s in [
      'Grocery Shopping',
      'Personal Shopping',
      'Errand Services',
      'Prescription Collection',
      'Parcel Collection & Drop-Off',
      'Shopping Assistance',
    ]) {
      expect(asksForList(s, 'Non-Medical'), isTrue, reason: s);
    }
    for (final s in ['Shop Assistants', 'Deep Cleaning', 'School Collection']) {
      expect(asksForList(s, 'Non-Medical'), isFalse, reason: s);
    }
  });

  test('staff get map links and only photos from our storage', () {
    expect(Booking.placesOf({}), isEmpty);
    expect(Booking.placesOf({'lat': 'x', 'lng': 1}), isEmpty);
    expect(Booking.placesOf({'lat': 5.6, 'lng': -0.1}), [
      ('Open map', 'https://www.google.com/maps/search/?api=1&query=5.6,-0.1')
    ]);
    expect(
        Booking.placesOf({'lat': 5, 'lng': 1, 'toLat': 6, 'toLng': 2})
            .map((p) => p.$1),
        ['Pickup map', 'Drop-off map']);
    const ours = 'https://firebasestorage.googleapis.com/v0/b/x/o/y';
    expect(
        Booking.photosOf({
          'photoUrls': [ours, 'https://bad.example/x.jpg', null]
        }),
        [ours]);
    expect(PlaceField.text(' Flat 3 ', mall), 'Flat 3, Accra Mall, Accra');
    expect(PlaceField.text('', mall), 'Accra Mall, Accra');
  });

  testWidgets('a home visit needs a pin, which then shows', (tester) async {
    await open(
        tester,
        BookingScreen(
            service: 'Deep Cleaning',
            icon: '🧹',
            category: 'Cleaning',
            pickPlace: (_, __, ___) async => mall));
    expect(find.byType(ListPhotos), findsNothing);
    await tester.tap(find.text('Send Booking'));
    await tester.pump();
    const missing = 'Please pin your location on the map';
    expect(find.text(missing), findsOneWidget);
    await tester.tap(find.text('Tap to pin it on the map'));
    await tester.pumpAndSettle();
    expect(find.text('Accra Mall, Accra'), findsOneWidget);
    expect(find.text(missing), findsNothing);
    expect(find.text('House number, floor or landmark (optional)'),
        findsOneWidget);
  });

  testWidgets('pickup and drop-off are pinned separately', (tester) async {
    await open(
        tester,
        BookingScreen(
            service: 'Airport Transfer',
            icon: '✈️',
            category: 'Delivery',
            pickPlace: (_, title, __) async => PickedPlace(title, 1, 2)));
    expect(find.text('Tap to pin it on the map'), findsNWidgets(2));
    await tester.tap(find.text('Tap to pin it on the map').last);
    await tester.pumpAndSettle();
    expect(find.text('Destination'), findsOneWidget);
    await tester.tap(find.text('Tap to pin it on the map'));
    await tester.pumpAndSettle();
    expect(find.text('Pickup location'), findsOneWidget);
  });

  testWidgets('a photo of the list is enough', (tester) async {
    await open(
        tester,
        const BookingScreen(
            service: 'Grocery & Supermarket Pickup',
            icon: '🛒',
            category: 'Delivery'));
    expect(find.text('Take a photo'), findsOneWidget);
    expect(find.text('Upload a photo'), findsOneWidget);
    const missing = 'Type your list or add a photo of it';
    await tester.tap(find.text('Send Booking'));
    await tester.pump();
    expect(find.text(missing), findsOneWidget);
    tester
        .widget<ListPhotos>(find.byType(ListPhotos))
        .onChanged([File('list.jpg')]);
    await tester.pump();
    await tester.tap(find.text('Send Booking'));
    await tester.pump();
    expect(find.text(missing), findsNothing);
    await tester.tap(find.byTooltip('Remove photo 1'));
    await tester.pump();
    expect(find.byTooltip('Remove photo 1'), findsNothing);
  });

  for (final (width, scale) in [(390.0, 1.0), (320.0, 1.6)]) {
    testWidgets('the map finds, moves and confirms ($width x$scale)',
        (tester) async {
      final asked = <Uri>[];
      var down = false;
      final client = MockClient((r) async {
        if (r.url.host == 'tile.openstreetmap.org') {
          return http.Response.bytes(
              base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAA'
                  'DUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=='),
              200);
        }
        asked.add(r.url);
        if (down) return http.Response('', 500);
        return http.Response(
            jsonEncode(r.url.path == '/search'
                ? [
                    {
                      'display_name': 'Osu Castle, Accra',
                      'lat': '5.5466',
                      'lon': '-0.1828'
                    }
                  ]
                : {
                    'address': {'road': 'Oxford Street', 'city': 'Accra'}
                  }),
            200);
      });
      await http.runWithClient(() async {
        PickedPlace? got;
        await open(
            tester,
            Builder(
                builder: (c) => TextButton(
                    onPressed: () async =>
                        got = await MapPickerScreen.open(c, 'Pickup', null),
                    child: const Text('go'))),
            size: Size(width, 700),
            scale: scale);
        Future<void> start() async {
          await tester.tap(find.text('go'));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
        }

        FilledButton use() => tester.widget(find.ancestor(
            of: find.text('Use this location'),
            matching: find.byWidgetPredicate((w) => w is FilledButton)));

        await start();
        // Nothing is chosen until the customer points at something.
        expect(use().onPressed, isNull);

        await tester.enterText(find.byType(TextField), 'osu castle');
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(asked.last.queryParameters['countrycodes'], 'gh');
        expect(find.text('Use this location'), findsNothing);
        await tester.tap(find.text('Osu Castle, Accra'));
        await tester.pump();
        await tester.tap(find.text('Use this location'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect([got!.address, got!.lat, got!.lng],
            ['Osu Castle, Accra', 5.5466, -0.1828]);

        // Dragging looks the new point up once the map has stopped.
        await start();
        await tester.drag(find.byType(FlutterMap), const Offset(80, 60));
        await tester.pump();
        expect(use().onPressed, isNull);
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Oxford Street, Accra'), findsOneWidget);

        // No address service: the pin still works.
        down = true;
        await tester.drag(find.byType(FlutterMap), const Offset(-50, 0));
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(seconds: 1));
        expect(find.textContaining('Pinned location ('), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'x');
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.textContaining('Search is not working'), findsOneWidget);
        expect(use().onPressed, isNotNull);
        expect(tester.takeException(), isNull);
      }, () => client);
    });
  }
}
