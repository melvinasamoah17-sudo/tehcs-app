import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'exchange_rate.dart';
import 'region_service.dart';

/// Something the person can act on; [message] is shown as is.
class StoreException implements Exception {
  final String message;
  const StoreException(this.message);
  @override
  String toString() => message;
}

/// A product in the Twitchempire Store. Same fields as the store website.
class StoreProduct {
  final String id;
  final String name, category, unit, description;
  final double? priceGhs, priceGbp, wasGhs, wasGbp;

  /// null means "not counted": always in stock.
  final int? stock;
  final String? imageUrl;
  final DateTime? createdAt;

  const StoreProduct({
    this.id = '',
    required this.name,
    this.category = '',
    this.unit = '',
    this.description = '',
    this.priceGhs,
    this.priceGbp,
    this.wasGhs,
    this.wasGbp,
    this.stock,
    this.imageUrl,
    this.createdAt,
  });

  static double? _real(double? p) => p != null && p > 0 ? p : null;

  /// The price in pounds comes from the one in cedis, at today's rate.
  bool get converted => _real(priceGbp) == null && _real(priceGhs) != null;

  /// Price in the region's currency, or null when there is none.
  double? priceIn(AppRegion r) => !r.isUK
      ? _real(priceGhs)
      : converted
          ? ExchangeRate.toGbp(priceGhs)
          : _real(priceGbp);

  /// Old price, only when the product is really on offer.
  double? wasIn(AppRegion r) {
    final now = priceIn(r), was = !r.isUK
        ? wasGhs
        : converted
            ? ExchangeRate.toGbp(wasGhs)
            : wasGbp;
    return now != null && was != null && was > now ? was : null;
  }

  int offPercent(AppRegion r) {
    final was = wasIn(r);
    return was == null ? 0 : ((1 - priceIn(r)! / was) * 100).round();
  }

  bool get soldOut => stock != null && stock! <= 0;
  int get maxQuantity => stock == null ? 99 : max(0, stock!);
  bool canBuy(AppRegion r) => !soldOut && priceIn(r) != null;

  factory StoreProduct.fromDocument(Map<String, dynamic> doc) {
    final f = (doc['fields'] as Map<String, dynamic>?) ?? const {};
    Object? value(String key) {
      final v = f[key] as Map<String, dynamic>?;
      if (v == null || v.containsKey('nullValue')) return null;
      return v.values.first;
    }

    String text(String key) => (value(key) ?? '').toString().trim();
    double? number(String key) => double.tryParse(text(key));
    final url = text('image_url');
    return StoreProduct(
      id: (doc['name'] as String).split('/').last,
      name: text('name'),
      category: text('category'),
      unit: text('unit'),
      description: text('description'),
      priceGhs: number('price_ghs'),
      priceGbp: number('price_gbp'),
      wasGhs: number('was_ghs'),
      wasGbp: number('was_gbp'),
      stock: number('stock')?.floor(),
      imageUrl: url.startsWith('https://') ? url : null,
      createdAt: DateTime.tryParse(text('createdAt')),
    );
  }

  Map<String, dynamic> toFields() {
    Map<String, dynamic> number(num? n) => n == null
        ? {'nullValue': null}
        : n == n.roundToDouble()
            ? {'integerValue': '${n.round()}'}
            : {'doubleValue': n};
    return {
      'name': {'stringValue': name},
      'category': {'stringValue': category},
      'unit': {'stringValue': unit},
      'description': {'stringValue': description},
      'price_ghs': number(priceGhs),
      'price_gbp': number(priceGbp),
      'was_ghs': number(wasGhs),
      'was_gbp': number(wasGbp),
      'stock': number(stock),
      'image_url':
          imageUrl == null ? {'nullValue': null} : {'stringValue': imageUrl},
    };
  }
}

String storeMoney(double n, AppRegion r) =>
    r.isUK ? '£${n.toStringAsFixed(2)}' : 'GH₵ ${n.toStringAsFixed(2)}';

