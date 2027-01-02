import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'payment_service.dart';
import 'region_service.dart';
import 'store_service.dart';

/// Must match `fashionCategories` in the management website (manage/fashion.js)
/// and the list in firestore.rules.
const fashionCategories = [
  "Women's Fashion",
  "Men's Fashion",
  "Children's Fashion",
  'Shoes and Accessories',
  'Wigs and Hair Extensions',
  'Tailoring and Custom Wear',
];

const fashionMaxPhotos = 5;

/// A problem that can be shown to the person as it is.
class FashionException implements Exception {
  final String message;
  const FashionException(this.message);
  @override
  String toString() => message;
}

String fashionMoney(double n, String currency) => currency == 'GBP'
    ? '£${n.toStringAsFixed(2)}'
    : 'GH₵ ${n.toStringAsFixed(2)}';

String currencyOf(AppRegion r) => r.isUK ? 'GBP' : 'GHS';

double? _num(Object? v) => v is num && v > 0 ? v.toDouble() : null;
String _text(Object? v) => (v ?? '').toString();
DateTime? _date(Object? v) => v is Timestamp ? v.toDate() : null;
List<Map<String, dynamic>> _maps(Object? v) => [
      if (v is List)
        for (final m in v)
          if (m is Map) Map<String, dynamic>.from(m)
    ];

/// One size and colour of a product. [qty] is null when it is made to order.
class FashionVariant {
  final String size, colour;
  final int? qty;
  const FashionVariant({this.size = '', this.colour = '', this.qty});

  bool get soldOut => qty != null && qty! <= 0;
  int get max => qty == null ? 20 : min(20, qty!);
  bool matches(String s, String c) => size == s && colour == c;
  static String describe(String size, String colour) =>
      [size, colour].where((x) => x.isNotEmpty).join(', ');
  String get label => describe(size, colour);

  factory FashionVariant.fromMap(Map<String, dynamic> m) => FashionVariant(
      size: _text(m['size']),
      colour: _text(m['colour']),
      qty: (m['qty'] as num?)?.toInt());
  Map<String, dynamic> toMap() => {'size': size, 'colour': colour, 'qty': qty};
}

class FashionProduct {
  final String id, name, description, category;

  /// The seller's account, or '' for TEHCS itself.
  final String vendorId, vendorName;
  final double? priceGhs, priceGbp;
  final List<String> images;
  final List<FashionVariant> variants;
  final bool active;

  /// Shown under Best sellers. Only the admin can set it.
  final bool best;
  final DateTime? createdAt;

  const FashionProduct({
    this.id = '',
    required this.name,
    this.description = '',
    required this.category,
    this.vendorId = '',
    this.vendorName = 'TEHCS',
    this.priceGhs,
    this.priceGbp,
    this.images = const [],
    this.variants = const [],
    this.active = true,
    this.best = false,
    this.createdAt,
  });

  double? priceIn(AppRegion r) => r.isUK ? priceGbp : priceGhs;

  /// No price at all: the customer asks for one (custom wear).
  bool get onRequest => priceGhs == null && priceGbp == null;
  bool soldIn(AppRegion r) => onRequest || priceIn(r) != null;
  bool get soldOut => variants.every((v) => v.soldOut);
  bool get madeToOrder => variants.any((v) => v.qty == null);
  int get stock => variants.fold(0, (a, v) => a + (v.qty ?? 0));

  /// Added in the last 30 days.
  bool get isNew =>
      createdAt != null &&
      DateTime.now().difference(createdAt!) < const Duration(days: 30);

  FashionVariant? variant(String size, String colour) {
    for (final v in variants) {
      if (v.matches(size, colour)) return v;
    }
    return null;
  }

  factory FashionProduct.fromMap(String id, Map<String, dynamic> d) =>
      FashionProduct(
        id: id,
        name: _text(d['name']),
        description: _text(d['description']),
        category: _text(d['category']),
        vendorId: _text(d['vendorId']),
        vendorName: _text(d['vendorName']),
        priceGhs: _num(d['priceGhs']),
        priceGbp: _num(d['priceGbp']),
        images: [
          for (final u in (d['images'] as List?) ?? const [])
            if (u is String && u.startsWith('https://')) u
        ],
        variants: _maps(d['variants']).map(FashionVariant.fromMap).toList(),
        active: d['active'] == true,
        best: d['best'] == true,
        createdAt: _date(d['createdAt']),
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'description': description,
        'category': category,
        'vendorId': vendorId,
        'vendorName': vendorName,
        'priceGhs': priceGhs,
        'priceGbp': priceGbp,
        'images': images,
        'variants': [for (final v in variants) v.toMap()],
        'active': active,
        'best': best,
      };
}

class FashionItem {
  final String productId, name, image, size, colour;
  final double price;
  final int qty;
  const FashionItem(
      {required this.productId,
      required this.name,
      this.image = '',
      this.size = '',
      this.colour = '',
      required this.price,
      required this.qty});

