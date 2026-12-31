import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:tehcs_app/screens/map/map_picker_screen.dart';
import 'package:tehcs_app/services/place_search.dart';

/// Stands in for Google's map: reports where it is told to go, a hair off, as
/// the real one does.
class _FakeMap
    with MockPlatformInterfaceMixin
    implements GoogleMapsFlutterPlatform {
  final moves = StreamController<CameraMoveEvent>.broadcast(sync: true);
  final taps = StreamController<MapTapEvent>.broadcast(sync: true);
  final shown = <(LatLng, double)>[];

  void report(LatLng at, double zoom) =>
      moves.add(CameraMoveEvent(0, CameraPosition(target: at, zoom: zoom)));

  @override
  Stream<CameraMoveEvent> onCameraMove({required int mapId}) => moves.stream;
  @override
  Stream<MapTapEvent> onTap({required int mapId}) => taps.stream;

  @override
  Future<void> moveCamera(CameraUpdate update, {required int mapId}) async {
    final [_, List at, num zoom] = update.toJson() as List;
    final to = LatLng((at[0] as num).toDouble(), (at[1] as num).toDouble());
    shown.add((to, zoom.toDouble()));
    report(LatLng(to.latitude + 1e-7, to.longitude - 1e-7), zoom.toDouble());
  }

  @override
  Widget buildViewWithConfiguration(
      int creationId, void Function(int) onPlatformViewCreated,
      {required MapWidgetConfiguration widgetConfiguration,
      MapConfiguration mapConfiguration = const MapConfiguration(),
      MapObjects mapObjects = const MapObjects()}) {
    return _Created(() => onPlatformViewCreated(0));
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      '${i.memberName}'.startsWith('Symbol("on')
          ? const Stream<Never>.empty()
          : Future<void>.value();
}

class _Created extends StatefulWidget {
  final VoidCallback then;
  const _Created(this.then);
  @override
  State<_Created> createState() => _CreatedState();
}

class _CreatedState extends State<_Created> {
  @override
  void initState() {
    super.initState();
    scheduleMicrotask(widget.then);
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets("Google's map keeps the pin and the address together",
      (tester) async {
    final map = _FakeMap();
    GoogleMapsFlutterPlatform.instance = map;
    final looked = <(double, double)>[];
    PickedPlace? got;
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (c) => TextButton(
                onPressed: () async => got = await Navigator.push(
                    c,
                    MaterialPageRoute(
                        builder: (_) => MapPickerScreen(
                            google: true,
                            initial: const PickedPlace('Home', 5.6, -0.18),
                            search: PlaceSearch(
                                google: true,
                                call: (d) async {
                                  looked.add((d['lat'], d['lng']));
                                  return {'address': 'Spot ${looked.length}'};
                                })))),
                child: const Text('go')))));
    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // Opening and zooming are not the customer choosing another point.
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pump(const Duration(seconds: 1));
    expect(map.shown.last, (const LatLng(5.6, -0.18), 18.0));
    expect(looked, isEmpty);
    expect(find.text('Home'), findsOneWidget);

    // A drag comes in small steps; the address is asked once it stops.
    FilledButton use() =>
        tester.widget(find.byWidgetPredicate((w) => w is FilledButton));
    for (var i = 1; i <= 5; i++) {
      map.report(LatLng(5.6 + i * .0001, -0.18), 18);
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(use().onPressed, isNull, reason: 'not while it moves');
    expect(looked, isEmpty);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(looked, [(5.6 + 5 * .0001, -0.18)]);
    expect(find.text('Spot 1'), findsOneWidget);

    // Tapping brings that point under the pin.
    map.taps.add(MapTapEvent(0, const LatLng(5.7, -0.2)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(map.shown.last, (const LatLng(5.7, -0.2), 18.0));
    expect(looked, hasLength(2));
    await tester.tap(find.byTooltip('Show satellite photos'));
    await tester.pump();
    expect(find.byTooltip('Show the map'), findsOneWidget);

    await tester.tap(find.text('Use this location'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect([got!.address, got!.lat, got!.lng], ['Spot 2', 5.7, -0.2]);
    expect(tester.takeException(), isNull);
  });
}
