import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import 'place_search.dart';
import 'stay_booking.dart';
import 'stay_money.dart';

// TEHCS Stays: places to stay, their owners and the cities. The management
// site (manage/stays.js) uses the same data: keep the two in step.

const stayTypes = [
  'Apartment', 'Serviced apartment', 'Studio', 'House', 'Villa', //
  'Guest house', 'Hotel room', 'Private room',
];

const stayFacilities = [
  'Wi-Fi', 'Air conditioning', 'Heating', 'Kitchen', 'Hot water', //
  'Washing machine', 'TV', 'Workspace', 'Parking', 'Security',
  'Backup power', 'Water storage', 'Lift', 'Balcony', 'Garden',
  'Swimming pool', 'Gym', 'Cot', 'Step-free access', 'Smoke alarm',
];

/// The kinds of stay an owner can offer, and the price each one needs.
const stayLengths = {
  'short': (name: 'Short stays', hint: 'By the night, up to 27 nights', price: 'nightly'),
  'weekly': (name: 'Weekly stays', hint: '7 to 27 nights', price: 'weekly'),
  'extended': (
    name: 'Extended stays',
    hint: '14 nights or more, at the weekly price',
    price: 'weekly'
  ),
  'monthly': (
    name: 'Monthly furnished rentals',
    hint: '30 nights or more',
    price: 'monthly'
  ),
};

const stayMaxPhotos = 12;

class StayException implements Exception {
  final String message;
  const StayException(this.message);
  @override
  String toString() => message;
}

String stayMoney(num n, String currency) {
  final parts = n.toStringAsFixed(n == n.roundToDouble() ? 0 : 2).split('.');
  final whole = parts.first
      .replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');
  final text = [whole, ...parts.skip(1)].join('.');
  return switch (currency) {
    'GHS' => 'GH₵ $text',
    'GBP' => '£$text',
    _ => '$currency $text',
  };
}

String _text(Object? v) => v is String ? v : '';
double? _num(Object? v) => v is num && v.isFinite ? v.toDouble() : null;
int _int(Object? v, int or) => v is num && v.isFinite ? v.toInt() : or;
List<String> _list(Object? v) =>
    v is List ? [...v.whereType<String>()] : const [];

/// What the admin sets for the whole of TEHCS Stays. Everything is off until
/// the admin switches it on.
class StaySettings {
  /// Customers can see the places.
  final bool open;

  /// Owners can register and add places.
  final bool ownersOpen;

  /// Monthly rentals are offered.
  final bool monthly;
  final double commissionShort, commissionMonthly;
  final int fullRefundDays, halfRefundDays;
  const StaySettings({
    this.open = false,
    this.ownersOpen = false,
    this.monthly = false,
    this.commissionShort = 12,
    this.commissionMonthly = 8,
    this.fullRefundDays = 7,
    this.halfRefundDays = 2,
  });

  factory StaySettings.fromMap(Map<String, dynamic>? m) => StaySettings(
        open: m?['open'] == true,
        ownersOpen: m?['ownersOpen'] == true,
        monthly: m?['monthly'] == true,
        commissionShort: _num(m?['commissionShort']) ?? 12,
        commissionMonthly: _num(m?['commissionMonthly']) ?? 8,
        fullRefundDays: _int(m?['fullRefundDays'], 7),
        halfRefundDays: _int(m?['halfRefundDays'], 2),
      );

  static String _days(int n) => n == 1 ? '1 day' : '$n days';
  static String _percent(double n) =>
      '${n == n.roundToDouble() ? n.round() : n}%';

  String get cancellation => [
        'Cancel at least ${_days(fullRefundDays)} before check-in and you get all your money back.',
        if (halfRefundDays < fullRefundDays)
          'Cancel at least ${_days(halfRefundDays)} before and you get half back.',
        'After that, there is no refund.',
      ].join(' ');

  String get commission => [
        'TEHCS keeps ${_percent(commissionShort)} of each completed stay',
        if (monthly)
          ' and ${_percent(commissionMonthly)} of the first month’s rent for monthly rentals',
        '. You get the rest.',
      ].join();
}