  String get details => FashionVariant.describe(size, colour);

  factory FashionItem.fromMap(Map<String, dynamic> m) => FashionItem(
        productId: _text(m['productId']),
        name: _text(m['name']),
        image: _text(m['image']),
        size: _text(m['size']),
        colour: _text(m['colour']),
        price: (m['price'] as num?)?.toDouble() ?? 0,
        qty: (m['qty'] as num?)?.toInt() ?? 0,
      );
  Map<String, dynamic> toMap() => {
        'productId': productId,
        'name': name,
        'image': image,
        'size': size,
        'colour': colour,
        'price': price,
        'qty': qty,
      };
}

/// The steps of an order, in order. 'cancelled' can follow any but the last.
const _deliverySteps = [
  'placed',
  'confirmed',
  'packed',
  'on_the_way',
  'completed'
];
const _collectionSteps = ['placed', 'confirmed', 'ready', 'completed'];

String fashionStatus(String status, {required bool delivery}) =>
    switch (status) {
      'placed' => 'Order placed',
      'confirmed' => 'Confirmed',
      'packed' => 'Packed',
      'on_the_way' => 'On the way',
      'ready' => 'Ready to collect',
      'completed' => delivery ? 'Delivered' : 'Collected',
      'cancelled' => 'Cancelled',
      _ => status,
    };

/// Orders from the Twitchempire Store are kept with the fashion orders, so
/// they are confirmed, paid and followed in the same way. This name as the
/// seller tells them apart; sellers cannot choose it (see firestore.rules).
const storeShop = 'Twitchempire Store';

class FashionOrder {
  final String id, ref, uid, customerName, customerEmail, phone;
  final String vendorId, vendorName, currency, address, payment, note, payInfo;
  final String status;
  final List<FashionItem> items;
  final double itemsTotal;
  final double? deliveryFee;

  /// What the items cost after talking to the customer, when it differs.
  final double? agreedPrice;
  final bool delivery, paid;
  final PayState pay;

  /// TEHCS has passed the money on to the seller.
  final bool sellerPaid;
  final List<({String status, DateTime? at})> history;
  final DateTime? createdAt;

  const FashionOrder({
    this.id = '',
    required this.ref,
    required this.uid,
    required this.customerName,
    this.customerEmail = '',
    required this.phone,
    this.vendorId = '',
    this.vendorName = 'TEHCS',
    required this.currency,
    required this.delivery,
    this.address = '',
    required this.payment,
    this.note = '',
    this.payInfo = '',
    this.status = 'placed',
    required this.items,
    required this.itemsTotal,
    this.deliveryFee,
    this.agreedPrice,
    this.paid = false,
    this.pay = const PayState(),
    this.sellerPaid = false,
    this.history = const [],
    this.createdAt,
  });

  double get itemsPrice => agreedPrice ?? itemsTotal;
  double get total => itemsPrice + (deliveryFee ?? 0);

  /// What the customer can pay now. Paying online is possible at once, for the
  /// items only; otherwise TEHCS confirms the order first.
  Money? get due => status == 'placed' && payment == payOnline && !paid
      ? Money((itemsTotal * 100).round(), currency)
      : paid ||
          status == 'placed' ||
          status == 'cancelled' ||
          (delivery && deliveryFee == null)
      ? null
      : Money((total * 100).round(), currency);

  /// What is left after paying at checkout: mostly the delivery cost.
  Money? get stillToPay {
    final left = (total * 100).round() - pay.amount;
    return paid && pay.paid && left > 0 && status != 'cancelled'
        ? Money(left, currency)
        : null;
  }

  List<String> get steps => delivery ? _deliverySteps : _collectionSteps;
  bool get open => status != 'completed' && status != 'cancelled';
  bool get stockTaken => history.any((h) => h.status == 'confirmed');
  String get statusName => fashionStatus(status, delivery: delivery);
  int get count => items.fold(0, (a, i) => a + i.qty);
  bool get fromSeller => vendorId.isNotEmpty;
  bool get fromStore => !fromSeller && vendorName == storeShop;

  /// How its payment is named. Same as `describe` in functions/payments.js.
  String get what => '${fromStore ? 'Store' : 'Fashion'} order $ref';
  String get category => fromStore ? storeShop : 'Fashion & Style';

  /// Money TEHCS received for a finished order and still has to pass on.
  bool get owedToSeller =>
      fromSeller && paid && !sellerPaid && status == 'completed';

  /// The step after this one, or null when the order has finished.
  String? get next {
    final i = steps.indexOf(status);
    return i < 0 || i == steps.length - 1 ? null : steps[i + 1];
  }

  DateTime? reached(String step) {
    for (final h in history.reversed) {
      if (h.status == step) return h.at;
    }
    return null;
  }

