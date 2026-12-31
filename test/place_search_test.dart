import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tehcs_app/screens/map/map_picker_screen.dart';
import 'package:tehcs_app/services/place_search.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  final asked = <Map<String, dynamic>>[];
  setUp(asked.clear);
  Future<Map> google(Map<String, dynamic> d) async {
    asked.add(d);
    return switch (d['op']) {
      'search' => {
          'places': [
            {'id': 'mall-id', 'name': 'Accra Mall', 'area': 'Spintex Road'}
          ]
        },
      'place' => {'address': 'Spintex Road, Accra', 'lat': 5.62, 'lng': -0.17},
      _ => {'address': 'Oxford Street, Accra'},
    };
  }

  var free = 0;
  final nominatim = MockClient((r) async {
    free++;
    return http.Response(
        jsonEncode(r.url.path == '/search'
            ? [
                {'display_name': 'Osu', 'lat': '5.5', 'lon': '-0.18'}
              ]
            : {
                'address': {'road': 'Ring Road', 'city': 'Accra'}
              }),
        200);
  });

  test('typing and choosing are one session, the next search a new one',
      () async {
    final s = PlaceSearch(google: true, call: google);
    final hit = (await s.find('acc', 5.6, -.18, typing: true))!.single;
    await s.find('accra mall', 5.6, -.18, typing: true);
    final place = (await s.locate(hit))!;
    expect([place.address, place.lat, place.lng],
        ['Accra Mall, Spintex Road, Accra', 5.62, -0.17]);
    await s.find('osu', 5.6, -.18);
    final sessions = asked.map((a) => a['session']).toList();
    expect(sessions.take(3).toSet(), hasLength(1));
    expect(sessions.last, isNot(sessions.first));
    expect(asked.first['region'], 'GH');
  });

  test('without Google the free search answers, never while typing', () async {
    await http.runWithClient(() async {
      free = 0;
      var tries = 0;
      var now = DateTime(2026);
      final s = PlaceSearch(
          google: true,
          now: () => now,
          call: (_) async {
            tries++;
            throw Exception('down');
          });
      expect(await s.find('osu', 5.6, -.18, typing: true), isNull);
      expect(free, 0);
      expect((await s.find('osu', 5.6, -.18))!.single.name, 'Osu');
      expect(await s.addressAt(5.6, -.18), 'Ring Road, Accra');
      expect(s.fromOpenStreetMap, isTrue);
      expect(tries, 1, reason: 'Google rests after a failure');
      now = now.add(const Duration(minutes: 3));
      await s.addressAt(5.6, -.18);
      expect(tries, 2);
      // Google's addresses may not be shown on another company's map.
      await PlaceSearch(google: false, call: google).addressAt(5.6, -.18);
      expect(asked, isEmpty);
    }, () => nominatim);
  });

  testWidgets('suggestions appear while typing and open the spot',
      (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await http.runWithClient(() async {
      PickedPlace? got;
      await tester.pumpWidget(MaterialApp(
          home: Builder(
              builder: (c) => TextButton(
                  onPressed: () async => got = await Navigator.push(
                      c,
                      MaterialPageRoute(
                          builder: (_) => MapPickerScreen(
                              search:
                                  PlaceSearch(google: true, call: google)))),
                  child: const Text('go')))));
      await tester.tap(find.text('go'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.enterText(find.byType(TextField), 'ac');
      await tester.pump(const Duration(seconds: 1));
      expect(asked, isEmpty, reason: 'two letters are too few');
      await tester.enterText(find.byType(TextField), 'accr');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(find.byType(TextField), 'accra');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(asked, hasLength(1), reason: 'only once typing pauses');
      expect(find.text('Google Maps'), findsOneWidget);
      expect(find.text('Use this location'), findsNothing);
      await tester.tap(find.text('Accra Mall'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Accra Mall, Spintex Road, Accra'), findsOneWidget);
      await tester.tap(find.text('Use this location'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect([got!.lat, got!.lng], [5.62, -0.17]);
      expect(tester.takeException(), isNull);
    }, () => nominatim);
  });
}