class StayCity {
  final String id, name, region, country, currency;
  const StayCity(
      {required this.id,
      required this.name,
      required this.region,
      required this.country,
      required this.currency});

  factory StayCity.fromMap(String id, Map<String, dynamic> m) => StayCity(
      id: id,
      name: _text(m['name']),
      region: _text(m['region']),
      country: _text(m['country']),
      currency: _text(m['currency']));
}

class StayOwner {
  final String id, name, kind, phone, email, based, about, status;
  const StayOwner(
      {required this.id,
      required this.name,
      this.kind = '',
      this.phone = '',
      this.email = '',
      this.based = '',
      this.about = '',
      this.status = 'pending'});

  factory StayOwner.fromMap(String id, Map<String, dynamic> m) => StayOwner(
      id: id,
      name: _text(m['name']),
      kind: _text(m['kind']),
      phone: _text(m['phone']),
      email: _text(m['email']),
      based: _text(m['based']),
      about: _text(m['about']),
      status: _text(m['status']));
}

class StayProperty {
  final String id, ownerId, ownerName;
  final String title, type, description, houseRules;
  final String cityId, city, region, country, currency, area;

  /// Rounded to about a kilometre: the exact address is kept apart, in
  /// `stay_private`, and only the owner and TEHCS can open it.
  final double? lat, lng;
  final List<String> lengths, facilities, images;
  final double? nightly, weekly, monthly;
  final int minNights, guests, bedrooms, beds, bathrooms;
  final String checkIn, checkOut;

  /// pending, approved, rejected or suspended. Only TEHCS approves.
  final String status;

  /// Why TEHCS said no, or paused it.
  final String reason;

  /// The owner's own switch.
  final bool active;
  final DateTime? createdAt;

  /// The average of the reviews, kept by the server. Null without any.
  final double? rating;
  final int reviews;
  const StayProperty({
    this.id = '',
    this.ownerId = '',
    this.ownerName = '',
    required this.title,
    required this.type,
    this.description = '',
    this.houseRules = '',
    this.cityId = '',
    this.city = '',
    this.region = '',
    this.country = '',
    this.currency = 'GHS',
    this.area = '',
    this.lat,
    this.lng,
    this.lengths = const ['short'],
    this.facilities = const [],
    this.images = const [],
    this.nightly,
    this.weekly,
    this.monthly,
    this.minNights = 1,
    this.guests = 1,
    this.bedrooms = 1,
    this.beds = 1,
    this.bathrooms = 1,
    this.checkIn = '14:00',
    this.checkOut = '11:00',
    this.status = 'pending',
    this.reason = '',
    this.active = true,
    this.createdAt,
    this.rating,
    this.reviews = 0,
  });

  factory StayProperty.fromMap(String id, Map<String, dynamic> m) =>
      StayProperty(
        id: id,
        ownerId: _text(m['ownerId']),
        ownerName: _text(m['ownerName']),
        title: _text(m['title']),
        type: _text(m['type']),
        description: _text(m['description']),
        houseRules: _text(m['houseRules']),
        cityId: _text(m['cityId']),
        city: _text(m['city']),
        region: _text(m['region']),
        country: _text(m['country']),
        currency: _text(m['currency']),
        area: _text(m['area']),
        lat: _num(m['lat']),
        lng: _num(m['lng']),
        lengths: _list(m['lengths']),
        facilities: _list(m['facilities']),
        images: _list(m['images']),
        nightly: _num(m['nightly']),
        weekly: _num(m['weekly']),
        monthly: _num(m['monthly']),
        minNights: _int(m['minNights'], 1),
        guests: _int(m['guests'], 1),
        bedrooms: _int(m['bedrooms'], 0),
        beds: _int(m['beds'], 1),
        bathrooms: _int(m['bathrooms'], 1),
        checkIn: _text(m['checkIn']),
        checkOut: _text(m['checkOut']),
        status: _text(m['status']),
        reason: _text(m['reason']),
        active: m['active'] != false,
        createdAt: (m['createdAt'] as Timestamp?)?.toDate(),
        rating: _num(m['rating']),
        reviews: _int(m['reviews'], 0),
      );