  factory FashionOrder.fromMap(String id, Map<String, dynamic> d) =>
      FashionOrder(
        id: id,
        ref: _text(d['ref']),
        uid: _text(d['uid']),
        customerName: _text(d['customerName']),
        customerEmail: _text(d['customerEmail']),
        phone: _text(d['phone']),
        vendorId: _text(d['vendorId']),
        vendorName: _text(d['vendorName']),
        currency: _text(d['currency']),
        delivery: d['delivery'] == true,
        address: _text(d['address']),
        payment: _text(d['payment']),
        note: _text(d['note']),
        payInfo: _text(d['payInfo']),
        status: _text(d['status']),
        items: _maps(d['items']).map(FashionItem.fromMap).toList(),
        itemsTotal: (d['itemsTotal'] as num?)?.toDouble() ?? 0,
        deliveryFee: (d['deliveryFee'] as num?)?.toDouble(),
        agreedPrice: (d['agreedPrice'] as num?)?.toDouble(),
        paid: d['paid'] == true,
        pay: PayState.of(d['payState']),
        sellerPaid: d['sellerPaid'] == true,
        history: [
          for (final h in _maps(d['history']))
            (status: _text(h['status']), at: _date(h['at']))
        ],
        createdAt: _date(d['createdAt']),
      );
}

class FashionVendor {
  final String id, shopName, phone, about, email;

  /// 'pending' | 'approved' | 'suspended'
  final String status;
  const FashionVendor(
      {required this.id,
      required this.shopName,
      this.phone = '',
      this.about = '',
      this.email = '',
      this.status = 'pending'});

  factory FashionVendor.fromMap(String id, Map<String, dynamic> d) =>
      FashionVendor(
          id: id,
          shopName: _text(d['shopName']),
          phone: _text(d['phone']),
          about: _text(d['about']),
          email: _text(d['email']),
          status: _text(d['status']));
}

/// What the customer typed at checkout.
typedef FashionCheckout = ({
  String name,
  String phone,
  bool delivery,
  String address,
  String payment,
  String note
});

typedef FashionLine = ({
  FashionProduct product,
  FashionVariant variant,
  int qty
});

/// Products, orders and sellers of TEHCS Fashion & Style.
class FashionService {
  FashionService(
      {FirebaseFirestore? db,
      StoreService? store,
      PaymentService? pay,
      String Function()? uid,
      String Function()? email,
      Future<String> Function(String path, Uint8List bytes)? upload,
      Future<void> Function(String url)? deletePhoto})
      : _givenDb = db,
        _givenStore = store,
        _givenPay = pay,
        _uid = uid ?? (() => FirebaseAuth.instance.currentUser?.uid ?? ''),
        _email =
            email ?? (() => FirebaseAuth.instance.currentUser?.email ?? ''),
        _upload = upload ?? _uploadPhoto,
        _deletePhoto = deletePhoto ?? _removePhoto;

  static final instance = FashionService();

  final FirebaseFirestore? _givenDb;
  final PaymentService? _givenPay;
  final StoreService? _givenStore;
  StoreService get _store => _givenStore ?? StoreService.instance;
  final String Function() _uid, _email;
  final Future<String> Function(String, Uint8List) _upload;
  final Future<void> Function(String) _deletePhoto;

  FirebaseFirestore get _db => _givenDb ?? FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> get _products =>
      _db.collection('fashion_products');
  CollectionReference<Map<String, dynamic>> get _orders =>
      _db.collection('fashion_orders');
  CollectionReference<Map<String, dynamic>> get _vendors =>
      _db.collection('fashion_vendors');

  String get uid => _uid();

  static Future<String> _uploadPhoto(String path, Uint8List bytes) async {
    final ref = FirebaseStorage.instance.ref(path);
    await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    return ref.getDownloadURL();
  }

  static Future<void> _removePhoto(String url) =>
      FirebaseStorage.instance.refFromURL(url).delete();

  static String _random(int n) {
    // No letters or numbers that are easily mixed up.
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(n, (_) => chars[r.nextInt(chars.length)]).join();
  }

  /// Runs [work] and turns technical problems into a clear message.
  Future<T> _try<T>(Future<T> Function() work,
      {Duration limit = const Duration(seconds: 30)}) async {
    try {
      return await work().timeout(limit);
    } on FashionException {
      rethrow;
    } on TimeoutException {
      throw const FashionException(
          'This is taking too long. Check your internet, then look before trying again: it may have gone through.');
    } on FirebaseException catch (e) {
      debugPrint('Fashion: ${e.code} ${e.message}');
      throw FashionException(switch (e.code) {
        'permission-denied' ||
        'unauthorized' =>
          'This is not allowed for your account.',
        'unavailable' ||
        'network-request-failed' ||
        'retry-limit-exceeded' =>
          'No internet connection. Please check it and try again.',
        _ => 'Something went wrong. Please try again.',
      });
    }
  }

  // ── Shop ──

  /// What customers can buy, newest first; null until the first load.
  final products = ValueNotifier<List<FashionProduct>?>(null);

