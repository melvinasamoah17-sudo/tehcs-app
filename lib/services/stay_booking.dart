import 'package:cloud_firestore/cloud_firestore.dart';

import 'stay_service.dart';

// Dates, prices and bookings of TEHCS Stays. Nights are kept as words such as
// '2027-01-31', the evening the guest sleeps there, so time zones and the
// clock change never move a booking. Prices are worked out the same way in
// manage/stay_bookings.js: keep the two in step.

const stayMaxNights = 365;

/// A day without a time.
DateTime stayDay(DateTime d) => DateTime.utc(d.year, d.month, d.day);
DateTime stayToday() => stayDay(DateTime.now());

String stayIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

DateTime? stayParse(String s) {
  final m = RegExp(r'^(\d{4})-(\d\d)-(\d\d)$').firstMatch(s);
  return m == null
      ? null
      : DateTime.utc(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}

const stayMonths = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "Fri 8 January 2027"
String stayDate(DateTime d) =>
    '${_weekdays[d.weekday - 1]} ${d.day} ${stayMonths[d.month - 1]} ${d.year}';

/// The first and the last day of a stay. The last day is not a night.
class StayDates {
  final DateTime from, to;
  const StayDates(this.from, this.to);

  int get nights => to.difference(from).inDays;
  List<String> get list =>
      [for (var i = 0; i < nights; i++) stayIso(from.add(Duration(days: i)))];
  bool free(Set<String> taken) => !list.any(taken.contains);

  @override
  String toString() => '${stayDate(from)} to ${stayDate(to)}';
}

double _round(double n) => (n * 100).roundToDouble() / 100;

/// What [nights] in this place cost: the cheapest of the prices that fit, or
/// null when the owner doesn't offer a stay this long. Short stays are up to
/// 27 nights, weekly ones 7 to 27, extended ones 14 or more, monthly 30 or
/// more. Days on top of whole weeks or months count for their share.
double? stayTotal(StayProperty p, StaySettings s, int nights) {
  if (nights < 1 || nights > stayMaxNights || nights < p.minNights) {
    return null;
  }
  final offered = p.offered(s);
  final prices = [
    if (offered.contains('short') && nights < 28) p.nightly! * nights,
    if ((offered.contains('weekly') && nights >= 7 && nights < 28) ||
        (offered.contains('extended') && nights >= 14))
      p.weekly! * nights / 7,
    if (offered.contains('monthly') && nights >= 30) p.monthly! * nights / 30,
  ];
  if (prices.isEmpty) return null;
  return _round(prices.reduce((a, b) => a < b ? a : b));
}

/// Why this many nights can't be booked, in the customer's words.
String stayWhyNot(StayProperty p, StaySettings s, int nights) {
  if (nights < p.minNights) return 'Stay at least ${p.minNights} nights here.';
  final o = p.offered(s);
  final least = o.contains('short')
      ? 1
      : o.contains('weekly')
          ? 7
          : o.contains('extended')
              ? 14
              : 30;
  return nights < least
      ? 'Stay at least $least nights here.'
      : 'This place does not take stays this long. Please choose fewer nights.';
}

class StayBooking {
  final String id, ref, uid, guestName, propertyId, ownerId;
  final String title, city, image, currency, note;
  final StayDates dates;
  final int guests;
  final double total;

  /// requested, confirmed, declined, cancel_asked or cancelled.
  final String status;

  /// 'yes' or 'no' when the owner answered whether the dates are free.
  final String ownerSays;
  final String reason, payInfo, address;
  final double? lat, lng;
  final DateTime? createdAt, cancelAskedAt;
  const StayBooking({
    required this.id,
    this.ref = '',
    this.uid = '',
    this.guestName = '',
    this.propertyId = '',
    this.ownerId = '',
    this.title = '',
    this.city = '',
    this.image = '',
    this.currency = 'GHS',
    this.note = '',
    required this.dates,
    this.guests = 1,
    this.total = 0,
    this.status = 'requested',
    this.ownerSays = '',
    this.reason = '',
    this.payInfo = '',
    this.address = '',
    this.lat,
    this.lng,
    this.createdAt,
    this.cancelAskedAt,
  });

  static StayBooking? fromMap(String id, Map<String, dynamic> m) {
    String text(String k) => m[k] is String ? m[k] as String : '';
    double? number(String k) => (m[k] is num) ? (m[k] as num).toDouble() : null;
    final from = stayParse(text('checkIn')), to = stayParse(text('checkOut'));
    if (from == null || to == null) return null;
    return StayBooking(
      id: id,
      ref: text('ref'),
      uid: text('uid'),
      guestName: text('guestName'),
      propertyId: text('propertyId'),
      ownerId: text('ownerId'),
      title: text('title'),
      city: text('city'),
      image: text('image'),
      currency: text('currency'),
      note: text('note'),
      dates: StayDates(from, to),
      guests: number('guests')?.toInt() ?? 1,
      total: number('total') ?? 0,
      status: text('status'),
      ownerSays: text('ownerSays'),
      reason: text('reason'),
      payInfo: text('payInfo'),
      address: text('address'),
      lat: number('lat'),
      lng: number('lng'),
      createdAt: (m['createdAt'] as Timestamp?)?.toDate(),
      cancelAskedAt: (m['cancelAskedAt'] as Timestamp?)?.toDate(),
    );
  }

  bool get finished => status == 'confirmed' && !dates.to.isAfter(stayToday());

  /// Nobody confirmed it before the first day came and went.
  bool get tooLate => status == 'requested' && dates.from.isBefore(stayToday());

  bool get coming =>
      !finished &&
      !tooLate &&
      const {'requested', 'confirmed', 'cancel_asked'}.contains(status);

  String get state => finished
      ? 'Finished'
      : tooLate
          ? 'Not confirmed in time'
          : switch (status) {
              'requested' => 'Waiting for TEHCS',
              'confirmed' => 'Confirmed',
              'declined' => 'Not available',
              'cancel_asked' => 'You asked to cancel',
              'cancelled' => 'Cancelled',
              _ => status,
            };

  /// What the guest gets back when they cancel now.
  String refundNow(StaySettings s) {
    final days = dates.from.difference(stayToday()).inDays;
    return days >= s.fullRefundDays
        ? 'You cancel in time, so you get back everything you paid.'
        : days >= s.halfRefundDays
            ? 'You get back half of what you paid.'
            : 'It is too late for a refund.';
  }
}
