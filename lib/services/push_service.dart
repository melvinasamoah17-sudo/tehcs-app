import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

/// Registers this phone for push notifications, for whoever is signed in. The token is stored in `device_tokens/{uid}` and the
/// Cloud Functions use it to send notifications.
class PushService {
  /// Shows messages on any screen; set on the MaterialApp.
  static final messenger = GlobalKey<ScaffoldMessengerState>();
  static String? _savedFor;
  static bool _listening = false;

  /// Safe to call often. Without [ask], it only registers when notifications
  /// are already allowed: customers are asked when they order, not before.
  static Future<void> init({bool ask = true}) async {
    if (kIsWeb) return; // phones only
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null || uid == _savedFor) return;
      final fm = FirebaseMessaging.instance;
      final settings = ask
          ? await fm.requestPermission(alert: true, badge: true, sound: true)
          : await fm.getNotificationSettings();
      if (settings.authorizationStatus != AuthorizationStatus.authorized &&
          settings.authorizationStatus != AuthorizationStatus.provisional) {
        return;
      }
      if (!_listening) {
        _listening = true;
        fm.onTokenRefresh.listen((t) => _save(t).ignore());
        // The phone shows nothing by itself while the app is open.
        FirebaseMessaging.onMessage.listen((m) => show(m.notification));
      }
      final token = await fm.getToken();
      if (token == null) return;
      await _save(token);
      _savedFor = uid;
    } catch (_) {
      // Push is a bonus; it must never break sign-in.
    }
  }

  static void show(RemoteNotification? n) {
    final text = [n?.title, n?.body]
        .whereType<String>()
        .where((x) => x.isNotEmpty)
        .join('\n');
    if (text.isEmpty) return;
    messenger.currentState?.showSnackBar(SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 6)));
  }

  static Future<void> _save(String token) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    await FirebaseFirestore.instance.collection('device_tokens').doc(user.uid).set({
      'email': (user.email ?? '').toLowerCase(),
      'tokens': FieldValue.arrayUnion([token]),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}
