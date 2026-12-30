import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// A service the admin added, on top of the ones built into the app.
class AddedService {
  final String name, icon, desc, category, duration;
  const AddedService({
    required this.name,
    required this.category,
    this.icon = '📋',
    this.desc = '',
    this.duration = 'Flexible',
  });

  /// Null when it has no name or category, so it can't be shown or booked.
  static AddedService? fromMap(Map<String, dynamic> d) {
    String text(String key) => (d[key] ?? '').toString().trim();
    String or(String key, String other) =>
        text(key).isEmpty ? other : text(key);
    if (text('name').isEmpty || text('division').isEmpty) return null;
    final icon = text('icon');
    return AddedService(
      name: text('name'),
      category: text('division'),
      // Emoji only: a typed word would not fit the icon box.
      icon: icon.isEmpty || RegExp(r'[A-Za-z]').hasMatch(icon) ? '📋' : icon,
      desc: or('desc', 'Contact us or book to find out more.'),
      duration: or('duration', 'Flexible'),
    );
  }

  /// The shape the service pages use for their own lists.
  Map<String, dynamic> toCard() => {
        'icon': icon,
        'name': name,
        'desc': desc,
        'duration': duration,
        'urgent': false,
        'added': true,
      };
}

/// The admin's added services (`categories` in Firestore), kept up to date
/// while someone is signed in.
class AddedServices {
  static const categories = [
    'Cleaning',
    'Laundry',
    'Delivery',
    'Beauty Care',
    'Home Care',
    'Medical',
    'Non-Medical',
    'Construction',
  ];

  static final list = ValueNotifier<List<AddedService>>(const []);
  static StreamSubscription? _auth, _docs;

  static void start() {
    _auth ??= FirebaseAuth.instance.authStateChanges().listen((user) {
      _docs?.cancel();
      _docs = null;
      if (user == null) {
        list.value = const [];
        return;
      }
      _docs = FirebaseFirestore.instance
          .collection('categories')
          .orderBy('createdAt')
          .snapshots()
          .listen(
            (s) => list.value = [
              for (final d in s.docs)
                if (AddedService.fromMap(d.data()) case final service?) service,
            ],
            // The built-in services still show.
            onError: (Object e) => debugPrint('Added services: $e'),
          );
    });
  }

  /// Added services for [category], leaving out names already in [builtIn].
  static List<AddedService> of(String category,
      {Iterable<String> builtIn = const []}) {
    final seen = {for (final n in builtIn) n.toLowerCase()};
    return [
      for (final s in list.value)
        if (s.category == category && seen.add(s.name.toLowerCase())) s,
    ];
  }

  /// [builtIn] cards followed by the added ones for [category].
  static List<Map<String, dynamic>> cards(
          String category, List<Map<String, dynamic>> builtIn) =>
      [
        ...builtIn,
        for (final s
            in of(category, builtIn: builtIn.map((s) => '${s['name']}')))
          s.toCard(),
      ];
}
