import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as g;
import 'package:latlong2/latlong.dart';

import '../../services/place_search.dart';
import '../../services/region_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/dash_theme.dart';

export '../../services/place_search.dart' show PickedPlace;

/// Full-screen map with a pin in the middle. Move the map, tap it, search or
/// use the phone's location, then confirm. Pops a [PickedPlace].
///
/// Google's map when the app was built with a key for it, otherwise
/// OpenStreetMap, which needs none.
class MapPickerScreen extends StatefulWidget {
  final String title;
  final PickedPlace? initial;
  final bool google;

  /// Only given in tests.
  final PlaceSearch? search;
  const MapPickerScreen(
      {super.key,
      this.title = 'Choose a location',
      this.initial,
      this.google = false,
      this.search});

  static Future<bool> _hasGoogleKey() async {
    if (!Platform.isAndroid && !Platform.isIOS) return false;
    try {
      return await const MethodChannel('tehcs/maps')
              .invokeMethod<bool>('hasKey') ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<PickedPlace?> open(
      BuildContext context, String title, PickedPlace? initial) async {
    final google = await _hasGoogleKey();
    if (!context.mounted) return null;
    return Navigator.push<PickedPlace>(
        context,
        MaterialPageRoute(
            builder: (_) => MapPickerScreen(
                title: title, initial: initial, google: google)));
  }

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  late final _places = widget.search ?? PlaceSearch(google: widget.google);
  final _map = MapController();
  g.GoogleMapController? _googleMap;
  late double _zoom = widget.initial == null ? 12 : 17;
  bool _satellite = false, _mayLocate = false;

  final _search = TextEditingController();
  Timer? _settle, _typing;

  late LatLng _centre = widget.initial == null
      ? RegionService.current.mapCentre
      : LatLng(widget.initial!.lat, widget.initial!.lng);

  /// The address under the pin. Null until a point has been chosen, and while
  /// a new one is being looked up.
  late String? _address = widget.initial?.address;
  late bool _chosen = widget.initial != null;
  bool _moving = false, _locating = false, _searching = false;
  int _lookup = 0, _query = 0;
  List<PlaceHit>? _results;
  bool _addressFromOsm = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    if (widget.initial == null) _useMyLocation(asked: false);
  }

  @override
  void dispose() {
    _settle?.cancel();
    _typing?.cancel();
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
        if (mounted) setState(() => _mayLocate = true);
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
    setState(() {
      _centre = to;
      _chosen = true;
      _moving = false;
      _message = null;
    });
    _show(math.max(_zoom, 16));
    if (address == null) {
      _findAddress();
    } else {
      _lookup++;
      setState(() {
        _address = address;
        _addressFromOsm = _places.fromOpenStreetMap;
      });
    }
  }

  /// Puts the pin's point in the middle of the map again, at this zoom.
  void _show(double zoom) {
    _zoom = zoom.clamp(3, widget.google ? 21 : 19).toDouble();
    if (widget.google) {
      _googleMap?.moveCamera(g.CameraUpdate.newLatLngZoom(
          g.LatLng(_centre.latitude, _centre.longitude), _zoom));
    } else {
      _map.move(_centre, _zoom);
    }
  }

  void _googleMoved(g.CameraPosition at) {
    _zoom = at.zoom;
    // Google doesn't say who moved the map. After [_show] the middle is the
    // point we already have; anything half a pixel away from it is a finger.
    final halfPixel = 180 / (256 * math.pow(2, at.zoom));
    final to = LatLng(at.target.latitude, at.target.longitude);
    if ((to.latitude - _centre.latitude).abs() < halfPixel &&
        (to.longitude - _centre.longitude).abs() < halfPixel) {
      return;
    }
    _movedTo(to);
  }

  void _moved(MapPosition at, bool byHand) {
    _zoom = at.zoom ?? _zoom;
    if (byHand && at.center != null) _movedTo(at.center!);
  }

  void _movedTo(LatLng to) {
    _lookup++; // an address still on its way is for the old point
    setState(() {
      _centre = to;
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

  Future<void> _findAddress() async {
    final mine = ++_lookup, at = _centre;
    setState(() => _address = null);
    final text = await _places.addressAt(at.latitude, at.longitude);
    if (!mounted || mine != _lookup) return;
    // The pin itself is exact, so an unknown address doesn't stop anyone.
    setState(() {
      _addressFromOsm = _places.fromOpenStreetMap;
      _address = text.isNotEmpty
          ? text
          : 'Pinned location (${at.latitude.toStringAsFixed(5)}, '
              '${at.longitude.toStringAsFixed(5)})';
    });
  }

  /// Suggestions while typing, which only Google allows.
  void _typed(String text) {
    _typing?.cancel();
    final mine = ++_query, words = text.trim();
    if (words.length < 3) {
      if (_results != null) setState(() => _results = null);
      return;
    }
    if (!_places.google) return;
    _typing = Timer(const Duration(milliseconds: 350), () async {
      final found = await _places
          .find(words, _centre.latitude, _centre.longitude, typing: true);
      if (!mounted || mine != _query || found == null) return;
      setState(() {
        _results = found.isEmpty ? null : found;
        _message = null;
      });
    });
  }

  void _closeResults() {
    _query++;
    setState(() => _results = null);
  }

  Future<void> _pick(PlaceHit hit) async {
    if (_searching) return;
    FocusScope.of(context).unfocus();
    _typing?.cancel();
    _query++;
    // The list stays until the spot is known, so that the old spot can't be
    // used by mistake.
    setState(() => _searching = true);
    final place = await _places.locate(hit);
    if (!mounted) return;
    setState(() {
      _searching = false;
      _results = null;
      if (place == null) {
        _message = 'That place could not be opened. Please search again or '
            'move the map.';
      }
    });
    if (place != null) {
      _goTo(LatLng(place.lat, place.lng), address: place.address);
    }
  }

  Future<void> _find() async {
    final words = _search.text.trim();
    if (words.isEmpty || _searching) return;
    _typing?.cancel();
    _query++;
    FocusScope.of(context).unfocus();
    setState(() {
      _searching = true;
      _message = null;
      _results = null;
    });
    List<PlaceHit>? found;
    try {
      found = await _places.find(words, _centre.latitude, _centre.longitude);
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
              widget.google ? _googleView() : _openStreetMapView(),
              _pin(),
              Positioned(
                right: 12,
                bottom: 12,
                child: Column(children: [
                  if (widget.google) ...[
                    _button(
                        _satellite
                            ? Icons.map_outlined
                            : Icons.satellite_alt_rounded,
                        _satellite ? 'Show the map' : 'Show satellite photos',
                        () => setState(() => _satellite = !_satellite)),
                    const SizedBox(height: 8),
                  ],
                  _button(Icons.add, 'Zoom in', () => _show(_zoom + 1)),
                  const SizedBox(height: 8),
                  _button(Icons.remove, 'Zoom out', () => _show(_zoom - 1)),
                  const SizedBox(height: 8),
                  _button(Icons.my_location_rounded, 'Use my location',
                      _locating ? null : _useMyLocation,
                      busy: _locating),
                ]),
              ),
              if (_results != null) _resultList(),
            ]),
          ),
          // While choosing a result, the old spot can't be used by mistake.
          if (_results == null) _bottom(),
        ]),
      );

