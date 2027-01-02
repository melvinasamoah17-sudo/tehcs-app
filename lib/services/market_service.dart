import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'payment_service.dart' show Money, PayState;
import 'place_search.dart' show PickedPlace;

// Twitch African Market: TEHCS's own shopping team buys the groceries and
// brings them. Prices at the market move every day, so they are estimates.
// The management page (manage/market.js) uses the same lists and sums: keep
// the two in step.

/// Key, name and what is in it.
const marketCategories = {
  'vegetables': ('Fresh vegetables', 'Tomatoes, onions, pepper, okra'),
  'fish': ('Fish and seafood', 'Dry and smoked fish, kobi, prawns'),
  'staples': ('African staples', 'Yam, plantain, cassava, gari'),
  'spices': ('Spices and ingredients', 'Ginger, garlic, dawadawa'),
  'pantry': ('Pantry', 'Palm oil, beans, maize'),
  'traditional': ('Traditional products', 'Shito, sobolo, tom brown'),
};

const marketPayments = [
  'MTN MoMo', 'Telecel Cash', 'AirtelTigo Money', 'Bank transfer', //
];
const marketSteps = [
  'placed', 'confirmed', 'shopping', 'packed', 'on_the_way', 'completed', //
];
const marketMaxOfOne = 50, marketMaxItems = 60;

class MarketException implements Exception {
  final String message;
  const MarketException(this.message);
  @override
  String toString() => message;
}

String marketMoney(double n) => 'GH₵ ${n.toStringAsFixed(2)}';
double _round(double n) => (n * 100).roundToDouble() / 100;
String _text(Object? v) => v is String ? v : '';
double _num(Object? v, [double or = 0]) =>
    v is num && v.isFinite ? v.toDouble() : or;
DateTime? _date(Object? v) => v is Timestamp ? v.toDate() : null;
List<String> _list(Object? v) =>
    v is List ? [...v.whereType<String>()] : const [];

// Ghana has the time of UTC all year, wherever the phone is.
DateTime marketNow() => DateTime.now().toUtc();
DateTime marketToday([DateTime? now]) {
  final n = now ?? marketNow();
  return DateTime.utc(n.year, n.month, n.day);
}

String marketIso(DateTime d) => d.toIso8601String().substring(0, 10);

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];
String marketDay(DateTime d) =>
    '${_days[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';

/// How the admin set up the market. Closed until the admin opens it.
class MarketSettings {
  final bool open, expressOn;

  /// The shopping fee: a part of the items, but at least [feeMin].
  final double feePercent, feeMin, expressFee;

  /// Express orders are taken until this time ('15:00') and arrive in about
  /// [expressHours] hours.
  final String expressUntil;
  final int expressHours;

  /// Delivery times such as '09:00 to 12:00'.
  final List<String> slots;

  /// Days without delivery: 1 is Monday, 7 is Sunday.
  final List<int> closedDays;

  /// Up to this many days ahead is "scheduled", and after that "pre-booked".
  final int scheduleDays, prebookDays;
  const MarketSettings({
    this.open = false,
    this.expressOn = false,
    this.feePercent = 10,
    this.feeMin = 20,
    this.expressFee = 0,
    this.expressUntil = '15:00',
    this.expressHours = 4,
    this.slots = const [],
    this.closedDays = const [],
    this.scheduleDays = 7,
    this.prebookDays = 30,
  });

  factory MarketSettings.fromMap(Map<String, dynamic>? m) => MarketSettings(
        open: m?['open'] == true,
        expressOn: m?['expressOn'] == true,
        feePercent: _num(m?['feePercent'], 10),
        feeMin: _num(m?['feeMin'], 20),
        expressFee: _num(m?['expressFee']),
        expressUntil: _text(m?['expressUntil'] ?? '15:00'),
        expressHours: _num(m?['expressHours'], 4).toInt(),
        slots: _list(m?['slots']),
        closedDays: [
          if (m?['closedDays'] case final List l)
            for (final d in l)
              if (d is num) d.toInt()
        ],
        scheduleDays: _num(m?['scheduleDays'], 7).toInt(),
        prebookDays: _num(m?['prebookDays'], 30).toInt(),
      );

  double shoppingFee(double items) =>
      items <= 0 ? 0 : _round(max(feeMin, items * feePercent / 100));

  bool delivers(DateTime day) => !closedDays.contains(day.weekday);