  Future<List<FashionProduct>> load() => _try(() async {
        final snap = await _products.where('active', isEqualTo: true).get();
        return products.value = _sorted(snap);
      });

  static List<FashionProduct> _sorted(QuerySnapshot<Map<String, dynamic>> s) =>
      [for (final d in s.docs) FashionProduct.fromMap(d.id, d.data())]..sort(
          (a, b) => (b.createdAt ?? DateTime.now())
              .compareTo(a.createdAt ?? DateTime.now()));

  // ── Buying ──

  /// Name, phone and address saved on the customer's profile.
  Future<Map<String, String>> profile() async {
    try {
      final d = (await _db.collection('clients').doc(uid).get()).data() ?? {};
      return {
        for (final k in ['name', 'phone', 'address']) k: _text(d[k])
      };
    } catch (_) {
      return const {};
    }
  }

  /// Places one order per seller. Prices and stock are read again first, so
  /// a customer never orders at an old price. Returns the new order ids.
  Future<List<String>> placeOrders(
      List<FashionLine> lines, FashionCheckout c, AppRegion region) {
    if (uid.isEmpty) {
      throw const FashionException('Please sign in to order.');
    }
    return _try(() => _db.runTransaction((tx) async {
          final fresh = <String, FashionProduct>{};
          for (final id in {for (final l in lines) l.product.id}) {
            final snap = await tx.get(_products.doc(id));
            if (snap.exists) {
              fresh[id] = FashionProduct.fromMap(id, snap.data()!);
            }
          }
          final bySeller = <String, List<FashionItem>>{};
          for (final l in lines) {
            final p = fresh[l.product.id];
            final price = p?.priceIn(region);
            final v = p?.variant(l.variant.size, l.variant.colour);
            if (p == null || !p.active || price == null || v == null) {
              throw FashionException(
                  '${l.product.name} is no longer for sale. Please remove it from your basket.');
            }
            if (v.qty != null && v.qty! < l.qty) {
              throw FashionException(v.soldOut
                  ? '${p.name} has just sold out. Please remove it from your basket.'
                  : 'Only ${v.qty} of ${p.name} left. Please change your basket.');
            }
            if (price != l.product.priceIn(region)) {
              throw FashionException(
                  'The price of ${p.name} has changed to ${fashionMoney(price, currencyOf(region))}. Please check your basket and order again.');
            }
            (bySeller[p.vendorId] ??= []).add(FashionItem(
                productId: p.id,
                name: p.name,
                image: p.images.firstOrNull ?? '',
                size: v.size,
                colour: v.colour,
                price: price,
                qty: l.qty));
          }
          // Cash would go to the seller. TEHCS receives every payment first.
          if (c.payment.startsWith('Cash') &&
              bySeller.keys.any((v) => v.isNotEmpty)) {
            throw const FashionException(
                'Cash is not possible for these items. Please choose another way to pay.');
          }
          final ids = <String>[];
          for (final MapEntry(key: vendorId, value: items)
              in bySeller.entries) {
            final doc = _orders.doc();
            ids.add(doc.id);
            tx.set(
                doc,
                _newOrder(c, region, items,
                    vendorId: vendorId,
                    vendorName: fresh[items.first.productId]!.vendorName));
          }
          return ids;
        }));
  }

  Map<String, dynamic> _newOrder(
          FashionCheckout c, AppRegion region, List<FashionItem> items,
          {required String vendorId, required String vendorName}) =>
      {
        'ref': _random(6),
        'uid': uid,
        'customerName': c.name,
        'customerEmail': _email(),
        'phone': c.phone,
        'vendorId': vendorId,
        'vendorName': vendorName,
        'currency': currencyOf(region),
        'delivery': c.delivery,
        'address': c.delivery ? c.address : '',
        'payment': c.payment,
        'note': c.note,
        'items': [for (final i in items) i.toMap()],
        'itemsTotal': double.parse(items
            .fold(0.0, (a, i) => a + i.price * i.qty)
            .toStringAsFixed(2)),
        'paid': false,
        'status': 'placed',
        'history': [
          {'status': 'placed', 'at': Timestamp.now()}
        ],
        'createdAt': FieldValue.serverTimestamp(),
      };