  Widget _googleView() => g.GoogleMap(
        initialCameraPosition: g.CameraPosition(
            target: g.LatLng(_centre.latitude, _centre.longitude),
            zoom: _zoom),
        onMapCreated: (map) {
          _googleMap = map;
          // The phone's location can be known before the map is ready.
          if (_chosen) _show(_zoom);
        },
        onCameraMove: _googleMoved,
        onTap: (at) => _goTo(LatLng(at.latitude, at.longitude)),
        mapType: _satellite ? g.MapType.hybrid : g.MapType.normal,
        minMaxZoomPreference: const g.MinMaxZoomPreference(3, 21),
        myLocationEnabled: _mayLocate,
        myLocationButtonEnabled: false,
        zoomControlsEnabled: false,
        mapToolbarEnabled: false,
        compassEnabled: false,
        rotateGesturesEnabled: false,
        tiltGesturesEnabled: false,
      );

  Widget _openStreetMapView() => Stack(children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: _centre,
            initialZoom: _zoom,
            maxZoom: 19,
            interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
            onPositionChanged: _moved,
            onTap: (_, at) => _goTo(at),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.tehcs.app',
            ),
          ],
        ),
        Positioned(
          left: 6,
          bottom: 4,
          child: Container(
            color: Colors.white70,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: _credit(Colors.black87),
          ),
        ),
      ]);

  Widget _credit(Color color, {bool google = false}) =>
      Text(google ? 'Google Maps' : '© OpenStreetMap contributors',
          style: GoogleFonts.inter(fontSize: 10, color: color));

  Widget _searchBar() => Container(
        color: Dash.card,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: TextField(
          controller: _search,
          textInputAction: TextInputAction.search,
          onChanged: _typed,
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
                title: Text(p.name,
                    style: GoogleFonts.inter(
                        fontSize: 14, height: 1.35, color: Dash.text)),
                subtitle: p.area.isEmpty
                    ? null
                    : Text(p.area,
                        style: GoogleFonts.inter(
                            fontSize: 12.5, color: Dash.textMute)),
                onTap: () => _pick(p),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: _credit(Dash.textMute, google: !_places.fromOpenStreetMap),
            ),
            TextButton(
                onPressed: _closeResults,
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
                  if (widget.google && _addressFromOsm && _address != null)
                    _credit(Dash.textMute),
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