/// Talks to the store website's own Firebase project ("twitch-empire-store"),
/// so the app and https://twitchempirestore.vercel.app share one product list.
///
/// It is a different project from the TEHCS app, so the owner signs in to the
/// store separately. The store's security rules decide who may change products.
class StoreService {
  StoreService({http.Client? client, String? Function()? appUid})
      : _http = client ?? http.Client(),
        _appUid = appUid ?? (() => FirebaseAuth.instance.currentUser?.uid);

  static final instance = StoreService();

  static const _project = 'twitch-empire-store';
  static const _bucket = 'twitch-empire-store.firebasestorage.app';
  // Public web key, the same one the website sends to every visitor.
  static const _key = 'AIzaSyC5V9Xd1Lxz5b7tS-UrZFCQYMZkWjgj2d0';
  static const _docs = 'projects/$_project/databases/(default)/documents';
  static const _api = 'https://firestore.googleapis.com/v1';
  static const _files =
      'https://firebasestorage.googleapis.com/v0/b/$_bucket/o';

  final http.Client _http;
  final String? Function() _appUid;

  /// Last loaded product list; null until the first load.
  final products = ValueNotifier<List<StoreProduct>?>(null);

  // Owner session: kept in memory only, and only for the TEHCS account that
  // was signed in when it started.
  String? _idToken, _refreshToken, _sessionUid;
  DateTime _expires = DateTime(0);

  bool get isOwner => _refreshToken != null && _sessionUid == _appUid();

  void signOut() => _idToken = _refreshToken = _sessionUid = null;

  Future<http.Response> _send(Future<http.Response> Function() request,
      {Duration timeout = const Duration(seconds: 20)}) async {
    try {
      return await request().timeout(timeout);
    } on TimeoutException {
      throw const StoreException(
          'The store is taking too long to answer. Please try again.');
    } on SocketException {
      throw const StoreException(
          'No internet connection. Please check it and try again.');
    } on http.ClientException {
      throw const StoreException(
          'No internet connection. Please check it and try again.');
    }
  }

  Never _fail(http.Response r) {
    if (r.statusCode == 401) {
      signOut();
      throw const StoreException('Please sign in to the store again.');
    }
    if (r.statusCode == 403) {
      throw const StoreException(
          'This account is not allowed to change the store.');
    }
    if (r.statusCode == 404) {
      throw const StoreException(
          'This product no longer exists. Refresh the list.');
    }
    throw StoreException(
        'The store could not do that (error ${r.statusCode}). Please try again.');
  }

  // ── Products ──
  Future<List<StoreProduct>> load() async {
    ExchangeRate.load(client: _http).ignore();
    final all = <StoreProduct>[];
    String? page;
    do {
      final uri = Uri.parse('$_api/$_docs/products').replace(queryParameters: {
        'pageSize': '300',
        'key': _key,
        if (page != null) 'pageToken': page,
      });
      final r = await _send(() => _http.get(uri));
      if (r.statusCode != 200) {
        throw const StoreException(
            'The products could not be loaded. Please try again.');
      }
      final body = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      for (final d in (body['documents'] as List? ?? const [])) {
        all.add(StoreProduct.fromDocument(d as Map<String, dynamic>));
      }
      page = body['nextPageToken'] as String?;
    } while (page != null && page.isNotEmpty);
    all.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return products.value = all;
  }