  bool expressNow([DateTime? now]) {
    final n = now ?? marketNow();
    final time =
        '${'${n.hour}'.padLeft(2, '0')}:${'${n.minute}'.padLeft(2, '0')}';
    return expressOn && delivers(n) && time.compareTo(expressUntil) < 0;
  }

  /// 'scheduled' or 'prebooked' for a day that can be chosen, or null.
  String? kindOf(DateTime day, [DateTime? now]) {
    final ahead = day.difference(marketToday(now)).inDays;
    if (ahead < 1 || ahead > prebookDays || !delivers(day)) return null;
    return ahead <= scheduleDays ? 'scheduled' : 'prebooked';
  }
}

class MarketArea {
  final String id, name, city;
  final double fee;
  const MarketArea(
      {required this.id, required this.name, this.city = '', this.fee = 0});
  factory MarketArea.fromMap(String id, Map<String, dynamic> m) => MarketArea(
      id: id,
      name: _text(m['name']),
      city: _text(m['city']),
      fee: _num(m['fee']));
}

class MarketProduct {
  final String id, name, category, unit, description, image;
  final double price;

  /// Not at the market now, for example out of season.
  final bool available;
  const MarketProduct(
      {required this.id,
      required this.name,
      required this.category,
      this.unit = '',
      this.description = '',
      this.image = '',
      this.price = 0,
      this.available = true});
  factory MarketProduct.fromMap(String id, Map<String, dynamic> m) =>
      MarketProduct(
          id: id,
          name: _text(m['name']),
          category: _text(m['category']),
          unit: _text(m['unit']),
          description: _text(m['description']),
          image: _text(m['image']),
          price: _num(m['price']),
          available: m['available'] != false);
}

typedef MarketLine = ({MarketProduct product, int qty});

double marketItems(List<MarketLine> lines) =>
    _round(lines.fold(0.0, (a, l) => a + l.product.price * l.qty));

/// What the customer fills in at the checkout.
class MarketCheckout {
  final String name, phone, detail, payment, note, slot;
  final PickedPlace place;
  final MarketArea area;

  /// Today for express.
  final DateTime day;
  final bool express;

  /// When something is missing or dearer: ask me, or leave it out.
  final bool ask;
  const MarketCheckout(
      {required this.name,
      required this.phone,
      required this.place,
      this.detail = '',
      required this.area,
      required this.day,
      this.slot = '',
      this.express = false,
      required this.payment,
      this.note = '',
      this.ask = true});
}

class MarketItem {
  final String name, unit;
  final double price;
  final int qty;
  MarketItem.fromMap(Map m)
      : name = _text(m['name']),
        unit = _text(m['unit']),
        price = _num(m['price']),
        qty = _num(m['qty'], 1).toInt();
}

class MarketOrder {
  final String id, ref, status, address, area, slot, kind, payment;
  final String payInfo, reason, note;
  final List<MarketItem> items;
  final double itemsTotal, shoppingFee, deliveryFee, expressFee, total;
  final DateTime? day, createdAt;
  final PayState payState;
  MarketOrder.fromMap(this.id, Map<String, dynamic> m)
      : ref = _text(m['ref']),
        status = _text(m['status']),
        address = _text(m['address']),
        area = _text(m['area']),
        slot = _text(m['slot']),
        kind = _text(m['kind']),
        payment = _text(m['payment']),
        payInfo = _text(m['payInfo']),
        reason = _text(m['reason']),
        note = _text(m['note']),
        items = [
          if (m['items'] case final List l)
            for (final i in l)
              if (i is Map) MarketItem.fromMap(i)
        ],
        itemsTotal = _num(m['itemsTotal']),
        shoppingFee = _num(m['shoppingFee']),
        deliveryFee = _num(m['deliveryFee']),
        expressFee = _num(m['expressFee']),
        total = _num(m['total']),
        day = DateTime.tryParse('${_text(m['day'])}T00:00:00Z'),
        createdAt = _date(m['createdAt']),
        payState = PayState.of(m['payState']);

  bool get open => status != 'completed' && status != 'cancelled';

  /// Nothing is bought yet. After paying, TEHCS cancels and refunds.
  bool get canCancel =>
      const {'placed', 'confirmed'}.contains(status) &&
      !payState.paid &&
      !payState.onItsWay;
  Money? get due => status == 'confirmed'
      ? Money((total * 100).round(), 'GHS')
      : null;

