import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'region_service.dart';

/// Records every sign-in (and every app open with a saved session) in the
/// `logins` collection, so the admin dashboard can chart them.
class LoginTracker {
  static String? _recordedUid; // once per sign-in per user
  static bool _listening = false;

  static Future<void> record(User user, String role) async {
    if (!_listening) {
      _listening = true;
      // After a sign-out, the next sign-in counts again.
      FirebaseAuth.instance.authStateChanges().listen((u) {
        if (u == null) _recordedUid = null;
      });
    }
    if (_recordedUid == user.uid) return;
    _recordedUid = user.uid;
    try {
      await FirebaseFirestore.instance.collection('logins').add({
        'uid': user.uid,
        'name': user.displayName ?? '',
        'email': user.email ?? '',
        'phone': user.phoneNumber ?? '',
        'role': role, // customer | staff | admin
        'method': user.providerData.firstOrNull?.providerId ?? 'password',
        'platform': kIsWeb
            ? 'web'
            : Platform.isIOS
                ? 'ios'
                : Platform.isAndroid
                    ? 'android'
                    : 'other',
        'country': RegionService.current.code,
        'at': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Login tracking failed: $e');
    }
  }
}
