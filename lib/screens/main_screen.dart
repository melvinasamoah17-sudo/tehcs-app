import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/bottom_nav.dart';
import '../services/push_service.dart';
import '../services/session_control.dart';
import '../theme/app_theme.dart';
import '../theme/dash_theme.dart';

// Customer screens
import 'home_screen.dart';
import 'services_screen.dart';
import 'bookings_screen.dart';
import 'chat_screen.dart';
import 'profile_screen.dart';

// Staff screens
import 'staff/staff_home_screen.dart';
import 'staff/staff_rota_screen.dart';
import 'staff/staff_jobs_screen.dart';
import 'staff/staff_chat_screen.dart';
import 'staff/staff_profile_screen.dart';

// Admin
import 'admin_panel.dart';

class MainScreen extends StatefulWidget {
  /// Pass role from login. Defaults to 'customer' for backward compatibility.
  final String role;
  const MainScreen({super.key, this.role = 'customer'});

  /// Lets other screens switch the bottom tab (customer: 0 Home, 1 Services,
  /// 2 Bookings, 3 Chat, 4 Profile).
  static final tab = ValueNotifier<int>(0);

  static bool get _chatReady =>
      FirebaseAuth.instance.currentUser?.emailVerified ?? false;

  /// Opens the Chat tab, which only exists once the email is verified.
  static void openChat(BuildContext context) {
    if (_chatReady) {
      tab.value = 3;
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Verify your email address to use chat.')));
    }
  }

  static void openAccount() => tab.value = _chatReady ? 4 : 3;

  /// When the customer last opened Chat (for the "new messages" count).
  static final chatSeenAt = ValueNotifier<DateTime?>(null);

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> with WidgetsBindingObserver {
  int      _index         = 0;
  bool     _emailVerified = FirebaseAuth.instance.currentUser?.emailVerified ?? false;

  // ── Role resolved from Firestore (in case of cold start) ──
  String   _role          = 'customer';
  bool     _roleLoaded    = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _role = widget.role;
    _open++;
    _syncTheme();
    ThemeController.changes.addListener(_recolour);
    MainScreen.tab.value = 0;
    MainScreen.tab.addListener(_onTabRequest);
    SharedPreferences.getInstance().then((p) {
      final ms = p.getInt(_chatSeenKey);
      if (ms != null && MainScreen.chatSeenAt.value == null) {
        MainScreen.chatSeenAt.value = DateTime.fromMillisecondsSinceEpoch(ms);
      }
    });

    // If admin redirect immediately
    if (_role == 'admin') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const AdminPanel()),
        );
      });
    } else {
      PushService.init(ask: _role == 'staff');
      _loadRole();
      _refreshVerification();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    MainScreen.tab.removeListener(_onTabRequest);
    ThemeController.changes.removeListener(_recolour);
    _open--;
    _syncTheme();
    super.dispose();
  }

  // ── Day / night ──
  static int _open = 0;

  /// A customer's day/night choice applies while this screen is open. Set
  /// after the frame, because the app root rebuilds when it changes.
  void _syncTheme() {
    final role = _role;
    WidgetsBinding.instance.addPostFrameCallback((_) =>
        ThemeController.customerSession.value = _open > 0 && role == 'customer');
    WidgetsBinding.instance.scheduleFrame();
  }

  /// Redraws everything in the new colours, keeping what the customer typed
  /// and where they had scrolled to.
  void _recolour() {
    void redraw(Element e) {
      e.markNeedsBuild();
      e.visitChildren(redraw);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) redraw(context as Element);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  // ── Load role from Firestore in case it wasn't passed ──
  Future<void> _loadRole() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) { setState(() => _roleLoaded = true); return; }
    try {
      // Check staff collection first
      final staffSnap = await FirebaseFirestore.instance
          .collection('staff').doc(uid).get();
      if (staffSnap.exists) {
        final r = staffSnap.data()?['role'] ?? 'staff';
        if (mounted) setState(() { _role = r; _roleLoaded = true; });
        _syncTheme();
        return;
      }
      // Otherwise customer
      if (mounted) setState(() { _role = 'customer'; _roleLoaded = true; });
    } catch (_) {
      if (mounted) setState(() { _role = widget.role; _roleLoaded = true; });
    }
  }

  // ── App lifecycle — re-check verification ──
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshVerification();
  }

  Future<void> _refreshVerification() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    await user.reload();
    final refreshed = FirebaseAuth.instance.currentUser;
    final verified  = refreshed?.emailVerified ?? false;
    if (mounted && verified != _emailVerified) {
      setState(() {
        _emailVerified = verified;
        if (!_emailVerified && _index >= _screens.length) {
          _index = 0;
        }
      });
    }
  }

  // ── SCREENS ──
  List<Widget> get _screens {
    if (_role == 'staff') {
      return const [
        StaffHomeScreen(),
        StaffRotaScreen(),
        StaffJobsScreen(),
        StaffChatScreen(),
        StaffProfileScreen(),
      ];
    }
    // Customer — hide chat until email verified (existing behaviour)
    return _emailVerified
      ? const [
          HomeScreen(),
          ServicesScreen(),
          BookingsScreen(),
          ChatScreen(),
          ProfileScreen(),
        ]
      : const [
          HomeScreen(),
          ServicesScreen(),
          BookingsScreen(),
          ProfileScreen(),
        ];
  }

  static const _chatSeenKey = 'chat_seen_at';

  void _onTabRequest() {
    if (mounted && MainScreen.tab.value != _index) _selectTab(MainScreen.tab.value);
  }

  void _selectTab(int i) {
    setState(() => _index = i);
    MainScreen.tab.value = i;
    final screens = _screens;
    if (_role != 'staff' && i < screens.length && screens[i] is ChatScreen) {
      final now = DateTime.now();
      MainScreen.chatSeenAt.value = now;
      SharedPreferences.getInstance()
          .then((p) => p.setInt(_chatSeenKey, now.millisecondsSinceEpoch));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Admin: show loader while redirecting
    if (_role == 'admin') {
      return const Scaffold(
        backgroundColor: AppTheme.navyDark,
        body: Center(child: CircularProgressIndicator(color: AppTheme.gold)),
      );
    }

    final screens  = _screens;
    final safeIdx  = _index < screens.length ? _index : 0;

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) {
        if (!didPop) handleGuardedBackPress(context);
      },
      child: Scaffold(
        body: IndexedStack(index: safeIdx, children: screens),
        bottomNavigationBar: BottomNav(
          currentIndex: safeIdx,
          showChat:     _role == 'staff' ? true : _emailVerified,
          role:         _role,
          onTap:        _selectTab,
        ),
      ),
    );
  }
}