  /// What the owner fills in. Who owns it and whether it is approved are
  /// added when it is saved.
  Map<String, dynamic> toMap() => {
        'title': title,
        'type': type,
        'description': description,
        'houseRules': houseRules,
        'cityId': cityId,
        'city': city,
        'region': region,
        'country': country,
        'currency': currency,
        'area': area,
        'lat': lat,
        'lng': lng,
        'lengths': lengths,
        'facilities': facilities,
        'images': images,
        'nightly': nightly,
        'weekly': weekly,
        'monthly': monthly,
        'minNights': minNights,
        'guests': guests,
        'bedrooms': bedrooms,
        'beds': beds,
        'bathrooms': bathrooms,
        'checkIn': checkIn,
        'checkOut': checkOut,
      };

  double? _priceOf(String length) => switch (stayLengths[length]?.price) {
        'nightly' => nightly,
        'weekly' => weekly,
        'monthly' => monthly,
        _ => null,
      };

  /// The stays customers can choose now: monthly ones only while TEHCS
  /// offers them.
  List<String> offered(StaySettings s) => [
        for (final l in stayLengths.keys)
          if (lengths.contains(l) &&
              _priceOf(l) != null &&
              (l != 'monthly' || s.monthly))
            l
      ];

  /// For example [("GH₵ 450", "night"), ("GH₵ 2,800", "week")].
  List<(String, String)> prices(StaySettings s) {
    final kinds = {for (final l in offered(s)) stayLengths[l]!.price};
    return [
      if (kinds.contains('nightly')) (stayMoney(nightly!, currency), 'night'),
      if (kinds.contains('weekly')) (stayMoney(weekly!, currency), 'week'),
      if (kinds.contains('monthly')) (stayMoney(monthly!, currency), 'month'),
    ];
  }

  static String _count(int n, String one) => '$n $one${n == 1 ? '' : 's'}';

  String get rooms => [
        _count(guests, 'guest'),
        bedrooms == 0 ? 'Studio' : _count(bedrooms, 'bedroom'),
        _count(beds, 'bed'),
        _count(bathrooms, 'bathroom'),
      ].join(' · ');

  String get where => [area, city].where((s) => s.isNotEmpty).join(', ');
}

/// The exact address of a place, which customers can't open.
typedef StayAddress = ({String detail, PickedPlace place});

class StayService {
  StayService(
      {FirebaseFirestore? db,
      String Function()? uid,
      String Function()? email,
      Future<String> Function(String path, Uint8List bytes)? upload,
      Future<void> Function(String url)? deletePhoto})
      : _givenDb = db,
        _uid = uid ?? (() => FirebaseAuth.instance.currentUser?.uid ?? ''),
        _email =
            email ?? (() => FirebaseAuth.instance.currentUser?.email ?? ''),
        _upload = upload ?? _uploadPhoto,
        _deletePhoto = deletePhoto ?? _removePhoto;

  static final instance = StayService();

  final FirebaseFirestore? _givenDb;
  final String Function() _uid, _email;
  final Future<String> Function(String, Uint8List) _upload;
  final Future<void> Function(String) _deletePhoto;

  FirebaseFirestore get _db => _givenDb ?? FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> get _properties =>
      _db.collection('stay_properties');
  CollectionReference<Map<String, dynamic>> get _private =>
      _db.collection('stay_private');
  CollectionReference<Map<String, dynamic>> get _calendars =>
      _db.collection('stay_calendar');
  CollectionReference<Map<String, dynamic>> get _bookings =>
      _db.collection('stay_bookings');
  CollectionReference<Map<String, dynamic>> get _payouts =>
      _db.collection('stay_payouts');
  CollectionReference<Map<String, dynamic>> get _payTo =>
      _db.collection('stay_pay_to');
  CollectionReference<Map<String, dynamic>> get _complaints =>
      _db.collection('stay_complaints');
  CollectionReference<Map<String, dynamic>> get _reviews =>
      _db.collection('stay_reviews');
  CollectionReference<Map<String, dynamic>> get _owners =>
      _db.collection('stay_owners');
  String get uid => _uid();