  /// Adds [p] when it has no id, otherwise updates it. A [newPhoto] replaces
  /// the one in [StoreProduct.imageUrl].
  Future<void> save(StoreProduct p, {Uint8List? newPhoto}) async {
    final token = await _token();
    final uploaded = newPhoto == null ? null : await _upload(newPhoto, token);
    final fields = p.toFields();
    if (uploaded != null) fields['image_url'] = {'stringValue': uploaded};
    final isNew = p.id.isEmpty;
    final id = isNew ? _randomId(20) : p.id;
    final r = await _send(() => _http.post(
          Uri.parse('$_api/$_docs:commit'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'writes': [
              {
                'update': {'name': '$_docs/products/$id', 'fields': fields},
                'updateMask': {'fieldPaths': fields.keys.toList()},
                'currentDocument': {'exists': !isNew},
                'updateTransforms': [
                  for (final f in ['updatedAt', if (isNew) 'createdAt'])
                    {'fieldPath': f, 'setToServerValue': 'REQUEST_TIME'},
                ],
              }
            ]
          }),
        ));
    if (r.statusCode != 200) _fail(r);
    if (uploaded != null) await _deletePhoto(p.imageUrl);
  }

  Future<void> delete(StoreProduct p) async {
    final token = await _token();
    final r = await _send(() => _http.delete(
        Uri.parse('$_api/$_docs/products/${Uri.encodeComponent(p.id)}'),
        headers: {'Authorization': 'Bearer $token'}));
    if (r.statusCode != 200) _fail(r);
    products.value = products.value?.where((x) => x.id != p.id).toList();
    await _deletePhoto(p.imageUrl);
  }

  // ── Photos ──
  static String _contentType(Uint8List b) {
    if (b.length > 12 && b[0] == 0x89 && b[1] == 0x50) return 'image/png';
    if (b.length > 12 && b[0] == 0x52 && b[8] == 0x57) return 'image/webp';
    return 'image/jpeg';
  }

  Future<String> _upload(Uint8List bytes, String token) async {
    if (bytes.length >= 5 * 1024 * 1024) {
      throw const StoreException(
          'That photo is too big. Please choose one under 5 MB.');
    }
    final type = _contentType(bytes);
    final name =
        'product-photos/${_randomId(24)}.${type.split('/').last.replaceAll('jpeg', 'jpg')}';
    final r = await _send(
        () => _http.post(
              Uri.parse(_files).replace(
                  queryParameters: {'uploadType': 'media', 'name': name}),
              headers: {
                'Authorization': 'Firebase $token',
                'Content-Type': type,
              },
              body: bytes,
            ),
        timeout: const Duration(seconds: 90));
    if (r.statusCode != 200) _fail(r);
    final tokens =
        ((jsonDecode(r.body) as Map)['downloadTokens'] as String? ?? '')
            .split(',')
            .first;
    return '$_files/${Uri.encodeComponent(name)}?alt=media&token=$tokens';
  }

  /// Removes a photo nobody uses any more. A failure only leaves an unused
  /// file behind, so it is not shown to the owner.
  Future<void> _deletePhoto(String? url) async {
    if (url == null || !url.startsWith('$_files/product-photos%2F')) return;
    try {
      final token = await _token();
      await _send(() => _http.delete(Uri.parse(url.split('?').first),
          headers: {'Authorization': 'Firebase $token'}));
    } catch (_) {}
  }

  // ── Owner sign-in ──
  Future<void> signIn(String email, String password) async {
    final r = await _send(() => _http.post(
          Uri.parse(
              'https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=$_key'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': email.trim(),
            'password': password,
            'returnSecureToken': true,
          }),
        ));
    final body = _json(r);
    if (r.statusCode != 200) {
      final code = ((body['error'] as Map?)?['message'] ?? '').toString();
      throw StoreException(code.startsWith('TOO_MANY')
          ? 'Too many tries. Please wait a few minutes and try again.'
          : code.startsWith('USER_DISABLED')
              ? 'This store account has been turned off.'
              : 'Wrong email or password for the store.');
    }
    final token = body['idToken'] as String;
    // Customers can have store accounts too. Only owners may read all orders.
    final check = await _send(() => _http.get(
        Uri.parse('$_api/$_docs/orders?pageSize=1'),
        headers: {'Authorization': 'Bearer $token'}));
    if (check.statusCode != 200) {
      throw StoreException(check.statusCode == 403
          ? "This is a customer account. Use the store owner's account."
          : 'The store could not check this account. Please try again.');
    }
    _idToken = token;
    _refreshToken = body['refreshToken'] as String;
    _sessionUid = _appUid();
    _setExpiry(body['expiresIn']);
  }

  Future<void> sendPasswordReset(String email) async {
    final r = await _send(() => _http.post(
          Uri.parse(
              'https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=$_key'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(
              {'requestType': 'PASSWORD_RESET', 'email': email.trim()}),
        ));
    if (r.statusCode != 200) {
      throw const StoreException(
          'The reset email could not be sent. Check the email address.');
    }
  }

  Future<String> _token() async {
    if (!isOwner) {
      signOut();
      throw const StoreException('Please sign in to the store again.');
    }
    if (DateTime.now().isBefore(_expires)) return _idToken!;
    final r = await _send(() => _http.post(
          Uri.parse('https://securetoken.googleapis.com/v1/token?key=$_key'),
          body: {
            'grant_type': 'refresh_token',
            'refresh_token': _refreshToken!,
          },
        ));
    if (r.statusCode != 200) {
      signOut();
      throw const StoreException('Please sign in to the store again.');
    }
    final body = _json(r);
    _idToken = body['id_token'] as String;
    _refreshToken = body['refresh_token'] as String;
    _setExpiry(body['expires_in']);
    return _idToken!;
  }

  void _setExpiry(Object? seconds) => _expires = DateTime.now()
      .add(Duration(seconds: (int.tryParse('$seconds') ?? 3600) - 120));

  static Map<String, dynamic> _json(http.Response r) {
    try {
      return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      return const {};
    }
  }

  static String _randomId(int length) {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final rnd = Random.secure();
    return List.generate(length, (_) => chars[rnd.nextInt(chars.length)])
        .join();
  }
}

