import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';

String _text(Object? v) => (v ?? '').toString();
DateTime? _date(Object? v) => v is Timestamp ? v.toDate() : null;

/// An amount in pence or pesewas, so nothing is lost by rounding.
class Money {
  final int amount;
  final String currency;
  const Money(this.amount, this.currency);

  static final _price = RegExp(
      r'^(£|GBP|GH[₵¢CS])?\s*(\d{1,3}(?:,\d{3})+|\d{1,7})(?:\.(\d{1,2}))?\s*(£|GBP|GH[₵¢CS])?$',
      caseSensitive: false);

  /// '£1,200.50' or 'GH₵ 80'. Null for anything that is not one clear amount.
  /// Same rule as parsePrice in functions/payments.js, which has the last word.
  static Money? parse(String text) {
    final m = _price.firstMatch(text.trim());
    if (m == null || (m[1] == null) == (m[4] == null)) return null;
    final amount = int.parse(m[2]!.replaceAll(',', '')) * 100 +
        int.parse((m[3] ?? '').padRight(2, '0'));
    if (amount == 0) return null;
    return Money(amount,
        (m[1] ?? m[4])!.toUpperCase().startsWith('GH') ? 'GHS' : 'GBP');
  }

  @override
  String toString() =>
      '${currency == 'GBP' ? '£' : 'GH₵ '}${(amount / 100).toStringAsFixed(2)}';
}

/// The choice at checkout for paying at once, on the payment company's page. Which ways
/// to pay that page offers is switched on and off in Stripe, not here. The same
/// words are in functions/payments.js and manage/payments.js.
const payOnline = 'Pay online (card and more)';
const payOnlineHow = 'Open this order in the TEHCS app and tap Pay now.';

/// At a checkout, and on an order that still has to be paid.
const deliveryByPhone =
    'You pay for the items now. Our delivery person then calls you to agree the delivery price, which you pay separately.';
const payOnlinePaid =
    'Your items are paid, thank you. You can pay the delivery cost by bank transfer or when the order arrives.';

/// The short note about its payment that a booking or an order carries.
/// Only the server and the admin can write it.
class PayState {
  final String id, by, status, currency;
  final int amount, refunded;
  final bool test;
  const PayState(
      {this.id = '',
      this.by = '',
      this.status = '',
      this.currency = 'GBP',
      this.amount = 0,
      this.refunded = 0,
      this.test = false});

  /// TEHCS has (some of) the money.
  bool get paid => status == 'paid' || status == 'part_refunded';
  bool get givenBack => status == 'refunded';
  /// The customer is done, but this way to pay takes some days.
  bool get onItsWay => status == 'processing';
  bool get byCard => by == 'stripe';
  Money get money => Money(amount, currency);

  static PayState of(Object? v) => v is! Map
      ? const PayState()
      : PayState(
          id: _text(v['id']),
          by: _text(v['by']),
          status: _text(v['status']),
          currency: _text(v['currency']),
          amount: (v['amount'] as num?)?.toInt() ?? 0,
          refunded: (v['refunded'] as num?)?.toInt() ?? 0,
          test: v['test'] == true);
}

/// One payment, also the receipt.
class Payment {
  final String id, ref, what, category, customer, method, status, currency;
  final int amount, refunded;
  final bool test, duplicate, disputed;
  final List<({String name, int amount})> parts;
  final DateTime? createdAt, paidAt;
  Payment.fromMap(this.id, Map<String, dynamic> d)
      : ref = _text(d['ref']),
        what = _text(d['what']),
        category = _text(d['category']),
        customer = _text(d['customer']),
        method = _text(d['method']),
        status = _text(d['status']),
        currency = _text(d['currency']),
        amount = (d['amount'] as num?)?.toInt() ?? 0,
        refunded = (d['refunded'] as num?)?.toInt() ?? 0,
        test = d['test'] == true,
        duplicate = d['duplicate'] == true,
        disputed = d['disputed'] == true,
        parts = [
          for (final p in d['parts'] is List ? d['parts'] as List : const [])
            if (p is Map)
              (name: _text(p['name']), amount: (p['amount'] as num?)?.toInt() ?? 0)
        ],
        createdAt = _date(d['createdAt']),
        paidAt = _date(d['paidAt']);

  Money get money => Money(amount, currency);
  Money get kept => Money(amount - refunded, currency);