  /// Saves an order from the Twitchempire Store, at today's prices.
  Future<FashionOrder> placeStoreOrder(
      List<StoreLine> lines, FashionCheckout c, AppRegion region) async {
    if (uid.isEmpty) {
      throw const FashionException('Please sign in to order.');
    }
    if (lines.length > 50) {
      throw const FashionException(
          'Please order at most 50 different products at a time.');
    }
    final List<StoreProduct> products;
    try {
      products = await _store.load();
    } on StoreException catch (e) {
      throw FashionException(e.message);
    }
    final fresh = {for (final p in products) p.id: p};
    final items = <FashionItem>[];
    for (final l in lines) {
      final p = fresh[l.product.id];
      final price = p?.priceIn(region);
      if (p == null || p.soldOut || price == null) {
        throw FashionException(
            '${l.product.name} is no longer for sale. Please remove it from your cart.');
      }
      if (p.maxQuantity < l.quantity) {
        throw FashionException(
            'Only ${p.maxQuantity} of ${p.name} left. Please change your cart.');
      }
      if (price != l.product.priceIn(region)) {
        throw FashionException(
            'The price of ${p.name} has changed to ${storeMoney(price, region)}. Please check your cart and order again.');
      }
      items.add(FashionItem(
          productId: p.id,
          name: p.unit.isEmpty ? p.name : '${p.name} (${p.unit})',
          image: p.imageUrl ?? '',
          price: price,
          qty: l.quantity));
    }
    final data =
        _newOrder(c, region, items, vendorId: '', vendorName: storeShop);
    return _try(() async {
      final doc = _orders.doc();
      // Without internet this would wait for ever, and the customer try again.
      // A batch cannot be used for that, a transaction fails by itself.
      await _db.runTransaction((tx) async => tx.set(doc, data));
      return FashionOrder.fromMap(doc.id, data);
    });
  }

  // ── Orders ──

  static List<FashionOrder> _orderList(QuerySnapshot<Map<String, dynamic>> s) =>
      [for (final d in s.docs) FashionOrder.fromMap(d.id, d.data())]..sort(
          (a, b) => (b.createdAt ?? DateTime.now())
              .compareTo(a.createdAt ?? DateTime.now()));

  Stream<List<FashionOrder>> myOrders() =>
      _orders.where('uid', isEqualTo: uid).snapshots().map(_orderList);

  /// Orders to prepare: the seller's own, or the newest of all for the admin.
  Stream<List<FashionOrder>> ordersToManage({required bool admin}) => (admin
          ? _orders.orderBy('createdAt', descending: true).limit(300)
          : _orders.where('vendorId', isEqualTo: uid))
      .snapshots()
      .map(_orderList);

  /// How many orders wait for TEHCS or a seller to confirm.
  Stream<int> newOrders() => _orders
      .where('status', isEqualTo: 'placed')
      .snapshots()
      .map((s) => s.size);

  Stream<FashionOrder?> order(String id) => _orders
      .doc(id)
      .snapshots()
      .map((d) => d.exists ? FashionOrder.fromMap(d.id, d.data()!) : null);

  /// The order as it is now, read once.
  Future<FashionOrder?> orderNow(String id) => _try(() async {
        final d = await _orders.doc(id).get().timeout(_patience);
        return d.exists ? FashionOrder.fromMap(d.id, d.data()!) : null;
      });
  static const _patience = Duration(seconds: 10);

  /// Moves an order on, or cancels it. Confirming takes the items out of
  /// stock; cancelling after that puts them back.
  Future<void> setStatus(FashionOrder order, String status,
          {double? deliveryFee, double? agreedPrice, String? payInfo}) =>
      _try(() => _db.runTransaction((tx) async {
            final ref = _orders.doc(order.id);
            final snap = await tx.get(ref);
            if (!snap.exists) {
              throw const FashionException('This order no longer exists.');
            }
            final now = FashionOrder.fromMap(order.id, snap.data()!);
            if (now.status != order.status) {
              throw const FashionException(
                  'This order has just changed. Please look at it again.');
            }
            if (status != now.next && !(status == 'cancelled' && now.open)) {
              throw const FashionException('This step is not possible now.');
            }
            if (now.fromSeller &&
                !now.paid &&
                status != 'confirmed' &&
                status != 'cancelled') {
              throw const FashionException(
                  'Please wait: TEHCS has not received the payment for this order yet.');
            }
            final take = status == 'confirmed';
            // The store counts its own stock.
            if (!now.fromStore &&
                (take || (status == 'cancelled' && now.stockTaken))) {
              await _moveStock(tx, now, take: take);
            }
            tx.update(ref, {
              'status': status,
              'history': FieldValue.arrayUnion([
                {'status': status, 'at': Timestamp.now()}
              ]),
              'updatedAt': FieldValue.serverTimestamp(),
              if (deliveryFee != null) 'deliveryFee': deliveryFee,
              if (agreedPrice != null) 'agreedPrice': agreedPrice,
              if (payInfo != null) 'payInfo': payInfo,
            });
          }));

