import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../services/age_check.dart';
import '../../services/auth_routing.dart';
import '../../services/face_login.dart';
import '../../theme/app_theme.dart';
import '../../widgets/legal_links.dart';
import 'login_screen.dart';

/// Shown once to a new Google, Apple or phone customer, before anything about
/// them is saved. The email form asks for the date of birth itself.
class AgeCheckScreen extends StatefulWidget {
  /// Saves the profile and returns the first page to show.
  final Future<Widget> Function(String dob) accept;

  /// Removes the sign-in that was just created.
  final Future<void> Function() discard;
  const AgeCheckScreen(
      {super.key, this.accept = _accept, this.discard = _discard});

  static Future<Widget> _accept(String dob) =>
      resolveHomeScreen(FirebaseAuth.instance.currentUser!, dob: dob);

  static Future<void> _discard() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final email = user.email;
    try {
      await user.delete();
    } on FirebaseAuthException catch (e) {
      // Firebase won't delete an older sign-in; signing out still stops here,
      // and they are asked again next time.
      if (e.code != 'requires-recent-login') rethrow;
    }
    if (email != null && (await FaceLogin.load())?.email == email) {
      await FaceLogin.clear();
    }
    await FirebaseAuth.instance.signOut();
    try {
      await GoogleSignIn().signOut();
    } catch (_) {}
  }

  @override
  State<AgeCheckScreen> createState() => _AgeCheckScreenState();
}

class _AgeCheckScreenState extends State<AgeCheckScreen> {
  DateTime? _dob;
  bool _busy = false, _tooYoung = false;
  String? _error;

  Future<void> _pick() async {
    final d = await pickDob(context, current: _dob);
    if (d != null && mounted) setState(() => _dob = d);
  }

  Future<void> _run(Future<void> Function() job) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await job();
    } catch (_) {
      _error = 'Something went wrong. Check your connection and try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _continue() async {
    final dob = _dob;
    if (dob == null) {
      setState(() => _error = 'Please choose your date of birth.');
      return;
    }
    await _run(() async {
      if (!isOldEnough(dob)) {
        await widget.discard();
        _tooYoung = true;
        return;
      }
      final next = await widget.accept(formatDob(dob));
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => next), (_) => false);
    });
  }

  void _toLogin() => Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);

  Future<void> _cancel() => _run(() async {
        await widget.discard();
        if (mounted) _toLogin();
      });

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        child: Scaffold(
          backgroundColor: AppTheme.white,
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _tooYoung ? _blocked() : _form()),
              ),
            ),
          ),
        ),
      );

  Widget _title(String text) => Text(text,
      style: GoogleFonts.poppins(
          fontSize: 24, fontWeight: FontWeight.w700, color: AppTheme.navyDark));

  Widget _body(String text) => Text(text,
      style: GoogleFonts.inter(
          fontSize: 15, height: 1.5, color: AppTheme.textMid));

  List<Widget> _blocked() => [
        _title('Sorry, you can\'t sign up'),
        const SizedBox(height: 8),
        _body(kTooYoungMessage),
        const SizedBox(height: 24),
        ElevatedButton(onPressed: _toLogin, child: const Text('Close')),
      ];

  List<Widget> _form() => [
        _title('What is your date of birth?'),
        const SizedBox(height: 8),
        _body('We ask everyone who creates a TEHCS account.'),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: _busy ? null : _pick,
          icon: const Icon(Icons.cake_outlined),
          label: Text(_dob == null ? 'Choose date' : formatDob(_dob!)),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!,
              style: GoogleFonts.inter(fontSize: 14, color: AppTheme.red)),
        ],
        const SizedBox(height: 20),
        ElevatedButton(
            onPressed: _busy ? null : _continue,
            child: Text(_busy ? 'Please wait…' : 'Continue')),
        TextButton(
            onPressed: _busy ? null : _cancel, child: const Text('Cancel')),
        const SizedBox(height: 12),
        LegalText(
          prefix: 'By continuing you agree to our',
          textAlign: TextAlign.center,
          linkColor: AppTheme.blue,
          style: GoogleFonts.inter(
              fontSize: 13, height: 1.5, color: AppTheme.textMid),
        ),
      ];
}
