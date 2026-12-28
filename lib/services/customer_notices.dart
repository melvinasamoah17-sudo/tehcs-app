import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One entry in the customer's notifications.
class CustomerNotice {
  final String id, title, body;
  final DateTime at;
  final bool isWelcome;
  const CustomerNotice(
      {required this.id,
      required this.title,
      required this.body,
      required this.at,
      this.isWelcome = false});
}

/// Company announcements, written by the admin and read by every customer.
class AnnouncementService {
  static const maxTitle = 80, maxBody = 500;

  static CollectionReference<Map<String, dynamic>> get _col =>
      FirebaseFirestore.instance.collection('announcements');

  static Stream<List<CustomerNotice>> latest() => _col
      .orderBy('createdAt', descending: true)
      .limit(30)
      .snapshots()
      .map((s) => [
            for (final d in s.docs)
              CustomerNotice(
                id: d.id,
                title: '${d.data()['title'] ?? ''}',
                body: '${d.data()['body'] ?? ''}',
                // Empty for a moment on the phone that just sent it.
                at: (d.data()['createdAt'] as Timestamp?)?.toDate() ??
                    DateTime.now(),
              )
          ]);

  static Future<void> send(String title, String body) => _col.add({
        'title': title,
        'body': body,
        'createdAt': FieldValue.serverTimestamp(),
      }).timeout(const Duration(seconds: 15));

  static Future<void> delete(String id) =>
      _col.doc(id).delete().timeout(const Duration(seconds: 15));
}

/// A customer's notifications: announcements plus a welcome for each login.
///
/// Welcomes, and which entries were read, are kept on this phone.
class CustomerNotices extends ChangeNotifier {
  CustomerNotices({
    required this.uid,
    required this.firstName,
    required this.accountCreated,
    required this.signedInAt,
    this.announcements = AnnouncementService.latest,
  });

  factory CustomerNotices.forUser(User user, String firstName) {
    final now = DateTime.now();
    return CustomerNotices(
      uid: user.uid,
      firstName: firstName,
      accountCreated: user.metadata.creationTime ?? now,
      signedInAt: user.metadata.lastSignInTime ?? now,
    );
  }

  final String uid, firstName;
  final DateTime accountCreated;

  /// Changes with every real login, but not when the app is just reopened.
  final DateTime signedInAt;
  final Stream<List<CustomerNotice>> Function() announcements;

  static const _maxWelcomes = 10;
  String get _key => 'customer_notices_$uid';

  List<CustomerNotice> _announcements = const [];
  final _welcomes = <CustomerNotice>[];
  final _read = <String>{}, _shown = <String>{};
  StreamSubscription? _sub;
  bool _disposed = false;

  /// True when announcements could not be loaded.
  bool failed = false;

  /// Newest first.
  List<CustomerNotice> get all =>
      [..._announcements, ..._welcomes]..sort((a, b) => b.at.compareTo(a.at));

  bool isUnread(CustomerNotice n) =>
      !_read.contains(n.id) &&
      // Nothing from before the customer joined counts as new.
      (n.isWelcome || n.at.isAfter(accountCreated));

  int get unread => all.where(isUnread).length;

  Future<void> start() async {
    Map<String, dynamic> saved = const {};
    try {
      final text = (await SharedPreferences.getInstance()).getString(_key);
      if (text != null) saved = jsonDecode(text) as Map<String, dynamic>;
    } catch (_) {}
    if (_disposed) return;
    _read.addAll((saved['read'] as List? ?? const []).cast<String>());
    _shown.addAll((saved['shown'] as List? ?? const []).cast<String>());
    for (final w in saved['welcomes'] as List? ?? const []) {
      _welcomes.add(_welcome(w['id'] as String,
          DateTime.fromMillisecondsSinceEpoch(w['at'] as int),
          first: w['first'] == true));
    }
    final id = 'login_${signedInAt.millisecondsSinceEpoch}';
    if (!_welcomes.any((w) => w.id == id)) {
      final sinceJoining = signedInAt.difference(accountCreated).abs();
      final first = _welcomes.isEmpty && sinceJoining < const Duration(days: 1);
      _welcomes.insert(0, _welcome(id, DateTime.now(), first: first));
      if (_welcomes.length > _maxWelcomes) _welcomes.removeLast();
      _save();
    }
    notifyListeners();
    listen();
  }

  static const _firstTitle = 'Welcome to TEHCS';

  CustomerNotice _welcome(String id, DateTime at, {required bool first}) =>
      CustomerNotice(
        id: id,
        title:
            first ? '$_firstTitle, $firstName!' : 'Welcome back, $firstName!',
        body: first
            ? 'Good luck! We are happy to have you with us.'
            : 'Good luck!',
        at: at,
        isWelcome: true,
      );

  /// Starts (or, after a problem, restarts) listening for announcements.
  void listen() {
    if (_disposed || (_sub != null && !failed)) return;
    _sub?.cancel();
    _sub = announcements().listen((list) {
      failed = false;
      _announcements = list;
      notifyListeners();
    }, onError: (Object e) {
      debugPrint('Announcements: $e');
      failed = true;
      notifyListeners();
    });
  }

  void markAllRead() {
    _read.addAll(all.map((n) => n.id));
    _shown.addAll(_read);
    _save();
    notifyListeners();
  }

  /// The next entry to drop down by itself, oldest first. Each one only once.
  CustomerNotice? takeNextBanner() {
    final waiting =
        all.where((n) => isUnread(n) && !_shown.contains(n.id)).toList();
    if (waiting.isEmpty) return null;
    // After a long time away, only show the newest few.
    _shown.addAll(waiting.skip(3).map((n) => n.id));
    final next = waiting.take(3).last;
    _shown.add(next.id);
    _save();
    return next;
  }

  void _save() {
    // Forget ids that can no longer appear.
    final ids = all.map((n) => n.id).toSet();
    List<String> keep(Set<String> s) =>
        (_announcements.isEmpty ? s : s.where(ids.contains)).toList();
    final text = jsonEncode({
      'read': keep(_read),
      'shown': keep(_shown),
      'welcomes': [
        for (final w in _welcomes)
          {
            'id': w.id,
            'at': w.at.millisecondsSinceEpoch,
            'first': w.title.startsWith(_firstTitle),
          }
      ],
    });
    SharedPreferences.getInstance()
        .then((p) => p.setString(_key, text))
        .ignore();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    super.dispose();
  }
}