  Future<void> _moveStock(Transaction tx, FashionOrder o,
      {required bool take}) async {
    final changed = <String, List<FashionVariant>>{};
    for (final id in {for (final i in o.items) i.productId}) {
      final snap = await tx.get(_products.doc(id));
      if (snap.exists) {
        final p = FashionProduct.fromMap(id, snap.data()!);
        if (p.vendorId == o.vendorId) changed[id] = [...p.variants];
      }
    }
    for (final item in o.items) {
      final variants = changed[item.productId];
      final at =
          variants?.indexWhere((v) => v.matches(item.size, item.colour)) ?? -1;
      final name = [item.name, item.details].where((x) => x != '').join(', ');
      if (at < 0) {
        if (!take) continue; // nothing left to give the stock back to
        throw FashionException(
            '$name is no longer in the shop. Cancel this order, or add the item again first.');
      }
      final v = variants![at];
      if (v.qty == null) continue; // made to order
      final left = take ? v.qty! - item.qty : v.qty! + item.qty;
      if (left < 0) {
        throw FashionException('Not enough stock: ${v.qty} left of $name.');
      }
      variants[at] = FashionVariant(size: v.size, colour: v.colour, qty: left);
    }
    changed.forEach((id, variants) => tx.update(_products.doc(id), {
          'variants': [for (final v in variants) v.toMap()]
        }));
  }

  /// What a seller should check before confirming: an order holds the prices
  /// the customer's phone sent, so compare them with the shop.
  Future<List<String>> priceWarnings(FashionOrder o) => _try(() async {
        final out = <String>[];
        Map<String, StoreProduct>? store;
        if (o.fromStore) {
          try {
            store = {for (final p in await _store.load()) p.id: p};
          } on StoreException {
            return ['The store prices could not be checked just now.'];
          }
        }
        for (final i in o.items) {
          if (store != null) {
            final p = store[i.productId];
            final price = p?.priceIn(
                o.currency == 'GBP' ? AppRegion.uk : AppRegion.ghana);
            if (p == null) {
              out.add('${i.name} is no longer in the store.');
            } else if (price == null ||
                // The rate may have changed a little since the order.
                (price - i.price).abs() >
                    (o.currency == 'GBP' && p.converted ? price * .03 : 0) +
                        .006) {
              out.add(
                  '${i.name} is ${fashionMoney(i.price, o.currency)} in this order, but ${price == null ? 'has no price' : 'costs ${fashionMoney(price, o.currency)}'} in the store.');
            }
            if (p != null && p.maxQuantity < i.qty) {
              out.add('Only ${p.maxQuantity} left of ${i.name}.');
            }
            continue;
          }
          final snap = await _products.doc(i.productId).get();
          if (!snap.exists) {
            out.add('${i.name} is no longer in the shop.');
            continue;
          }
          final p = FashionProduct.fromMap(snap.id, snap.data()!);
          final price = o.currency == 'GBP' ? p.priceGbp : p.priceGhs;
          if (p.vendorId != o.vendorId) {
            out.add('${i.name} belongs to another seller.');
          } else if (price == null || (price - i.price).abs() > .001) {
            out.add(
                '${i.name} is ${fashionMoney(i.price, o.currency)} in this order, but ${price == null ? 'has no price' : 'costs ${fashionMoney(price, o.currency)}'} in the shop.');
          }
        }
        final sum = o.items.fold(0.0, (a, i) => a + i.price * i.qty);
        if ((sum - o.itemsTotal).abs() > .01) {
          out.add(
              'The items add up to ${fashionMoney(sum, o.currency)}, not ${fashionMoney(o.itemsTotal, o.currency)}.');
        }
        return out;
      });

  /// The price, delivery cost and way to pay agreed by phone or in person.
  Future<void> saveAgreement(FashionOrder o,
          {double? deliveryFee, double? agreedPrice, String? payInfo}) =>
      _try(() => _orders.doc(o.id).update({
            if (deliveryFee != null) 'deliveryFee': deliveryFee,
            if (agreedPrice != null) 'agreedPrice': agreedPrice,
            if (payInfo != null) 'payInfo': payInfo,
            'updatedAt': FieldValue.serverTimestamp(),
          }));

  /// The admin says the money came in by hand (cash, transfer, MoMo), or takes
  /// that back. It is also kept as a payment, for the Payments page.
  Future<void> setPaid(FashionOrder o, bool paid) =>
      _try(() => _db.runTransaction((tx) async {
            final ref = _orders.doc(o.id);
            final snap = await tx.get(ref);
            if (!snap.exists) {
              throw const FashionException('This order no longer exists.');
            }
            final now = FashionOrder.fromMap(o.id, snap.data()!);
            if (now.paid == paid) return;
            if (!paid && now.pay.byCard && now.pay.paid) {
              throw const FashionException(
                  'This was paid online. To give it back, open Payments on the management site.');
            }
            final time = FieldValue.serverTimestamp();
            if (!paid) {
              if (now.pay.by == 'manual') {
                tx.update(_db.collection('payments').doc(now.pay.id),
                    {'status': 'void', 'updatedAt': time});
              }
              tx.update(ref, {
                'paid': false,
                'payState': FieldValue.delete(),
                'updatedAt': time
              });
              return;
            }
            final payment = _db.collection('payments').doc();
            final amount = (now.total * 100).round();
            final short = {
              'status': 'paid',
              'amount': amount,
              'currency': now.currency,
              'refunded': 0,
              'test': false,
            };
            tx.set(payment, {
              ...short,
              'provider': 'manual',
              'method': now.payment,
              'ref': _random(8),
              'kind': 'fashion',
              'recordId': o.id,
              'uid': now.uid,
              'customer': now.customerName,
              'email': now.customerEmail,
              'what': now.what,
              'category': now.category,
              'parts': const [],
              'createdAt': time,
              'paidAt': time,
            });
            tx.update(ref, {
              'paid': true,
              'payState': {...short, 'id': payment.id, 'by': 'manual'},
              'updatedAt': time,
            });
          }));

