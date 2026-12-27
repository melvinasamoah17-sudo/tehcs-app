import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// Coming back after this long asks for a face or fingerprint check. Opening
/// the app after it was closed always asks. Past kAutoSignOutThreshold the
/// user is signed out instead (see session_control.dart).
const Duration kAppLockThreshold = Duration(minutes: 1);

/// Locks the app behind the phone's own face, fingerprint or PIN check.
/// The account stays signed in while locked.
class AppLock {
  static final _auth = LocalAuthentication();
  static final _locked = ValueNotifier<bool>(false);
  static bool _supported = false;

  static ValueListenable<bool> get locked => _locked;

  /// Whether this phone has a screen lock, as of the last [refreshSupport].
  static bool get supported => _supported;

  /// Finds out whether this phone has a screen lock to check against.
  /// Phones without one are never locked, so nobody gets shut out.
  static Future<void> refreshSupport() async {
    try {
      _supported = await _auth
          .isDeviceSupported()
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      _supported = false;
    }
  }

  static void lock() {
    if (_supported) _locked.value = true;
  }

  static void unlock() => _locked.value = false;

  /// Shows the phone's own check. Throws a PlatformException if it can't run.
  static Future<bool> authenticate(
          {String reason = 'Verify your identity to unlock TEHCS'}) =>
      _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: false, // allows device PIN as fallback
          stickyAuth: true,
        ),
      );

  /// What to tell the user when [authenticate] throws.
  static String describe(PlatformException e) => switch (e.code) {
        'LockedOut' || 'PermanentlyLockedOut' =>
          'Too many attempts. Unlock your phone with its PIN, then try again.',
        'NotAvailable' || 'NotEnrolled' || 'PasscodeNotSet' =>
          'This phone has no screen lock set up. Please sign in another way.',
        _ => 'Could not check your identity. Please try again.',
      };

  static Future<void> cancel() async {
    try {
      await _auth.stopAuthentication();
    } catch (_) {}
  }

  @visibleForTesting
  static set supportedForTesting(bool value) => _supported = value;
}