  String get state => switch (status) {
        'placed' => 'Waiting for TEHCS',
        'confirmed' => payState.paid ? 'Paid. We shop soon' : 'Please pay',
        'shopping' => 'We are shopping',
        'packed' => 'Bought and packed',
        'on_the_way' => 'On the way to you',
        'completed' => 'Delivered',
        'cancelled' => 'Cancelled',
        _ => status,
      };

  String get when => [
        if (day case final d?) marketDay(d),
        if (kind == 'express') 'express' else slot,
      ].where((t) => t.isNotEmpty).join(', ');
}

class MarketService {
  MarketService(
      {FirebaseFirestore? db,
      String Function()? uid,
      String Function()? email,
      DateTime Function()? now})
      : _givenDb = db,
        _uid = uid ?? (() => FirebaseAuth.instance.currentUser?.uid ?? ''),
        _email =
            email ?? (() => FirebaseAuth.instance.currentUser?.email ?? ''),
        now = now ?? marketNow;
  static final instance = MarketService();

  final FirebaseFirestore? _givenDb;
  final String Function() _uid, _email;
  final DateTime Function() now;
  FirebaseFirestore get _db => _givenDb ?? FirebaseFirestore.instance;
  DocumentReference<Map<String, dynamic>> get _settings =>
      _db.collection('market_settings').doc('main');
  CollectionReference<Map<String, dynamic>> get _orders =>
      _db.collection('market_orders');

  Future<T> _try<T>(Future<T> Function() work) async {
    try {
      return await work().timeout(const Duration(seconds: 30));
    } on MarketException {
      rethrow;
    } on TimeoutException {
      throw const MarketException(
          'This is taking too long. Check your internet, then look in My market orders before trying again.');
    } on FirebaseException catch (e) {
      debugPrint('Market: ${e.code} ${e.message}');
      throw MarketException(switch (e.code) {
        'permission-denied' =>
          'This did not work. A price or fee may have just changed. Please open the market again.',
        'unavailable' ||
        'network-request-failed' =>
          'No internet connection. Please check it and try again.',
        _ => 'Something went wrong. Please try again.',
      });
    }
  }

  /// Everything counts as closed when the settings can't be read.
  Stream<MarketSettings> settings() => _settings
      .snapshots()
      .map((d) => MarketSettings.fromMap(d.data()))
      .transform(StreamTransformer.fromHandlers(
          handleError: (_, __, sink) => sink.add(const MarketSettings())));