  static Future<String> _uploadPhoto(String path, Uint8List bytes) async {
    final ref = FirebaseStorage.instance.ref(path);
    await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    return ref.getDownloadURL();
  }

  static Future<void> _removePhoto(String url) =>
      FirebaseStorage.instance.refFromURL(url).delete();

  /// Runs [work] and turns technical problems into a clear message.
  Future<T> _try<T>(Future<T> Function() work,
      {Duration limit = const Duration(seconds: 30)}) async {
    try {
      return await work().timeout(limit);
    } on StayException {
      rethrow;
    } on TimeoutException {
      throw const StayException(
          'This is taking too long. Check your internet, then look before trying again: it may have gone through.');
    } on FirebaseException catch (e) {
      debugPrint('Stays: ${e.code} ${e.message}');
      throw StayException(switch (e.code) {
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

  // ── For everyone ──

  /// Everything counts as off when the settings can't be read.
  Stream<StaySettings> settings() => _db
      .collection('stay_settings')
      .doc('main')
      .snapshots()
      .map((d) => StaySettings.fromMap(d.data()))
      .transform(StreamTransformer.fromHandlers(
          handleError: (_, __, sink) => sink.add(const StaySettings())));

  Future<List<StayCity>> cities() => _try(() async {
        final s = await _db
            .collection('stay_cities')
            .where('active', isEqualTo: true)
            .get();
        return [for (final d in s.docs) StayCity.fromMap(d.id, d.data())]
          ..sort((a, b) => a.country == b.country
              ? a.name.compareTo(b.name)
              : a.country.compareTo(b.country));
      });

  /// The approved places in one city, or in a whole country. The rules only
  /// allow this query with all three conditions.
  Future<List<StayProperty>> find({String? cityId, String? country}) =>
      _try(() async {
        var q = _properties
            .where('status', isEqualTo: 'approved')
            .where('active', isEqualTo: true)
            .where('ownerOk', isEqualTo: true);
        q = cityId != null
            ? q.where('cityId', isEqualTo: cityId)
            : q.where('country', isEqualTo: country);
        return _sorted(await q.limit(200).get());
      });

  static List<StayProperty> _sorted(QuerySnapshot<Map<String, dynamic>> s) => [
        for (final d in s.docs) StayProperty.fromMap(d.id, d.data())
      ]..sort((a, b) => (b.createdAt ?? DateTime.now())
          .compareTo(a.createdAt ?? DateTime.now()));

  // ── For owners ──

  Stream<StayOwner?> me() => _owners
      .doc(uid)
      .snapshots()
      .map((d) => d.exists ? StayOwner.fromMap(d.id, d.data()!) : null);

  Future<void> register(
          {required String name,
          required String kind,
          required String phone,
          required String based,
          required String about}) =>
      _try(() => _owners.doc(uid).set({
            'name': name,
            'kind': kind,
            'phone': phone,
            'based': based,
            'about': about,
            'email': _email(),
            'mayLet': true,
            'status': 'pending',
            'createdAt': FieldValue.serverTimestamp(),
          }));

  Stream<List<StayProperty>> mine() => _properties
      .where('ownerId', isEqualTo: uid)
      .snapshots()
      .map(_sorted);

  Future<StayAddress?> address(String id) => _try(() async {
        final m = (await _private.doc(id).get()).data();
        final lat = _num(m?['lat']), lng = _num(m?['lng']);
        if (m == null || lat == null || lng == null) return null;
        return (
          detail: _text(m['detail']),
          place: PickedPlace(_text(m['address']), lat, lng)
        );
      });

  static double _about(double x) => (x * 100).roundToDouble() / 100;

  /// What changes too often to be checked again each time.
  static const _free = {
    'nightly', 'weekly', 'monthly', 'minNights', 'lengths', //
  };

  /// Saves the owner's place. A new one, or one whose words, photos or
  /// address changed, goes to TEHCS to be checked. Returns whether it does.
  Future<bool> save(StayProperty p, StayOwner owner, StayAddress at,
          {StayProperty? old,
          StayAddress? oldAt,
          List<Uint8List> newPhotos = const [],
          List<String> removed = const []}) =>
      _try(() async {
        final added = <String>[];
        final bool check;
        try {
          for (final bytes in newPhotos) {
            final name =
                '${DateTime.now().millisecondsSinceEpoch}_${Random.secure().nextInt(1 << 32)}';
            added.add(await _upload('stays/$uid/$name.jpg', bytes));
          }
          final data = {
            ...p.toMap(),
            'images': [...p.images, ...added],
            'lat': _about(at.place.lat),
            'lng': _about(at.place.lng),
          };
          final before = old?.toMap();
          check = old == null ||
              old.status != 'approved' ||
              at != oldAt ||
              data.keys.any(
                  (k) => !_free.contains(k) && !_same(data[k], before![k]));
          final doc = old == null ? _properties.doc() : _properties.doc(old.id);
          final batch = _db.batch();
          if (old == null) {
            batch.set(doc, {
              ...data,
              'ownerId': uid,
              'ownerName': owner.name,
              'ownerOk': true,
              'active': true,
              'status': 'pending',
              'reason': '',
              'createdAt': FieldValue.serverTimestamp(),
              'updatedAt': FieldValue.serverTimestamp(),
            });
          } else {
            batch.update(doc, {
              ...data,
              if (check) ...{'status': 'pending', 'reason': ''},
              'updatedAt': FieldValue.serverTimestamp(),
            });
          }
          if (check) {
            batch.set(_private.doc(doc.id), {
              'ownerId': uid,
              'detail': at.detail,
              'address': at.place.address,
              'lat': at.place.lat,
              'lng': at.place.lng,
            });
          }
          await batch.commit();
        } catch (_) {
          await _forget(added);
          rethrow;
        }
        await _forget(removed);
        return check;
      }, limit: const Duration(minutes: 5));

  static bool _same(Object? a, Object? b) =>
      a is List && b is List ? listEquals(a, b) : a == b;

  Future<void> setActive(StayProperty p, bool active) =>
      _try(() => _properties.doc(p.id).update(
          {'active': active, 'updatedAt': FieldValue.serverTimestamp()}));

  Future<void> delete(StayProperty p) => _try(() async {
        await _noGuests([p.id]);
        final batch = _db.batch()
          ..delete(_properties.doc(p.id))
          ..delete(_private.doc(p.id))
          ..delete(_calendars.doc(p.id));
        await batch.commit();
        await _forget(p.images);
      });

  /// Takes away an owner's places and details when they delete their account.
  Future<void> deleteAllMine() => _try(() async {
        try {
          final mine = await _reviews.where('uid', isEqualTo: uid).get();
          for (final d in mine.docs) {
            await d.reference.delete();
          }
        } on FirebaseException catch (e) {
          if (e.code != 'permission-denied') rethrow;
        }
        try {
          if (!(await _owners.doc(uid).get()).exists) return;
        } on FirebaseException catch (e) {
          // Everyone may look at their own record, so a refusal means that
          // TEHCS Stays is not in the database rules yet.
          if (e.code == 'permission-denied') return;
          rethrow;
        }
        final places =
            _sorted(await _properties.where('ownerId', isEqualTo: uid).get());
        // Look at all of them first, so nothing is half deleted.
        await _noGuests([for (final p in places) p.id]);
        final owed = await _payouts.where('ownerId', isEqualTo: uid).get();
        if (owed.docs.any((d) => d.data()['status'] == 'open')) {
          throw const StayException(
              'TEHCS still has to settle a stay at your place. Please message TEHCS first.');
        }
        for (final p in places) {
          await delete(p);
        }
        await _payTo.doc(uid).delete();
        await _owners.doc(uid).delete();
      });

  /// A place can't disappear while guests are booked there.
  Future<void> _noGuests(List<String> ids) async {
    for (final id in ids) {
      final m = (await _calendars.doc(id).get()).data();
      final booked = m?['booked'];
      final today = stayIso(stayToday());
      if (booked is Map && booked.keys.any((d) => '$d'.compareTo(today) >= 0)) {
        throw const StayException(
            'Guests are booked at your place. Please message TEHCS first.');
      }
    }
  }

  // ── Dates and bookings ──

  static Set<String> _taken(Map<String, dynamic>? m) => {
        if (m?['booked'] is Map) ...(m!['booked'] as Map).keys.cast<String>(),
        ..._list(m?['blocked']),
      };

  /// The nights nobody can book any more, by place.
  Future<Map<String, Set<String>>> taken(List<String> ids) => _try(() async {
        final out = <String, Set<String>>{for (final id in ids) id: {}};
        for (var i = 0; i < ids.length; i += 30) {
          final s = await _calendars
              .where(FieldPath.documentId,
                  whereIn: ids.sublist(i, min(i + 30, ids.length)))
              .get();
          for (final d in s.docs) {
            out[d.id] = _taken(d.data());
          }
        }
        return out;
      });

  /// Booked nights and the ones the owner closed.
  Stream<({Set<String> booked, Set<String> blocked})> calendar(String id) =>
      _calendars.doc(id).snapshots().map((d) {
        final m = d.data();
        return (
          booked: {
            if (m?['booked'] is Map)
              ...(m!['booked'] as Map).keys.cast<String>()
          },
          blocked: _list(m?['blocked']).toSet()
        );
      });

  /// The owner closes or opens nights. Booked nights stay booked.
  Future<void> block(String propertyId, List<String> nights, bool closed) =>
      _try(() => _calendars.doc(propertyId).set({
            'ownerId': uid,
            'blocked': closed
                ? FieldValue.arrayUnion(nights)
                : FieldValue.arrayRemove(nights),
          }, SetOptions(merge: true)));

  Future<({String name, String phone})> profile() async {
    try {
      final m = (await _db.collection('clients').doc(uid).get()).data();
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

  /// Asks for a stay. TEHCS confirms it, and only then are the nights taken:
  /// the calendar makes sure that only one request can win them.
  Future<void> request(StayProperty seen, StaySettings s, StayDates dates,
          {required int guests,
          required String name,
          required String phone,
          required String note,
          required double total}) =>
      _try(() async {
        // The price, the dates or the place may have changed meanwhile.
        final now = await _properties.doc(seen.id).get();
        if (!now.exists) {
          throw const StayException('This place is no longer available.');
        }
        final p = StayProperty.fromMap(now.id, now.data()!);
        if (!dates.free((await taken([p.id]))[p.id]!)) {
          throw const StayException(
              'Somebody else has just booked some of these nights. Please choose other dates.');
        }
        if (stayTotal(p, s, dates.nights) != total) {
          throw const StayException(
              'The price has just changed. Please go back and open this place again.');
        }
        final doc = _bookings.doc();
        final batch = _db.batch()
          ..set(doc, {
            'ref': _ref(),
            'uid': uid,
            'guestName': name,
            'propertyId': p.id,
            'ownerId': p.ownerId,
            'title': p.title,
            'city': p.city,
            'image': p.images.firstOrNull ?? '',
            'currency': p.currency,
            'checkIn': stayIso(dates.from),
            'checkOut': stayIso(dates.to),
            'nights': dates.nights,
            'guests': guests,
            'total': total,
            'note': note,
            'status': 'requested',
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          })
          // Kept apart, because the owner reads the booking too.
          ..set(_db.collection('stay_contacts').doc(doc.id),
              {'uid': uid, 'phone': phone, 'email': _email()});
        await batch.commit();
      });

  Stream<List<StayBooking>> _bookingsWhere(String field) => _bookings
      .where(field, isEqualTo: uid)
      .snapshots()
      .map((s) => [
            for (final d in s.docs)
              if (StayBooking.fromMap(d.id, d.data()) case final b?) b
          ]..sort((a, b) => a.coming == b.coming
              ? (a.coming
                  ? a.dates.from.compareTo(b.dates.from)
                  : b.dates.from.compareTo(a.dates.from))
              : a.coming
                  ? -1
                  : 1));

  /// The stays I asked for.
  Stream<List<StayBooking>> myStays() => _bookingsWhere('uid');

  /// What guests ask for at my places.
  Stream<List<StayBooking>> forMyPlaces() => _bookingsWhere('ownerId');

  Future<void> answer(StayBooking b, bool free) =>
      _try(() => _bookings.doc(b.id).update({
            'ownerSays': free ? 'yes' : 'no',
            'updatedAt': FieldValue.serverTimestamp()
          }));

  /// A request is gone at once. A confirmed stay is cancelled by TEHCS, which
  /// also gives the money back; the moment of asking counts.
  Future<void> cancel(StayBooking b) =>
      _try(() => _bookings.doc(b.id).update(b.status == 'requested'
          ? {
              'status': 'cancelled',
              'updatedAt': FieldValue.serverTimestamp()
            }
          : {
              'status': 'cancel_asked',
              'cancelAskedAt': FieldValue.serverTimestamp(),
              'updatedAt': FieldValue.serverTimestamp()
            }));

  // ── Money of owners ──

  Stream<List<StayPayout>> payouts() => _payouts
      .where('ownerId', isEqualTo: uid)
      .snapshots()
      .map((s) => [for (final d in s.docs) StayPayout.fromMap(d.id, d.data())]);

  /// Where TEHCS sends my money, in my own words.
  Stream<String> payTo() => _payTo
      .doc(uid)
      .snapshots()
      .map((d) => _text(d.data()?['text']));

  Future<void> savePayTo(String text) =>
      _try(() => _payTo.doc(uid).set(
          {'text': text, 'updatedAt': FieldValue.serverTimestamp()}));

  // ── Problems and reviews ──

  Stream<List<StayComplaint>> complaints() => _complaints
      .where('uid', isEqualTo: uid)
      .snapshots()
      .map((s) => [
            for (final d in s.docs) StayComplaint.fromMap(d.id, d.data())
          ]..sort((a, b) => (b.createdAt ?? DateTime.now())
              .compareTo(a.createdAt ?? DateTime.now())));

  Future<void> complain(StayBooking b, String kind, String text) =>
      _try(() => _complaints.add({
            'bookingId': b.id,
            'ref': b.ref,
            'uid': uid,
            'guestName': b.guestName,
            'propertyId': b.propertyId,
            'ownerId': b.ownerId,
            'title': b.title,
            'city': b.city,
            'kind': kind,
            'text': text,
            'status': 'open',
            'answer': '',
            'createdAt': FieldValue.serverTimestamp(),
          }));

  static List<StayReview> _reviewList(QuerySnapshot<Map<String, dynamic>> s) =>
      [for (final d in s.docs) StayReview.fromMap(d.id, d.data())]..sort(
          (a, b) => (b.createdAt ?? DateTime.now())
              .compareTo(a.createdAt ?? DateTime.now()));

  /// What guests say about a place, newest first.
  Future<List<StayReview>> reviewsOf(String propertyId) =>
      _try(() async => _reviewList(await _reviews
          .where('propertyId', isEqualTo: propertyId)
          .where('hidden', isEqualTo: false)
          .limit(100)
          .get()));

  Stream<List<StayReview>> myReviews() =>
      _reviews.where('uid', isEqualTo: uid).snapshots().map(_reviewList);

  /// One review for each finished stay; saving again changes it.
  Future<void> review(StayBooking b, int rating, String comment,
          {required bool again}) =>
      _try(() {
        final doc = _reviews.doc(b.id);
        final words = {
          'rating': rating,
          'comment': comment,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        if (again) return doc.update(words);
        final first = b.guestName.trim().split(RegExp(r'\s+')).first;
        return doc.set({
          ...words,
          'uid': uid,
          // Everyone can read this, so only the first name.
          'name': first.length > 40 ? first.substring(0, 40) : first,
          'propertyId': b.propertyId,
          'ownerId': b.ownerId,
          'title': b.title,
          'hidden': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      });

  /// A failure only leaves an unused photo behind.
  Future<void> _forget(List<String> urls) async {
    for (final u in urls) {
      try {
        await _deletePhoto(u);
      } catch (e) {
        debugPrint('Stay photo not deleted: $e');
      }
    }
  }
}
