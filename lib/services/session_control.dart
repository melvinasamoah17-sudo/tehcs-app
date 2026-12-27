import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../screens/auth/login_screen.dart';

/// How long the app can be closed or in the background before the user is
/// signed out automatically. This is the only place the limit is set.
const Duration kAutoSignOutThreshold = Duration(minutes: 5);

/// Remembers when the app was last in use. The time is saved on the phone, so
/// it survives the app being closed completely, not just minimised.
class SessionTimeout {
  static const _key = 'session_left_at';
  static DateTime? _leftAt;

  /// The app left the foreground. Only the first call counts: Android and iOS
  /// report several states on the way out, and again on the way back in.
  static Future<void> markLeft({DateTime? now}) async {
    if (_leftAt != null) return;
    final leftAt = _leftAt = now ?? DateTime.now();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_key, leftAt.millisecondsSinceEpoch);
    } catch (e) {
      debugPrint('Could not save session time: $e');
    }
  }

  /// How long the app has been away, while it is still in memory.
  static Duration get awaySoFar => _leftAt == null
      ? Duration.zero
      : DateTime.now().difference(_leftAt!);

  /// The app is in use again. Returns true if it was away too long, and
  /// clears the saved time.
  static Future<bool> returnedTooLate({DateTime? now}) async {
    var leftAt = _leftAt;
    _leftAt = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getInt(_key);
      if (leftAt == null && saved != null) {
        leftAt = DateTime.fromMillisecondsSinceEpoch(saved);
      }
      await prefs.remove(_key);
    } catch (e) {
      debugPrint('Could not read session time: $e');
    }
    return leftAt != null &&
        (now ?? DateTime.now()).difference(leftAt) >= kAutoSignOutThreshold;
  }

  /// Forgets the in-memory time, as closing the app does.
  @visibleForTesting
  static void simulateAppClosed() => _leftAt = null;
}

/// Signs the current user out and sends them back to the login screen,
/// clearing the navigation stack.
Future<void> performForceSignOut(BuildContext context) async {
  await FirebaseAuth.instance.signOut();
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const LoginScreen()),
        (_) => false,
  );
}

/// Shows a confirmation dialog when the Android back button is pressed
/// at the root of the app, offering to sign out, exit, or stay.
/// Harmless no-op-feeling on iOS since there's no system back button
/// to intercept there.
Future<void> handleGuardedBackPress(BuildContext context) async {
  final choice = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Leaving so soon?'),
      content: const Text('Would you like to sign out, or just exit the app?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, 'cancel'), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, 'exit'), child: const Text('Exit App')),
        TextButton(
          onPressed: () => Navigator.pop(ctx, 'signout'),
          child: const Text('Sign Out', style: TextStyle(color: Colors.red)),
        ),
      ],
    ),
  );

  if (choice == 'signout') {
    await performForceSignOut(context);
  } else if (choice == 'exit') {
    SystemNavigator.pop();
  }
  // 'cancel' or dismissed (null) => do nothing, stay in the app.
}