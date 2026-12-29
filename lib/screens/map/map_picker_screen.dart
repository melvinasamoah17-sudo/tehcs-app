import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../services/region_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/dash_theme.dart';

/// A point the customer chose on the map, with its address in words.
class PickedPlace {
  final String address;
  final double lat, lng;
  const PickedPlace(this.address, this.lat, this.lng);
}

/// Full-screen map with a pin in the middle. Move the map, tap it, search or
/// use the phone's location, then confirm. Pops a [PickedPlace].
///
/// OpenStreetMap tiles and Nominatim addresses: free, no key needed. Their
/// terms forbid searching while typing, so search runs on the keyboard button.
class MapPickerScreen extends StatefulWidget {
  final String title;
  final PickedPlace? initial;
  const MapPickerScreen(
      {super.key, this.title = 'Choose a location', this.initial});

  static Future<PickedPlace?> open(
          BuildContext context, String title, PickedPlace? initial) =>
      Navigator.push<PickedPlace>(
          context,
          MaterialPageRoute(
              builder: (_) => MapPickerScreen(title: title, initial: initial)));

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  static const _headers = {
    'User-Agent': 'TEHCS-App/1.0',
    'Accept-Language': 'en',
  };

  final _map = MapController();
  final _search = TextEditingController();
  Timer? _settle;

  late LatLng _centre = widget.initial == null
      ? RegionService.current.mapCentre
      : LatLng(widget.initial!.lat, widget.initial!.lng);

  /// The address under the pin. Null until a point has been chosen, and while
  /// a new one is being looked up.
  late String? _address = widget.initial?.address;
  late bool _chosen = widget.initial != null;
  bool _moving = false, _locating = false, _searching = false;
  int _lookup = 0;
  List<PickedPlace>? _results;
  String? _message;

  @override
  void initState() {
    super.initState();
    if (widget.initial == null) _useMyLocation(asked: false);
  }

  @override
  void dispose() {
    _settle?.cancel();
    _search.dispose();
    _map.dispose();
    super.dispose();
  }

