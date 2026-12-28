import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../screens/auth/age_check_screen.dart';
import '../screens/auth/verify_email_screen.dart';
import '../screens/main_screen.dart';
import '../screens/admin_panel.dart';
import 'region_service.dart';
import 'login_tracker.dart';

const String kPrimaryAdminEmail = 'twitchempireinfo@gmail.com';

enum UserRole { client, staff, admin }

Future<UserRole> resolveUserRole(User user) async {
  final email = user.email?.toLowerCase();
  if (email == kPrimaryAdminEmail) return UserRole.admin;
  if (email == null) return UserRole.client;
  try {
    final byEmail = await FirebaseFirestore.instance
        .collection('staff_by_email')
        .doc(email)
        .get();
    if (byEmail.exists) return UserRole.staff;
  } catch (_) {}
  return UserRole.client;
}

/// Picks the first page after signing in. New customers need a [dob] before
/// anything is saved about them; without one they are asked for it first.
Future<Widget> resolveHomeScreen(User user, {String? dob}) async {
  await user.reload();
  final refreshed = FirebaseAuth.instance.currentUser ?? user;
  final role = await resolveUserRole(refreshed);

  void recordLogin() => LoginTracker.record(refreshed, switch (role) {
    UserRole.admin => 'admin',
    UserRole.staff => 'staff',
    UserRole.client => 'customer',
  });

  if (role == UserRole.admin) {
    recordLogin();
    return const AdminPanel(mode: 'admin');
  }
  final trusted = refreshed.emailVerified || _isSocialProvider(refreshed);
  final db = FirebaseFirestore.instance;
  if (role == UserRole.staff) {
    // Anyone could sign up with a staff member's address, so it must be proven
    // first. The database rules check the same thing.
    if (!trusted) return const VerifyEmailScreen(role: 'staff');
    recordLogin();
    await RegionService.syncFromProfile(db.collection('staff').doc(refreshed.uid));
    return const AdminPanel(mode: 'staff');
  }

  // For Google/Apple sign-in users — email is auto-verified by provider
  // Auto-create client profile in Firestore if first time
  if (trusted) {
    if (await _isNewClient(refreshed)) {
      if (dob == null) return const AgeCheckScreen();
      await _createClientProfile(refreshed, dob);
    }
    recordLogin();
    final ref = db.collection('clients').doc(refreshed.uid);
    await RegionService.syncFromProfile(ref);
    return const MainScreen(role: 'customer');
  }

  // Email/password users — need verification
  return const VerifyEmailScreen(role: 'customer');
}

bool _isSocialProvider(User user) {
  return user.providerData
      .any((p) => p.providerId == 'google.com' ||
      p.providerId == 'apple.com' ||
      p.providerId == 'phone');
}

Future<bool> _isNewClient(User user) async {
  try {
    final snap = await FirebaseFirestore.instance
        .collection('clients')
        .doc(user.uid)
        .get();
    return !snap.exists && !snap.metadata.isFromCache;
  } catch (_) {
    return false; // Can't tell (offline): don't hold up an existing customer.
  }
}

Future<void> _createClientProfile(User user, String dob) =>
    FirebaseFirestore.instance.collection('clients').doc(user.uid).set({
      'uid': user.uid,
      'name': user.displayName ?? '',
      'email': user.email ?? '',
      'phone': user.phoneNumber ?? '',
      'dob': dob,
      'role': 'customer',
      'country': RegionService.current.code,
      'provider': user.providerData.firstOrNull?.providerId ?? 'email',
      'createdAt': FieldValue.serverTimestamp(),
    }).timeout(const Duration(seconds: 15));