  /// Payments kept in the same database as the orders.
  late final payments = _givenPay ?? PaymentService(db: _givenDb, uid: _uid);

  Future<void> setSellerPaid(FashionOrder o, bool paid) => _try(() => _orders
      .doc(o.id)
      .update({'sellerPaid': paid, 'updatedAt': FieldValue.serverTimestamp()}));

  // All money comes to TEHCS first. How customers pay TEHCS, for example 'GHS MTN MoMo': 'number and name'.
  DocumentReference<Map<String, dynamic>> get _payDetails =>
      _db.collection('fashion_settings').doc('payments');
  static String payDetailsKey(String currency, String payment) =>
      '$currency $payment';
  static Map<String, String> _details(
          DocumentSnapshot<Map<String, dynamic>> d) =>
      {
        for (final e in (d.data() ?? const {}).entries)
          if (_text(e.value).isNotEmpty) e.key: _text(e.value)
      };
  Stream<Map<String, String>> payDetails() =>
      _payDetails.snapshots().map(_details);
  Future<Map<String, String>> payDetailsNow() =>
      _try(() async => _details(await _payDetails.get()));
  Future<void> savePayDetails(Map<String, String> details) =>
      _try(() => _payDetails.set(details));

  // ── Managing products ──

  /// The seller's own products, or everyone's for the admin.
  Stream<List<FashionProduct>> productsToManage({required bool admin}) =>
      (admin ? _products : _products.where('vendorId', isEqualTo: uid))
          .snapshots()
          .map(_sorted);

  /// Saves a product with [newPhotos] added after the photos kept in it.
  /// [removed] photos are deleted once the product is saved.
  Future<void> saveProduct(FashionProduct p,
          {List<Uint8List> newPhotos = const [],
          List<String> removed = const []}) =>
      _try(() async {
        final added = <String>[];
        try {
          for (final bytes in newPhotos) {
            added.add(await _upload(
                'fashion/$uid/${DateTime.now().millisecondsSinceEpoch}_${_random(6)}.jpg',
                bytes));
          }
          final data = {
            ...p.toMap(),
            'images': [...p.images, ...added]
          };
          p.id.isEmpty
              ? await _products
                  .add({...data, 'createdAt': FieldValue.serverTimestamp()})
              : await _products.doc(p.id).update(data);
        } catch (_) {
          await _forget(added);
          rethrow;
        }
        await _forget(removed);
      }, limit: const Duration(minutes: 3));

  Future<void> setActive(FashionProduct p, bool active) =>
      _try(() => _products.doc(p.id).update({'active': active}));

  Future<void> deleteProduct(FashionProduct p) => _try(() async {
        await _products.doc(p.id).delete();
        await _forget(p.images);
      });

  /// A photo that can't be deleted must not undo the real change.
  Future<void> _forget(List<String> urls) async {
    for (final u in urls) {
      try {
        await _deletePhoto(u);
      } catch (e) {
        debugPrint('Fashion photo not deleted: $e');
      }
    }
  }

  // ── Sellers ──

  Stream<FashionVendor?> myShop() => _vendors
      .doc(uid)
      .snapshots()
      .map((d) => d.exists ? FashionVendor.fromMap(d.id, d.data()!) : null);

  Stream<List<FashionVendor>> sellers() => _vendors.snapshots().map((s) => [
        for (final d in s.docs) FashionVendor.fromMap(d.id, d.data())
      ]..sort((a, b) =>
          a.shopName.toLowerCase().compareTo(b.shopName.toLowerCase())));

  Future<void> register(
          {required String shopName,
          required String phone,
          required String about}) =>
      _try(() => _vendors.doc(uid).set({
            'shopName': shopName,
            'phone': phone,
            'about': about,
            'email': _email(),
            'status': 'pending',
            'createdAt': FieldValue.serverTimestamp(),
          }));

  /// Suspending a seller also takes their products out of the shop.
  Future<void> setSellerStatus(FashionVendor v, String status) =>
      _try(() async {
        await _vendors.doc(v.id).update({'status': status});
        if (status != 'suspended') return;
        final theirs = await _products.where('vendorId', isEqualTo: v.id).get();
        for (final d in theirs.docs) {
          if (d.data()['active'] == true) {
            await d.reference.update({'active': false});
          }
        }
      });