  Future<void> _useMyLocation({bool asked = true}) async {
    setState(() {
      _locating = true;
      _message = null;
    });
    LatLng? found;
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        final at = await Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.high,
            timeLimit: const Duration(seconds: 10));
        found = LatLng(at.latitude, at.longitude);
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (found == null && asked) {
        _message = 'We could not find your location. Check that location is '
            'on for TEHCS, or search or move the map.';
      }
    });
    // Don't pull the map away from a point chosen in the meantime.
    if (found != null && (asked || !_chosen)) _goTo(found);
  }

  void _goTo(LatLng to, {String? address}) {
    _settle?.cancel();
    _map.move(to, _map.camera.zoom < 16 ? 16 : _map.camera.zoom);
    setState(() {
      _centre = to;
      _chosen = true;
      _moving = false;
      _message = null;
    });
    if (address == null) {
      _findAddress();
    } else {
      _lookup++;
      setState(() => _address = address);
    }
  }

  void _moved(MapPosition at, bool byHand) {
    if (!byHand || at.center == null) return;
    setState(() {
      _centre = at.center!;
      _chosen = true;
      _moving = true;
      _address = null;
      _message = null;
    });
    // The map can keep gliding after the finger lifts.
    _settle?.cancel();
    _settle = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      setState(() => _moving = false);
      _findAddress();
    });
  }

  Future<dynamic> _get(String path, Map<String, String> query) async {
    final r = await http
        .get(
            Uri.https('nominatim.openstreetmap.org', path,
                {...query, 'format': 'json'}),
            headers: _headers)
        .timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) throw Exception('Status ${r.statusCode}');
    return jsonDecode(r.body);
  }

  Future<void> _findAddress() async {
    final mine = ++_lookup, at = _centre;
    setState(() => _address = null);
    var text = '';
    try {
      final d = await _get('/reverse', {
        'lat': '${at.latitude}',
        'lon': '${at.longitude}',
        'addressdetails': '1',
      });
      final a = d['address'] as Map<String, dynamic>? ?? {};
      text = {
        a['house_number'],
        a['road'] ?? a['pedestrian'] ?? a['path'],
        a['suburb'] ?? a['neighbourhood'] ?? a['quarter'],
        a['city'] ?? a['town'] ?? a['village'] ?? a['county'],
        a['postcode'],
        a['country'],
      }.where((s) => s != null && '$s'.isNotEmpty).join(', ');
    } catch (_) {}
    if (!mounted || mine != _lookup) return;
    // The pin itself is exact, so an unknown address doesn't stop anyone.
    setState(() => _address = text.isNotEmpty
        ? text
        : 'Pinned location (${at.latitude.toStringAsFixed(5)}, '
            '${at.longitude.toStringAsFixed(5)})');
  }

  Future<void> _find() async {
    final words = _search.text.trim();
    if (words.isEmpty || _searching) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _searching = true;
      _message = null;
      _results = null;
    });
    List<PickedPlace>? found;
    try {
      found = [
        for (final p in await _get('/search', {
          'q': words,
          'limit': '6',
          'countrycodes': RegionService.current.isUK ? 'gb' : 'gh',
        }) as List)
          PickedPlace('${p['display_name']}', double.parse('${p['lat']}'),
              double.parse('${p['lon']}')),
      ];
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _searching = false;
      _results = found == null || found.isEmpty ? null : found;
      _message = found == null
          ? 'Search is not working right now. Please move the map instead.'
          : found.isEmpty
              ? 'Nothing found. Try the area or street name, or move the map.'
              : null;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Dash.page,
        appBar: AppBar(
          backgroundColor: AppTheme.navyDark,
          foregroundColor: Colors.white,
          title: Text(widget.title,
              style: GoogleFonts.poppins(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: Colors.white)),
        ),
        body: Column(children: [
          _searchBar(),
          Expanded(
            child: Stack(children: [
              FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: _centre,
                  initialZoom: widget.initial == null ? 12 : 17,
                  maxZoom: 19,
                  interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                  onPositionChanged: _moved,
                  onTap: (_, at) => _goTo(at),
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.tehcs.app',
                  ),
                ],
              ),
              _pin(),
              Positioned(
                right: 12,
                bottom: 12,
                child: Column(children: [
                  _button(Icons.add, 'Zoom in',
                      () => _map.move(_centre, _map.camera.zoom + 1)),
                  const SizedBox(height: 8),
                  _button(Icons.remove, 'Zoom out',
                      () => _map.move(_centre, _map.camera.zoom - 1)),
                  const SizedBox(height: 8),
                  _button(Icons.my_location_rounded, 'Use my location',
                      _locating ? null : _useMyLocation,
                      busy: _locating),
                ]),
              ),
              Positioned(
                left: 6,
                bottom: 4,
                child: Container(
                  color: Colors.white70,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text('© OpenStreetMap contributors',
                      style: GoogleFonts.inter(
                          fontSize: 10, color: Colors.black87)),
                ),
              ),
              if (_results != null) _resultList(),
            ]),
          ),
          // While choosing a result, the old spot can't be used by mistake.
          if (_results == null) _bottom(),
        ]),
      );

  Widget _searchBar() => Container(
        color: Dash.card,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: TextField(
          controller: _search,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _find(),
          style: GoogleFonts.inter(fontSize: 15, color: Dash.text),
          decoration: InputDecoration(
            hintText: 'Search a street, area or place',
            prefixIcon: const Icon(Icons.search_rounded, size: 21),
            suffixIcon: _searching
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2)))
                : IconButton(
                    tooltip: 'Search',
                    icon: const Icon(Icons.arrow_forward_rounded),
                    onPressed: _find),
          ),
        ),
      );

  Widget _resultList() => Positioned.fill(
        child: Material(
          color: Dash.card,
          child: ListView(children: [
            for (final p in _results!)
              ListTile(
                leading: Icon(Icons.place_outlined, color: Dash.accent),
                title: Text(p.address,
                    style: GoogleFonts.inter(
                        fontSize: 14, height: 1.35, color: Dash.text)),
                onTap: () {
                  setState(() => _results = null);
                  _goTo(LatLng(p.lat, p.lng), address: p.address);
                },
              ),
            TextButton(
                onPressed: () => setState(() => _results = null),
                child: const Text('Back to the map')),
          ]),
        ),
      );

  /// The tip of the pin marks the middle of the map.
  Widget _pin() => Positioned.fill(
        child: IgnorePointer(
          child: Center(
            child: Transform.translate(
              offset: Offset(0, _moving ? -30 : -23),
              child: Icon(Icons.location_on,
                  size: 52,
                  color: AppTheme.red,
                  shadows: const [
                    Shadow(blurRadius: 8, color: Colors.black45)
                  ]),
            ),
          ),
        ),
      );

  Widget _button(IconData icon, String label, VoidCallback? onTap,
          {bool busy = false}) =>
      Material(
        color: Dash.card,
        shape: const CircleBorder(),
        elevation: 3,
        child: IconButton(
          tooltip: label,
          onPressed: onTap,
          icon: busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(icon, color: Dash.accent, size: 22),
        ),
      );

  Widget _bottom() => Material(
        color: Dash.card,
        elevation: 8,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    liveRegion: true,
                    child: Text(
                        _message ??
                            (!_chosen
                                ? 'Move the map until the pin is on the exact spot.'
                                : _address ?? 'Finding the address…'),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                            fontSize: 14.5,
                            height: 1.4,
                            fontWeight: FontWeight.w500,
                            color: _message != null ? Dash.red : Dash.text)),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: !_chosen || _moving || _address == null
                        ? null
                        : () => Navigator.pop(
                            context,
                            PickedPlace(_address!, _centre.latitude,
                                _centre.longitude)),
                    icon: const Icon(Icons.check_rounded, size: 20),
                    label: const Text('Use this location'),
                    style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.gold,
                        foregroundColor: AppTheme.navyDark,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        textStyle: GoogleFonts.poppins(
                            fontSize: 15, fontWeight: FontWeight.w700)),
                  ),
                ]),
          ),
        ),
      );
}
