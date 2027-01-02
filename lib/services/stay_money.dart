import 'package:cloud_firestore/cloud_firestore.dart';

import 'payment_service.dart' show Money;
import 'stay_booking.dart';

// What owners earn with TEHCS Stays, and what guests say about a stay. The
// share of the owner is worked out the same way in manage/stay_money.js: keep
// the two in step.

String _text(Object? v) => v is String ? v : '';
double _num(Object? v) => v is num && v.isFinite ? v.toDouble() : 0;
DateTime? _date(Object? v) => v is Timestamp ? v.toDate() : null;

/// What TEHCS owes, or has paid, the owner for one booking. Written by TEHCS
/// when it confirms the stay, so a later change of the commission has no effect.
class StayPayout {
  final String id, title, ref, currency, method, note;

  /// open, paid, or none when there is nothing to pay.
  final String status;

  /// The commission in percent, and the money it is taken on: for a monthly
  /// rental only the rent of the first month.
  final double rate, base, total;
  final bool monthly;

  /// What the owner got, in pence or pesewas.
  final int amount;
  final DateTime? paidAt;
  StayPayout.fromMap(this.id, Map<String, dynamic> m)
      : title = _text(m['title']),
        ref = _text(m['ref']),
        currency = _text(m['currency']),
        method = _text(m['method']),
        note = _text(m['note']),
        status = _text(m['status']),
        rate = _num(m['rate']),
        base = _num(m['base']),
        total = _num(m['total']),
        monthly = m['monthly'] == true,
        amount = _num(m['amount']).toInt(),
        paidAt = _date(m['paidAt']);

  bool get paid => status == 'paid';

  /// What the owner gets when the guest pays [total], or did pay and keep.
  Money share(StayBooking b) {
    if (paid) return Money(amount, currency);
    final all = (total * 100).round();
    final s = b.payState;
    final got = s.paid ? s.amount - s.refunded : (s.givenBack ? 0 : all);
    final commission = b.status == 'cancelled' || all <= 0
        ? 0
        : ((base * 100).round() * (rate / 100) * (got / all)).round();
    return Money(got - commission, currency);
  }
}

const stayProblems = [
  'The place is not as shown',
  'It is not clean',
  'I could not get in',
  'Something is broken',
  'A problem with the host',
  'Money or a refund',
  'Something else',
];

class StayComplaint {
  final String id, bookingId, kind, text, answer;
  final bool open;
  final DateTime? createdAt;
  StayComplaint.fromMap(this.id, Map<String, dynamic> m)
      : bookingId = _text(m['bookingId']),
        kind = _text(m['kind']),
        text = _text(m['text']),
        answer = _text(m['answer']),
        open = m['status'] != 'solved',
        createdAt = _date(m['createdAt']);
}

class StayReview {
  /// The same as the booking.
  final String id, name, comment;
  final int rating;
  final DateTime? createdAt;
  StayReview.fromMap(this.id, Map<String, dynamic> m)
      : name = _text(m['name']),
        comment = _text(m['comment']),
        rating = _num(m['rating']).toInt(),
        createdAt = _date(m['createdAt']);
}