  /// What can be ordered: everything with a price.
  Stream<List<MarketProduct>> products() => _db
      .collection('market_products')
      .where('active', isEqualTo: true)
      .snapshots()
      .map((s) => [
            for (final d in s.docs)
              if (MarketProduct.fromMap(d.id, d.data()) case final p
                  when p.price > 0 && p.unit.isNotEmpty)
                p
          ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())));

  Stream<List<MarketArea>> areas() => _db
      .collection('market_areas')
      .where('active', isEqualTo: true)
      .snapshots()
      .map((s) => [for (final d in s.docs) MarketArea.fromMap(d.id, d.data())]
        ..sort((a, b) => a.name.compareTo(b.name)));

  Future<({String name, String phone})> profile() async {
    try {
      final m = (await _db.collection('clients').doc(_uid()).get()).data();
      return (name: _text(m?['name']), phone: _text(m?['phone']));
    } catch (_) {
      return (name: '', phone: '');
    }
  }

  static String _ref() {
    // No letters or numbers that are easily mixed up.
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(6, (_) => chars[r.nextInt(chars.length)]).join();
  }

  /// Sends the order. [shown] is the total the customer saw: with any new
  /// price or fee nothing is ordered.
  Future<void> order(List<MarketLine> lines, MarketCheckout c, double shown) =>
      _try(() async {
        final found = await Future.wait([
          for (final l in lines)
            _db.collection('market_products').doc(l.product.id).get()
        ]);
        final items = <MarketLine>[];
        for (final (i, d) in found.indexed) {
          final p =
              d.exists ? MarketProduct.fromMap(d.id, d.data()!) : null;
          if (p == null ||
              d.data()!['active'] != true ||
              !p.available ||
              p.price <= 0) {
            throw MarketException(
                '${lines[i].product.name} is not at the market now. Please take it out of your basket.');
          }
          items.add((product: p, qty: lines[i].qty));
        }
        final s = MarketSettings.fromMap((await _settings.get()).data());
        final at = (await _db.collection('market_areas').doc(c.area.id).get())
            .data();
        final time = now();
        final kind = c.express
            ? (s.expressNow(time) && c.day == marketToday(time)
                ? 'express'
                : null)
            : s.slots.contains(c.slot)
                ? s.kindOf(c.day, time)
                : null;
        if (kind == null || at == null || at['active'] != true) {
          throw const MarketException(
              'This delivery is no longer possible. Please choose another time or area.');
        }
        final sum = marketItems(items), fee = s.shoppingFee(sum);
        final delivery = _num(at['fee']);
        final extra = c.express ? s.expressFee : 0.0;
        final total = _round(sum + fee + delivery + extra);
        if (total != shown) {
          throw MarketException(
              'A price has just changed. The new total is ${marketMoney(total)}. Please look at your basket and order again.');
        }
        await _orders.add({
          'ref': _ref(),
          'uid': _uid(),
          'customerName': c.name,
          'customerEmail': _email(),
          'phone': c.phone,
          'items': [
            for (final l in items)
              {
                'productId': l.product.id,
                'name': l.product.name,
                'unit': l.product.unit,
                'price': l.product.price,
                'qty': l.qty,
              }
          ],
          'itemsTotal': sum,
          'shoppingFee': fee,
          'deliveryFee': delivery,
          'expressFee': extra,
          'total': total,
          'currency': 'GHS',
          'areaId': c.area.id,
          'area': _text(at['name']),
          'city': _text(at['city']),
          'address':
              [c.detail, c.place.address].where((t) => t.isNotEmpty).join(', '),
          'lat': c.place.lat,
          'lng': c.place.lng,
          'kind': kind,
          'day': marketIso(c.day),
          'slot': c.express ? '' : c.slot,
          'payment': c.payment,
          'ask': c.ask,
          'note': c.note,
          'status': 'placed',
          'history': [
            {'status': 'placed', 'at': Timestamp.now()}
          ],
          'createdAt': FieldValue.serverTimestamp(),
        });
      });

  Stream<List<MarketOrder>> myOrders() =>
      _orders.where('uid', isEqualTo: _uid()).snapshots().map((s) => [
            for (final d in s.docs) MarketOrder.fromMap(d.id, d.data())
          ]..sort((a, b) => (b.createdAt ?? DateTime.now())
              .compareTo(a.createdAt ?? DateTime.now())));

  /// Whether I ever ordered, so my orders can be found while it is closed.
  Future<bool> hasOrders() async {
    try {
      final s =
          await _orders.where('uid', isEqualTo: _uid()).limit(1).get();
      return s.docs.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<void> cancel(MarketOrder o) =>
      _try(() => _orders.doc(o.id).update({
            'status': 'cancelled',
            'history': FieldValue.arrayUnion([
              {'status': 'cancelled', 'at': Timestamp.now()}
            ]),
            'updatedAt': FieldValue.serverTimestamp(),
          }));
}

/// The basket, kept on this phone: product and how many.
class MarketBasket extends ChangeNotifier {
  static const _key = 'market_basket';
  static final instance = MarketBasket();
  final _items = <String, int>{};
  Future<void>? _loading;

  Future<void> load() => _loading ??= () async {
        try {
          final saved =
              (await SharedPreferences.getInstance()).getString(_key);
          if (saved == null) return;
          for (final MapEntry(key: id, value: n)
              in (jsonDecode(saved) as Map).entries) {
            // Something added while this was loading is newer.
            if (n is int && n > 0) _items.putIfAbsent('$id', () => n);
          }
          notifyListeners();
        } catch (_) {}
      }();

  int of(String id) => _items[id] ?? 0;

  void set(String id, int qty) {
    if (qty <= 0) {
      _items.remove(id);
    } else {
      _items[id] = min(qty, marketMaxOfOne);
    }
    _changed();
  }

  void clear() {
    _items.clear();
    _changed();
  }

  List<MarketLine> lines(List<MarketProduct> products) => [
        for (final p in products)
          if (of(p.id) > 0) (product: p, qty: of(p.id))
      ];

  void _changed() {
    notifyListeners();
    SharedPreferences.getInstance()
        .then((p) => p.setString(_key, jsonEncode(_items)))
        .ignore();
  }
}
