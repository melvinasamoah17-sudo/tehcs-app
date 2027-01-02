import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'firebase_options.dart';
import 'theme/app_theme.dart';
import 'theme/dash_theme.dart';
import 'screens/splash_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/lock_screen.dart';
import 'services/app_lock.dart';
import 'services/call_service.dart';
import 'services/push_service.dart';
import 'services/session_control.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // UK formatting (dd/MM/yyyy, 24h clock, Monday-first calendars)
  Intl.defaultLocale = 'en_GB';
  await initializeDateFormatting('en_GB');

  // Lock to portrait
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Status bar style
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));

  String? firebaseError;
  try {
    debugPrint('Initializing Firebase Core...');
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    debugPrint('Firebase Core initialized successfully');
  } catch (e) {
    debugPrint('Firebase Core initialization error: $e');
    firebaseError = e.toString();
  }

  // The app was closed: sign out before the first screen if it was too long ago.
  if (firebaseError == null) {
    final expired = await SessionTimeout.returnedTooLate();
    if (expired && FirebaseAuth.instance.currentUser != null) {
      try {
        await FirebaseAuth.instance.signOut();
      } catch (e) {
        debugPrint('Auto sign-out failed: $e');
      }
    }
    // Still signed in: ask for a face or fingerprint check first.
    await AppLock.refreshSupport();
    if (FirebaseAuth.instance.currentUser != null) AppLock.lock();
  }

  await ThemeController.load(); // admin/staff day-night choice

  runApp(TEHCSApp(firebaseError: firebaseError));
}

// ── Global navigator key so we can navigate from outside widget tree ──
final _navigatorKey = GlobalKey<NavigatorState>();

class TEHCSApp extends StatefulWidget {
  final String? firebaseError;
  const TEHCSApp({super.key, this.firebaseError});

  @override
  State<TEHCSApp> createState() => _TEHCSAppState();
}

class _TEHCSAppState extends State<TEHCSApp> with WidgetsBindingObserver {
  Timer? _sessionTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Ring incoming voice/video calls anywhere in the app.
    if (widget.firebaseError == null) CallService.init(_navigatorKey);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sessionTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        // App left the foreground: save the time and start the countdown.
        // These states also fire on the way back in, so only start it once.
        SessionTimeout.markLeft();
        _sessionTimer ??= Timer(kAutoSignOutThreshold, _handleTimeout);
        break;

      case AppLifecycleState.resumed:
        // App came back: the phone may have paused the timer, so check the time.
        _sessionTimer?.cancel();
        _sessionTimer = null;
        _lockIfAway();
        SessionTimeout.returnedTooLate().then((expired) {
          if (expired) _handleTimeout();
        });
        break;

      case AppLifecycleState.detached:
        break;
    }
  }

  /// Away for a while, but not long enough to be signed out: lock the app.
  void _lockIfAway() {
    if (widget.firebaseError != null) return;
    final away = SessionTimeout.awaySoFar;
    if (away >= kAppLockThreshold &&
        away < kAutoSignOutThreshold &&
        !CallService.inCall &&
        FirebaseAuth.instance.currentUser != null) {
      AppLock.lock();
    }
    AppLock.refreshSupport(); // in case a screen lock was added or removed
  }

  /// Back must not move the screens hidden behind the lock.
  @override
  Future<bool> didPopRoute() async {
    if (!AppLockGate.covering) return false;
    SystemNavigator.pop();
    return true;
  }

  Future<void> _handleTimeout() async {
    // Only sign out if someone is actually signed in
    if (FirebaseAuth.instance.currentUser == null) return;
    // Never cut someone off mid-call.
    if (CallService.inCall) return;
    await _signOutToLogin();
  }

  Future<void> _signOutToLogin() async {
    await FirebaseAuth.instance.signOut();
    // Navigate to login, clearing the entire stack
    _navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
    AppLock.unlock();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ThemeController.changes,
      builder: (_, __) => MaterialApp(
        title: 'TEHCS',
        debugShowCheckedModeBanner: false,
        navigatorKey: _navigatorKey,
        scaffoldMessengerKey: PushService.messenger,
        builder: (_, child) =>
            AppLockGate(onSignOut: _signOutToLogin, child: child!),
        theme: AppTheme.theme,
        darkTheme: AppTheme.dark,
        themeMode: ThemeController.isDark ? ThemeMode.dark : ThemeMode.light,
        locale: const Locale('en', 'GB'),
        supportedLocales: const [Locale('en', 'GB')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: widget.firebaseError != null
            ? Scaffold(
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Text(
                      'Firebase Error: ${widget.firebaseError}\n\nPlease check your configuration.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              )
            : const SplashScreen(),
      ),
    );
  }
}