/// The shopping cart, remembered on this phone.
class StoreCart extends ChangeNotifier {
  static const _prefKey = 'store_cart';
  static final instance = StoreCart();

  final Map<String, int> _items = {};
  bool _loaded = false;

  int quantityOf(String id) => _items[id] ?? 0;
  int get count => _items.values.fold(0, (a, b) => a + b);

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_prefKey);
      if (saved == null) return;
      (jsonDecode(saved) as Map<String, dynamic>)
          .forEach((id, q) => _items.putIfAbsent(id, () => q as int));
      notifyListeners();
    } catch (_) {}
  }

  void set(StoreProduct p, int quantity) {
    final q = min(quantity, p.maxQuantity);
    q <= 0 ? _items.remove(p.id) : _items[p.id] = q;
    _changed();
  }

  /// Drops deleted or sold-out products and follows the current stock.
  void sync(List<StoreProduct> products) {
    final byId = {for (final p in products) p.id: p};
    final before = jsonEncode(_items);
    _items.removeWhere((id, _) => byId[id]?.soldOut ?? true);
    _items.updateAll((id, q) => min(q, byId[id]!.maxQuantity));
    if (jsonEncode(_items) != before) _changed();
  }

  void remove(Iterable<String> ids) {
    ids.toList().forEach(_items.remove);
    _changed();
  }

  void _changed() {
    notifyListeners();
    final data = jsonEncode(_items);
    SharedPreferences.getInstance()
        .then((p) => p.setString(_prefKey, data))
        .ignore();
  }
}

typedef StoreLine = ({StoreProduct product, int quantity});

/// The WhatsApp order, worded like the website's.
String storeOrderMessage({
  required String ref,
  required List<StoreLine> lines,
  required AppRegion region,
  required String payment,
  required String name,
  required String phone,
  required String address,
  String note = '',
}) {
  final total = storeTotal(lines, region);
  return [
    'New order $ref for Twitchempire Store',
    '',
    for (final l in lines)
      '• ${l.product.name}${l.product.unit.isEmpty ? '' : ' (${l.product.unit})'}'
          ' x ${l.quantity} = '
          '${storeMoney(l.product.priceIn(region)! * l.quantity, region)}',
    '',
    'Total: ${storeMoney(total, region)}',
    'Payment: $payment',
    '',
    'Name: $name',
    'Phone: $phone',
    'Address: $address',
    if (note.isNotEmpty) 'Note: $note',
  ].join('\n');
}

double storeTotal(List<StoreLine> lines, AppRegion region) => lines.fold(
    0, (sum, l) => sum + (l.product.priceIn(region) ?? 0) * l.quantity);

/// WhatsApp link to the store's team in [region].
Uri storeWhatsApp(AppRegion region, String text) => Uri.parse(
    'https://wa.me/${region.office.replaceAll('+', '')}?text=${Uri.encodeComponent(text)}');
