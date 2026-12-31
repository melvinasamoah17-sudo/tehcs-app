import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../services/payment_service.dart';

class Booking {
  final String   id;
  final String   uid;
  final String   service;
  final String   category;
  final String   icon;
  final String   date;
  final String   time;
  final int      hours;
  final String   address;
  final String   notes;
  final String   payMethod;
  final String   status;

  /// The price the admin agreed with the customer, as typed ('GH₵ 80').
  final String   agreedPrice;
  final String   clientName;
  final String   clientEmail;
  final String   phone;
  final DateTime? createdAt;

  /// Pinned places as (button text, maps link), and the customer's photos.
  final List<(String, String)> places;
  final List<String> photos;

  /// What the payment records say about this booking.
  final PayState pay;

  const Booking({
    required this.id,
    required this.uid,
    required this.service,
    this.category = '',
    required this.icon,
    required this.date,
    required this.time,
    required this.hours,
    required this.address,
    required this.notes,
    required this.payMethod,
    required this.status,
    this.agreedPrice = '',
    required this.clientName,
    required this.clientEmail,
    this.phone    = '',
    this.createdAt,
    this.places   = const [],
    this.photos   = const [],
    this.pay      = const PayState(),
  });

  factory Booking.fromFirestore(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>;
    return Booking(
      id:          doc.id,
      uid:         d['uid']         as String? ?? '',
      service:     d['service']     as String? ?? '',
      category:    d['category']    as String? ?? '',
      icon:        d['icon']        as String? ?? '📋',
      date:        d['date']        as String? ?? '',
      time:        d['time']        as String? ?? '',
      hours:       (d['hours']      as num?)?.toInt() ?? 0,
      address:     d['address']     as String? ?? '',
      notes:       d['notes']       as String? ?? '',
      payMethod:   d['payMethod']   as String? ?? '',
      status:      d['status']      as String? ?? 'pending',
      agreedPrice: priceOf(d),
      clientName:  d['clientName']  as String? ?? '',
      clientEmail: d['clientEmail'] as String? ?? '',
      phone:       d['phone']       as String? ?? '',
      createdAt:  (d['createdAt']   as Timestamp?)?.toDate(),
      places:      placesOf(d),
      photos:      photosOf(d),
      pay:         PayState.of(d['payState']),
    );
  }

  static String mapLink(num lat, num lng) =>
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng';

  static List<(String, String)> placesOf(Map<String, dynamic> d) {
    String? link(Object? lat, Object? lng) =>
        lat is num && lng is num ? mapLink(lat, lng) : null;
    final from = link(d['lat'], d['lng']), to = link(d['toLat'], d['toLng']);
    return [
      if (from != null) (to == null ? 'Open map' : 'Pickup map', from),
      if (to != null) ('Drop-off map', to),
    ];
  }

  /// Only photos kept in TEHCS's own storage are shown.
  static List<String> photosOf(Map<String, dynamic> d) => [
        for (final u in d['photoUrls'] is List ? d['photoUrls'] as List : const [])
          if ('$u'.startsWith('https://firebasestorage.googleapis.com/')) '$u'
      ];

  static String priceOf(Map<String, dynamic> d) =>
      '${d['agreedPrice'] ?? ''}'.trim();

  String get priceLabel => priceText(agreedPrice, status);

  /// What the customer can pay now, once the price is one clear amount.
  Money? get due => status == 'cancelled' ? null : Money.parse(agreedPrice);

  /// The admin agrees each price with the customer.
  static String priceText(String price, String status) => price.isNotEmpty
      ? price
      : status == 'complete' || status == 'cancelled'
          ? '–'
          : 'To be agreed';

  Color get statusColor => switch (status) {
    'active'    => const Color(0xFF16a34a),
    'complete'  => const Color(0xFF1B2B5E),
    'cancelled' => const Color(0xFFE63329),
    _           => const Color(0xFFB07D1A),
  };

  Map<String, dynamic> toMap() => {
    'uid':         uid,
    'service':     service,
    'category':    category,
    'icon':        icon,
    'date':        date,
    'time':        time,
    'hours':       hours,
    'address':     address,
    'notes':       notes,
    'payMethod':   payMethod,
    'status':      status,
    'clientName':  clientName,
    'clientEmail': clientEmail,
    'phone':       phone,
    'createdAt':   FieldValue.serverTimestamp(),
  };
}
