import 'dart:convert';
import 'dart:math';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:http/http.dart' as http;

import 'region_service.dart';

/// A point the customer chose on the map, with its address in words.
class PickedPlace {
  final String address;
  final double lat, lng;
  const PickedPlace(this.address, this.lat, this.lng);
}

/// One line in the search list. Google's lines have an [id] and get their
/// exact spot from [PlaceSearch.locate]; the others already have a [place].
class PlaceHit {
  final String name, area;
  final String? id;
  final PickedPlace? place;
  const PlaceHit(this.name, {this.area = '', this.id, this.place});
}

/// Finds places by name and addresses by point.
///
/// With [google] it asks our server (`findPlace`), which asks Google. When
/// that fails, or on a map that is not Google's (Google's terms don't allow
/// its addresses there), it uses OpenStreetMap's free Nominatim, whose terms
/// forbid searching while typing.
class PlaceSearch {
  PlaceSearch(
      {required this.google,
      Future<Map> Function(Map<String, dynamic>)? call,
      DateTime Function()? now})
      : _call = call ?? _callServer,
        _now = now ?? DateTime.now;

  final bool google;
  final Future<Map> Function(Map<String, dynamic>) _call;
  final DateTime Function() _now;

  static const _headers = {
    'User-Agent': 'TEHCS-App/1.0',
    'Accept-Language': 'en',
  };
  static const _timeout = Duration(seconds: 8);

  static Future<Map> _callServer(Map<String, dynamic> data) async =>
      (await FirebaseFunctions.instance
              .httpsCallable('findPlace',
                  options: HttpsCallableOptions(timeout: _timeout))
              .call<Map>(data))
          .data;

  /// After a failure Google is left alone for a while, so that every move of
  /// the map doesn't wait for it again.
  DateTime? _downUntil;
  bool get _useGoogle =>
      google && (_downUntil == null || _now().isAfter(_downUntil!));

  /// Google charges typing and choosing as one search when they share this.
  String? _session;

  /// Whether the last address or list came from OpenStreetMap, which then has
  /// to be named on screen.
  bool fromOpenStreetMap = false;

  Future<Map?> _ask(Map<String, dynamic> data) async {
    if (!_useGoogle) return null;
    try {
      return await _call(data);
    } catch (_) {
      _downUntil = _now().add(const Duration(minutes: 2));
      return null;
    }
  }

  Future<dynamic> _nominatim(String path, Map<String, String> query) async {
    final r = await http
        .get(
            Uri.https('nominatim.openstreetmap.org', path,
                {...query, 'format': 'json'}),
            headers: _headers)
        .timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) throw Exception('Status ${r.statusCode}');
    return jsonDecode(r.body);
  }

  /// Places that match [words], nearest to the given point first. Null while
  /// [typing] means there are no suggestions to show. Throws when nothing
  /// could be asked.
  Future<List<PlaceHit>?> find(String words, double lat, double lng,
      {bool typing = false}) async {
    final uk = RegionService.current.isUK;
    final random = Random();
    _session ??=
        List.generate(24, (_) => random.nextInt(16).toRadixString(16)).join();
    final r = await _ask({
      'op': 'search',
      'text': words,
      'region': uk ? 'GB' : 'GH',
      'lat': lat,
      'lng': lng,
      'session': _session,
    });
    if (r != null) {
      fromOpenStreetMap = false;
      return [
        for (final p in r['places'] as List? ?? [])
          PlaceHit('${p['name']}', area: '${p['area']}', id: '${p['id']}'),
      ];
    }
    if (typing) return null;
    final found = await _nominatim('/search',
        {'q': words, 'limit': '6', 'countrycodes': uk ? 'gb' : 'gh'}) as List;
    fromOpenStreetMap = true;
    return [
      for (final p in found)
        PlaceHit('${p['display_name']}',
            place: PickedPlace('${p['display_name']}',
                double.parse('${p['lat']}'), double.parse('${p['lon']}'))),
    ];
  }

  /// The exact spot of a line in the list. Null when it could not be found.
  Future<PickedPlace?> locate(PlaceHit hit) async {
    if (hit.place != null) return hit.place;
    final r = await _ask({'op': 'place', 'id': hit.id, 'session': _session});
    _session = null;
    final lat = r?['lat'], lng = r?['lng'];
    if (lat is! num || lng is! num) return null;
    final address = '${r!['address'] ?? ''}';
    return PickedPlace(
        address.isEmpty
            ? [hit.name, hit.area].where((s) => s.isNotEmpty).join(', ')
            : address.toLowerCase().contains(hit.name.toLowerCase())
                ? address
                : '${hit.name}, $address',
        lat.toDouble(),
        lng.toDouble());
  }

  /// The address at a point, or '' when it has none.
  Future<String> addressAt(double lat, double lng) async {
    final r = await _ask({'op': 'address', 'lat': lat, 'lng': lng});
    final text = '${r?['address'] ?? ''}';
    fromOpenStreetMap = false;
    if (text.isNotEmpty) return text;
    try {
      final d = await _nominatim('/reverse',
          {'lat': '$lat', 'lon': '$lng', 'addressdetails': '1'});
      final a = d['address'] as Map<String, dynamic>? ?? {};
      final found = {
        a['house_number'],
        a['road'] ?? a['pedestrian'] ?? a['path'],
        a['suburb'] ?? a['neighbourhood'] ?? a['quarter'],
        a['city'] ?? a['town'] ?? a['village'] ?? a['county'],
        a['postcode'],
        a['country'],
      }.where((s) => s != null && '$s'.isNotEmpty).join(', ');
      fromOpenStreetMap = found.isNotEmpty;
      return found;
    } catch (_) {
      return '';
    }
  }
}