  /// Money was received at some time. The rest are tries that did not finish.
  bool get real =>
      status == 'paid' || status == 'part_refunded' || status == 'refunded';
  String get statusName => switch (status) {
        'paid' => 'Paid',
        'part_refunded' => 'Partly given back',
        'refunded' => 'Given back',
        'pending' => 'Waiting',
        'processing' => 'On its way',
        'void' => 'Entered by mistake',
        _ => 'Not paid',
      };
}

class PaymentException implements Exception {
  final String message;
  const PaymentException(this.message);
  @override
  String toString() => message;
}

/// Customers pay on the payment company's own page; card details never pass
/// through the app. The server decides the amount and whether it was paid.
class PaymentService {
  PaymentService(
      {FirebaseFirestore? db,
      String Function()? uid,
      Future<Map> Function(String name, Map<String, dynamic> data)? call,
      Future<bool> Function(Uri url)? open})
      : _givenDb = db,
        _uid = uid ?? (() => FirebaseAuth.instance.currentUser?.uid ?? ''),
        _call = call ?? _callServer,
        _open = open ?? _openPage;
  static final instance = PaymentService();

  final FirebaseFirestore? _givenDb;
  final String Function() _uid;
  final Future<Map> Function(String, Map<String, dynamic>) _call;
  final Future<bool> Function(Uri) _open;
  FirebaseFirestore get _db => _givenDb ?? FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> get _payments =>
      _db.collection('payments');

  static Future<Map> _callServer(String name, Map<String, dynamic> data) async =>
      (await FirebaseFunctions.instance
              .httpsCallable(name,
                  options: HttpsCallableOptions(
                      timeout: const Duration(seconds: 30)))
              .call<Map>(data))
          .data;

  static Future<bool> _openPage(Uri url) async =>
      await launchUrl(url, mode: LaunchMode.inAppBrowserView) ||
      await launchUrl(url, mode: LaunchMode.externalApplication);

  /// Whether TEHCS has switched on paying in the app for this currency.
  Stream<bool> open(String currency) => _db
      .collection('payment_settings')
      .doc('main')
      .snapshots()
      .map((d) => d.data()?[currency] == true);

  /// Opens the payment page. Returns the payment to [check] afterwards, or
  /// null when it turns out to be paid already.
  Future<String?> pay(String kind, String id) => _try(() async {
        final r = await _call('startPayment', {'kind': kind, 'id': id});
        if (r['paid'] == true) return null;
        final url = Uri.tryParse(_text(r['url']));
        if (url == null || !url.isScheme('https') || !await _open(url)) {
          throw const PaymentException(
              'The payment page could not be opened. Please try again.');
        }
        return _text(r['paymentId']);
      });

  /// Asks the server whether the payment went through.
  Future<String> check(String paymentId) => _try(() async =>
      _text((await _call('checkPayment', {'paymentId': paymentId}))['status']));

  Future<T> _try<T>(Future<T> Function() work) async {
    try {
      return await work();
    } on PaymentException {
      rethrow;
    } on FirebaseFunctionsException catch (e) {
      // These carry a sentence written for the customer.
      final ours = const {'failed-precondition', 'not-found', 'aborted'};
      final message = e.message ?? '';
      throw PaymentException(ours.contains(e.code) && message.contains(' ')
          ? message
          : 'Paying did not work just now. Nothing was taken by this try. Please try again or call TEHCS.');
    } catch (_) {
      throw const PaymentException(
          'Paying did not work just now. Check your internet and try again.');
    }
  }

  static List<Payment> _list(QuerySnapshot<Map<String, dynamic>> s) =>
      [for (final d in s.docs) Payment.fromMap(d.id, d.data())]..sort((a, b) =>
          (b.createdAt ?? DateTime.now())
              .compareTo(a.createdAt ?? DateTime.now()));

  Stream<List<Payment>> mine() => _payments
      .where('uid', isEqualTo: _uid())
      .snapshots()
      .map((s) => [for (final p in _list(s)) if (p.real) p]);

  /// For the admin.
  Stream<List<Payment>> all() => _payments
      .orderBy('createdAt', descending: true)
      .limit(300)
      .snapshots()
      .map(_list);

  Stream<Payment?> one(String id) => _payments
      .doc(id)
      .snapshots()
      .map((d) => d.exists ? Payment.fromMap(d.id, d.data()!) : null);
}