  /// Removes a seller's shop when they delete their account. Orders stay, as
  /// the customers' and the business's record of the sale.
  Future<void> deleteShop(String uid) async {
    final theirs = await _products.where('vendorId', isEqualTo: uid).get();
    for (final d in theirs.docs) {
      await deleteProduct(FashionProduct.fromMap(d.id, d.data()));
    }
    await _vendors.doc(uid).delete();
  }
}

/// The WhatsApp message with a new order, like the one of the store.
String fashionOrderMessage(List<FashionOrder> orders) {
  final o = orders.first;
  return [
    'New order ${orders.map((o) => o.ref).join(', ')} for TEHCS Fashion & Style',
    '',
    for (final order in orders)
      for (final i in order.items)
        '• ${[i.name, if (i.details.isNotEmpty) '(${i.details})'].join(' ')}'
            ' x ${i.qty} = ${fashionMoney(i.price * i.qty, order.currency)}',
    '',
    'Total: ${fashionMoney(orders.fold(0.0, (a, o) => a + o.itemsTotal), o.currency)}',
    'Payment: ${o.payment}',
    '',
    'Name: ${o.customerName}',
    'Phone: ${o.phone}',
    o.delivery ? 'Deliver to: ${o.address}' : 'The customer will collect it',
    if (o.note.isNotEmpty) 'Note: ${o.note}',
  ].join('\n');
}

/// What staff call or text to the customer once everything is agreed.
String fashionAgreedMessage(FashionOrder o, {String howToPay = ''}) => [
      'Hello ${o.customerName}, this is TEHCS about your order ${o.ref}.',
      'Items: ${fashionMoney(o.itemsPrice, o.currency)}',
      if (o.delivery)
        'Delivery: ${o.deliveryFee == 0 ? 'free' : fashionMoney(o.deliveryFee ?? 0, o.currency)}',
      'Total: ${fashionMoney(o.total, o.currency)}',
      if (o.paid && o.pay.paid) 'Paid: ${o.pay.money}. Thank you.',
      if (o.stillToPay != null) 'Still to pay: ${o.stillToPay}',
      if (howToPay.isNotEmpty) 'How to pay: $howToPay',
      'Thank you.',
    ].join('\n');

/// The customer's basket, kept on this phone.
class FashionBasket extends ChangeNotifier {
  static const _prefKey = 'fashion_basket';
  static final instance = FashionBasket();

  final List<({String id, String size, String colour, int qty})> _items = [];
  bool _loaded = false;

  int get count => _items.fold(0, (a, i) => a + i.qty);

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_prefKey);
      if (saved == null) return;
      for (final m in _maps(jsonDecode(saved))) {
        final item = (
          id: _text(m['id']),
          size: _text(m['size']),
          colour: _text(m['colour']),
          qty: m['qty'] as int
        );
        // Something added while this was loading is newer.
        if (!_items.any((i) =>
            i.id == item.id &&
            i.size == item.size &&
            i.colour == item.colour)) {
          _items.add(item);
        }
      }
      notifyListeners();
    } catch (_) {}
  }

  int quantityOf(FashionProduct p, FashionVariant v) {
    for (final i in _items) {
      if (i.id == p.id && v.matches(i.size, i.colour)) return i.qty;
    }
    return 0;
  }

  void set(FashionProduct p, FashionVariant v, int qty) {
    final at =
        _items.indexWhere((i) => i.id == p.id && v.matches(i.size, i.colour));
    final item =
        (id: p.id, size: v.size, colour: v.colour, qty: min(qty, v.max));
    if (item.qty <= 0) {
      if (at >= 0) _items.removeAt(at);
    } else if (at >= 0) {
      _items[at] = item;
    } else {
      _items.add(item);
    }
    _changed();
  }

  /// The basket with full product details. Items that left the shop are out.
  List<FashionLine> lines(List<FashionProduct> products) {
    final byId = {for (final p in products) p.id: p};
    return [
      for (final i in _items)
        if (byId[i.id]?.variant(i.size, i.colour) case final v?)
          (product: byId[i.id]!, variant: v, qty: i.qty)
    ];
  }

  /// Drops items that are no longer sold. Returns how many went.
  int tidy(List<FashionProduct> products) {
    final kept = lines(products);
    final before = _items.length;
    _items.removeWhere((i) => !kept.any(
        (l) => l.product.id == i.id && l.variant.matches(i.size, i.colour)));
    if (_items.length != before) _changed();
    return before - _items.length;
  }

  void remove(Iterable<FashionLine> ordered) {
    for (final l in ordered.toList()) {
      _items.removeWhere(
          (i) => i.id == l.product.id && l.variant.matches(i.size, i.colour));
    }
    _changed();
  }

  void _changed() {
    notifyListeners();
    // Written out only once storage is ready, so the latest change always wins.
    SharedPreferences.getInstance()
        .then((p) => p.setString(_prefKey, _saved))
        .ignore();
  }

  String get _saved => jsonEncode([
        for (final i in _items)
          {'id': i.id, 'size': i.size, 'colour': i.colour, 'qty': i.qty}
      ]);
}
