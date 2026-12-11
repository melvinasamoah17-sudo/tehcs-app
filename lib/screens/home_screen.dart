import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';
import '../models/booking.dart';
import 'cleaning/cleaning_home_screen.dart';
import 'homecare/homecare_home_screen.dart';
import 'construction/construction_home_screen.dart';
import 'booking_screen.dart';
import 'services_screen.dart';
import 'package:intl/intl.dart';
import 'main_screen.dart';
import 'game/game_common.dart';
import 'game/games_hub_screen.dart';
import '../services/contact_helper.dart';
import '../widgets/review_sheet.dart';

IconData _divisionIcon(String id) => switch (id) {
      'cleaning' => Icons.cleaning_services,
      'homecare' => Icons.favorite,
      'medical' => Icons.medical_services,
      'nonmedical' => Icons.volunteer_activism,
      'construction' => Icons.construction,
      _ => Icons.star,
    };

String _divisionCategory(String id) => switch (id) {
      'cleaning' => 'Cleaning',
      'homecare' => 'Home Care',
      'medical' => 'Medical',
      'nonmedical' => 'Non-Medical',
      'construction' => 'Construction',
      _ => '',
    };

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  final _searchCtrl = TextEditingController();
  String _query = '';

  // ── Animation controllers ──
  late AnimationController _heroCtrl;
  late AnimationController _sheetCtrl;

  late Animation<double> _heroFade;
  late Animation<Offset> _heroSlide;
  late Animation<double> _sheetFade;
  late Animation<Offset> _sheetSlide;

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String get _firstName {
    final user = FirebaseAuth.instance.currentUser;
    final name = user?.displayName ?? user?.email?.split('@').first ?? 'there';
    return name.split(' ').first;
  }

  // ── Divisions ──
  final _divisions = [
    {
      'id': 'cleaning',
      'emoji': '🧹',
      'title': 'Cleaning Services',
      'subtitle': 'House · Office · Deep Clean · End of Tenancy',
      'color': const Color(0xFF1B4F72),
      'accent': const Color(0xFF2980B9),
      'services': [
        'Regular House Cleaning',
        'Deep Cleaning',
        'Office Cleaning',
        'End of Tenancy',
        'Carpet Cleaning',
        'Window Cleaning'
      ],
    },
    {
      'id': 'homecare',
      'emoji': '❤️',
      'title': 'Home Care',
      'subtitle': 'Personal Care · Senior Care · Live-in · Night Care',
      'color': const Color(0xFF6B1E3C),
      'accent': const Color(0xFFE63329),
      'services': [
        'Personal Care',
        'Senior Care',
        'Companionship',
        'Medication Reminders',
        'Live-in Care',
        'Night Care'
      ],
    },
    {
      'id': 'medical',
      'emoji': '🩺',
      'title': 'Medical Services',
      'subtitle': 'Doctors · Nursing · Wound Care · Therapy',
      'color': const Color(0xFF0B4A5E),
      'accent': const Color(0xFF0E8A9B),
      'services': [
        'Doctors & Healthcare Professionals',
        'Nursing Care',
        'Health Assessments & Monitoring',
        'Wound Care & Dressing',
        'Therapists & Psychologists',
        'Pharmacist Support & Medication Management'
      ],
    },
    {
      'id': 'nonmedical',
      'emoji': '🤝',
      'title': 'Non-Medical Services',
      'subtitle': 'Childcare · Errands · Delivery · Events · Moving',
      'color': const Color(0xFF3B2A6B),
      'accent': const Color(0xFF6C4BB5),
      'services': [
        'Childcare & Family Support',
        'Shopping & Errands',
        'Delivery & Transport',
        'Retail & Business Staffing',
        'Hospitality & Events',
        'Home & Lifestyle',
        'Moving & Assistance'
      ],
    },
    {
      'id': 'construction',
      'emoji': '🏗️',
      'title': 'Construction',
      'subtitle': 'Plumbing · Electrical · Building · Renovation',
      'color': const Color(0xFF1A3A1A),
      'accent': const Color(0xFF27AE60),
      'services': [
        'Plumbing',
        'Electrical Work',
        'Painting',
        'Building Work',
        'Carpentry',
        'Landscaping'
      ],
    },
  ];

  @override
  void initState() {
    super.initState();

    // Hero fade + slide
    _heroCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 700));
    _heroFade = CurvedAnimation(parent: _heroCtrl, curve: Curves.easeOut);
    _heroSlide = Tween<Offset>(begin: const Offset(0, -0.08), end: Offset.zero)
        .animate(
            CurvedAnimation(parent: _heroCtrl, curve: Curves.easeOutCubic));

    // White sheet slides up after the header
    _sheetCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 650));
    _sheetFade = CurvedAnimation(parent: _sheetCtrl, curve: Curves.easeOut);
    _sheetSlide = Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero)
        .animate(
            CurvedAnimation(parent: _sheetCtrl, curve: Curves.easeOutCubic));

    _heroCtrl.forward();
    Future.delayed(const Duration(milliseconds: 200), () {
      if (mounted) _sheetCtrl.forward();
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _heroCtrl.dispose();
    _sheetCtrl.dispose();
    super.dispose();
  }

  void _openDivision(Map<String, dynamic> div) {
    Widget screen;
    switch (div['id']) {
      case 'cleaning':
        screen = const CleaningHomeScreen();
        break;
      case 'homecare':
        screen = const HomecareHomeScreen();
        break;
      case 'construction':
        screen = const ConstructionHomeScreen();
        break;
      case 'medical':
        screen =
            const ServicesScreen(initialCategory: 'Medical', showBack: true);
        break;
      case 'nonmedical':
        screen = const ServicesScreen(
            initialCategory: 'Non-Medical', showBack: true);
        break;
      default:
        return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  Future<void> _call(String number) async {
    final uri = Uri.parse('tel:$number');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _whatsApp() async {
    final uri = Uri.parse('https://wa.me/233240699329');
    if (await canLaunchUrl(uri))
      await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      backgroundColor: AppTheme.navyDark,
      body: CustomScrollView(
        slivers: [
          // ── HERO + STATS (one navy gradient) ──
          SliverToBoxAdapter(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [AppTheme.navy, AppTheme.navyDark],
                ),
              ),
              child: Column(children: [
                SlideTransition(
                  position: _heroSlide,
                  child:
                      FadeTransition(opacity: _heroFade, child: _buildHero()),
                ),
                FadeTransition(opacity: _heroFade, child: _buildStats(uid)),
              ]),
            ),
          ),

          // ── WHITE SHEET ──
          SliverToBoxAdapter(
            child: Container(
              decoration: const BoxDecoration(
                color: AppTheme.offWhite,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              padding: const EdgeInsets.only(top: 6, bottom: 24),
              child: _query.isNotEmpty
                  ? _buildSearchResults()
                  : FadeTransition(
                      opacity: _sheetFade,
                      child: SlideTransition(
                        position: _sheetSlide,
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _sectionTitle('Our care divisions'),
                              _buildDivisionGrid(),
                              _sectionTitle('Next visit',
                                  action: 'See all',
                                  onAction: () => MainScreen.tab.value = 2),
                              if (uid != null) _buildNextVisit(uid),
                              const SizedBox(height: 16),
                              _buildQuickActions(),
                              _sectionTitle('Play & relax',
                                  action: 'All games',
                                  onAction: _openGames),
                              _buildGamesStrip(),
                              const SizedBox(height: 18),
                              const _AdCarousel(),
                              _sectionTitle('Recent bookings',
                                  action: 'View all',
                                  onAction: () => MainScreen.tab.value = 2),
                              if (uid != null) _buildRecentBookings(uid),
                              _buildHelpStrip(),
                            ]),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  void _openGames() => Navigator.push(
      context, MaterialPageRoute(builder: (_) => const GamesHubScreen()));

  Widget _sectionTitle(String title, {String? action, VoidCallback? onAction}) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 8, 10),
        child: Row(children: [
          Expanded(
            child: Text(title,
                style: GoogleFonts.poppins(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.navy)),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              child: Text(action,
                  style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.goldDark)),
            ),
        ]),
      );

  // ─────────────────────────────────────────
  // CARE DIVISIONS (2-column grid)
  // ─────────────────────────────────────────
  Widget _buildDivisionGrid() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: LayoutBuilder(builder: (_, c) {
        final w = (c.maxWidth - 12) / 2;
        return Wrap(spacing: 12, runSpacing: 12, children: [
          for (var i = 0; i < _divisions.length; i++)
            SizedBox(
              // The odd last card spans the full width.
              width: i == _divisions.length - 1 && _divisions.length.isOdd
                  ? c.maxWidth
                  : w,
              child: _DivisionTile(
                division: _divisions[i],
                onTap: () => _openDivision(_divisions[i]),
              ),
            ),
        ]);
      }),
    );
  }

  // ─────────────────────────────────────────
  // NEXT VISIT
  // ─────────────────────────────────────────
  static DateTime? _visitDate(Booking b) {
    final p = b.date.split('/');
    if (p.length != 3) return null;
    final d = int.tryParse(p[0]), m = int.tryParse(p[1]), y = int.tryParse(p[2]);
    if (d == null || m == null || y == null) return null;
    return DateTime(y, m, d);
  }

  Widget _buildNextVisit(String uid) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('bookings')
          .where('uid', isEqualTo: uid)
          .snapshots(),
      builder: (_, snap) {
        final today = DateUtils.dateOnly(DateTime.now());
        final open = (snap.data?.docs ?? [])
            .map(Booking.fromFirestore)
            .where((b) => b.status == 'pending' || b.status == 'active')
            .toList();
        // Soonest dated visit from today on; otherwise the newest open one.
        final dated = open
            .where((b) => !(_visitDate(b)?.isBefore(today) ?? true))
            .toList()
          ..sort((a, b) => _visitDate(a)!.compareTo(_visitDate(b)!));
        final next = dated.firstOrNull ??
            (open
                  ..sort((a, b) => (b.createdAt ?? DateTime(0))
                      .compareTo(a.createdAt ?? DateTime(0))))
                .firstOrNull;

        if (next == null) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _whiteCard(
              child: Row(children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                      color: AppTheme.gold.withValues(alpha: .15),
                      borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.event_available_rounded,
                      color: AppTheme.goldDark),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('No upcoming visits',
                            style: GoogleFonts.poppins(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.navy)),
                        Text('Book a service and it will show here.',
                            style: GoogleFonts.inter(
                                fontSize: 12.5, color: AppTheme.textMid)),
                      ]),
                ),
              ]),
            ),
          );
        }

        final when = _visitDate(next);
        final active = next.status == 'active';
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _whiteCard(
            child: Column(children: [
              Row(children: [
                Container(
                  width: 56,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                      color: AppTheme.gold,
                      borderRadius: BorderRadius.circular(14)),
                  child: Column(children: [
                    Text(
                        when == null
                            ? 'TBD'
                            : DateFormat('MMM').format(when).toUpperCase(),
                        style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.navyDark)),
                    Text(when == null ? '–' : '${when.day}',
                        style: GoogleFonts.poppins(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: AppTheme.navyDark,
                            height: 1.1)),
                  ]),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(next.service,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.navy)),
                        Text(
                            [
                              if (when != null) DateFormat('EEE').format(when),
                              next.time.isEmpty ? 'Time TBD' : next.time,
                              if (next.category.isNotEmpty) next.category,
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                                fontSize: 12.5, color: AppTheme.textMid)),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: (active ? AppTheme.green : AppTheme.gold)
                                .withValues(alpha: .14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(active ? 'Confirmed' : 'Pending',
                              style: GoogleFonts.inter(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: active
                                      ? AppTheme.green
                                      : AppTheme.goldDark)),
                        ),
                      ]),
                ),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => MainScreen.tab.value = 2,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.navy,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                    child: Text('View booking',
                        style: GoogleFonts.poppins(
                            fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => MainScreen.tab.value = 3,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.navy,
                      side: const BorderSide(color: AppTheme.border),
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                    child: Text('Message',
                        style: GoogleFonts.poppins(
                            fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
                ),
              ]),
            ]),
          ),
        );
      },
    );
  }

  Widget _whiteCard({required Widget child}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: .05),
                blurRadius: 14,
                offset: const Offset(0, 5))
          ],
        ),
        child: child,
      );

  // ─────────────────────────────────────────
  // QUICK ACTIONS
  // ─────────────────────────────────────────
  Widget _buildQuickActions() {
    final actions = [
      (Icons.calendar_month_rounded, 'Book', () => MainScreen.tab.value = 1),
      (Icons.chat_bubble_outline_rounded, 'Chat', () => MainScreen.tab.value = 3),
      (Icons.phone_outlined, 'Call', () => ContactHelper.callOffice(context)),
      (Icons.star_outline_rounded, 'Rate us', () => showReviewSheet(context)),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(children: [
        for (var i = 0; i < actions.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: GestureDetector(
              onTap: actions[i].$3,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: i == 0 ? AppTheme.navy : AppTheme.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withValues(alpha: .04),
                        blurRadius: 10,
                        offset: const Offset(0, 4))
                  ],
                ),
                child: Column(children: [
                  Icon(actions[i].$1,
                      size: 22,
                      color: i == 0 ? AppTheme.gold : AppTheme.navy),
                  const SizedBox(height: 6),
                  Text(actions[i].$2,
                      style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: i == 0 ? Colors.white : AppTheme.navy)),
                ]),
              ),
            ),
          ),
        ],
      ]),
    );
  }

  // ─────────────────────────────────────────
  // GAMES
  // ─────────────────────────────────────────
  Widget _buildGamesStrip() {
    return SizedBox(
      height: 132,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: allGames.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final g = allGames[i];
          return SizedBox(
            width: 158,
            child: _EngageCard(
              icon: g.icon,
              title: g.title,
              subtitle: g.tagline,
              colors: g.colors,
              onTap: () => openGame(context, g),
            ),
          );
        },
      ),
    );
  }

  // ─────────────────────────────────────────
  // HERO
  // ─────────────────────────────────────────
  Widget _buildHero() {
    return Container(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Top row
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Row(children: [
                // Logo
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.asset(
                    'assets/images/tehcs.jpg',
                    width: 36,
                    height: 36,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                          color: AppTheme.gold,
                          borderRadius: BorderRadius.circular(8)),
                      child: Center(
                          child: Text('T',
                              style: GoogleFonts.poppins(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  color: AppTheme.navyDark))),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('TEHCS',
                      style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.white,
                          letterSpacing: 1)),
                  Text('Home Care Service',
                      style: GoogleFonts.poppins(
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.gold,
                          letterSpacing: 0.8)),
                ]),
              ]),
              // Notification bell
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                    color: Colors.white.withOpacity(.1),
                    borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.notifications_outlined,
                    color: Colors.white70, size: 20),
              ),
            ]),
            const SizedBox(height: 22),

            // Greeting
            Text('$_greeting,',
                style: GoogleFonts.inter(
                    fontSize: 13,
                    color: Colors.white60,
                    fontWeight: FontWeight.w300)),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(
                _firstName,
                style: GoogleFonts.poppins(
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.white,
                    letterSpacing: 0.5),
              ),
              const SizedBox(width: 8),
              // Animated waving hand
              _WavingHand(),
            ]),
            const SizedBox(height: 16),

            // Search bar
            Container(
              height: 46,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(.1),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: Colors.white.withOpacity(.13)),
              ),
              child: TextField(
                controller: _searchCtrl,
                style: GoogleFonts.inter(color: Colors.white, fontSize: 14),
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Search services...',
                  hintStyle:
                      GoogleFonts.inter(color: Colors.white38, fontSize: 14),
                  prefixIcon:
                      const Icon(Icons.search, color: Colors.white38, size: 20),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close,
                              color: Colors.white38, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // STATS
  // ─────────────────────────────────────────
  Widget _buildStats(String? uid) {
    final db = FirebaseFirestore.instance;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: StreamBuilder<QuerySnapshot>(
        stream: uid == null
            ? null
            : db.collection('bookings').where('uid', isEqualTo: uid).snapshots(),
        builder: (_, bSnap) {
          final upcoming = (bSnap.data?.docs ?? []).where((d) {
            final st = (d.data() as Map)['status'];
            return st == 'pending' || st == 'active';
          }).length;
          return StreamBuilder<QuerySnapshot>(
            stream: uid == null
                ? null
                : db.collection('chats').where('uid', isEqualTo: uid).snapshots(),
            builder: (_, cSnap) => ValueListenableBuilder<DateTime?>(
              valueListenable: MainScreen.chatSeenAt,
              builder: (_, seen, __) {
                // Replies from TEHCS since the customer last opened Chat.
                final unread = (cSnap.data?.docs ?? []).where((d) {
                  final m = d.data() as Map;
                  if (m['from'] == 'client') return false;
                  final at = (m['createdAt'] as Timestamp?)?.toDate();
                  return at != null && (seen == null || at.isAfter(seen));
                }).length;
                return Row(children: [
                  _HeaderStat(
                      value: '${_divisions.length}',
                      label: 'Services',
                      onTap: () => MainScreen.tab.value = 1),
                  const SizedBox(width: 10),
                  _HeaderStat(
                      value: '$upcoming',
                      label: 'Upcoming',
                      onTap: () => MainScreen.tab.value = 2),
                  const SizedBox(width: 10),
                  _HeaderStat(
                      value: '$unread',
                      label: unread == 1 ? 'New message' : 'New messages',
                      highlight: unread > 0,
                      onTap: () => MainScreen.tab.value = 3),
                ]);
              },
            ),
          );
        },
      ),
    );
  }

  // ─────────────────────────────────────────
  // SEARCH RESULTS
  // ─────────────────────────────────────────
  Widget _buildSearchResults() {
    final allServices = _divisions
        .expand((d) => (d['services'] as List<String>).map((s) => {
              'name': s,
              'division': d['id'],
              'emoji': d['emoji'],
              'icon': _divisionIcon(d['id'] as String),
              'color': d['accent']
            }))
        .where((s) =>
            (s['name'] as String).toLowerCase().contains(_query.toLowerCase()))
        .toList();

    if (allServices.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Column(children: [
          const Icon(Icons.search_off_rounded,
              size: 40, color: AppTheme.textMute),
          const SizedBox(height: 12),
          Text(
            'No services found for "$_query"',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(fontSize: 14, color: AppTheme.textMute),
          ),
        ]),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          '${allServices.length} result${allServices.length != 1 ? 's' : ''} for "$_query"',
          style: GoogleFonts.poppins(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.textMute,
              letterSpacing: 0.5),
        ),
        const SizedBox(height: 12),
        ...allServices.map((s) => _SearchResultTile(
              name: s['name'] as String,
              icon: s['icon'] as IconData,
              color: s['color'] as Color,
              onTap: () {
                Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => BookingScreen(
                          service: s['name'] as String,
                          icon: s['emoji'] as String,
                          category: _divisionCategory(s['division'] as String)),
                    ));
              },
            )),
      ]),
    );
  }

  // ─────────────────────────────────────────
  // RECENT BOOKINGS
  // ─────────────────────────────────────────
  Widget _buildRecentBookings(String uid) {
    // Use a simple single-field query (no orderBy) to avoid composite index.
    // Sort client-side and take top 3.
    final stream = FirebaseFirestore.instance
        .collection('bookings')
        .where('uid', isEqualTo: uid)
        .snapshots()
        .map((s) {
      final list = s.docs.map(Booking.fromFirestore).toList();
      list.sort((a, b) {
        final ta = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final tb = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return tb.compareTo(ta);
      });
      return list.take(3).toList();
    });

    return StreamBuilder<List<Booking>>(
      stream: stream,
      builder: (_, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(
                child: CircularProgressIndicator(
                    color: AppTheme.navy, strokeWidth: 2)),
          );
        }
        final bookings = snap.data ?? [];
        if (bookings.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.border),
              ),
              child: Column(children: [
                const Icon(Icons.assignment_outlined,
                    size: 32, color: AppTheme.textMute),
                const SizedBox(height: 10),
                Text('No bookings yet',
                    style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textMute)),
                const SizedBox(height: 4),
                Text('Tap a service above to get started',
                    style: GoogleFonts.inter(
                        fontSize: 12,
                        color: AppTheme.textMute,
                        fontWeight: FontWeight.w300)),
              ]),
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: bookings.map((b) => _BookingTile(booking: b)).toList(),
          ),
        );
      },
    );
  }

  // ─────────────────────────────────────────
  // HELP STRIP
  // ─────────────────────────────────────────
  Widget _buildHelpStrip() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.navyDark,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text('NEED HELP?',
                    style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.white,
                        letterSpacing: 1)),
                const SizedBox(height: 2),
                Text('We\'re available 24/7',
                    style: GoogleFonts.inter(
                        fontSize: 12,
                        color: Colors.white38,
                        fontWeight: FontWeight.w300)),
              ])),
          _PulseCircleBtn(
              icon: Icons.phone,
              color: AppTheme.gold,
              onTap: () => _call('+233505108071')),
          const SizedBox(width: 8),
          _CircleBtn(
              icon: Icons.phone,
              color: const Color(0xFF3B82F6),
              onTap: () => _call('+447448468070')),
          const SizedBox(width: 8),
          _CircleBtn(
              icon: Icons.chat,
              color: const Color(0xFF25D366),
              onTap: _whatsApp),
        ]),
      ),
    );
  }
}

// ══════════════════════════════════════════
// ENGAGE CARD (game / rate us)
// ══════════════════════════════════════════
class _EngageCard extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final List<Color> colors;
  final VoidCallback onTap;
  const _EngageCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 116,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                  color: colors.last.withValues(alpha: .3),
                  blurRadius: 12,
                  offset: const Offset(0, 5))
            ],
          ),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .18),
                      borderRadius: BorderRadius.circular(10)),
                  child: Icon(icon, color: Colors.white, size: 22),
                ),
                const Spacer(),
                Text(title,
                    style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Colors.white)),
                Text(subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                        fontSize: 11.5, color: Colors.white70)),
              ]),
        ),
      );
}

// ══════════════════════════════════════════
// WAVING HAND (animated)
// ══════════════════════════════════════════
class _WavingHand extends StatefulWidget {
  @override
  State<_WavingHand> createState() => _WavingHandState();
}

class _WavingHandState extends State<_WavingHand>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _rotation;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 700));
    _rotation = TweenSequence([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 0.35), weight: 25),
      TweenSequenceItem(tween: Tween(begin: 0.35, end: -0.15), weight: 25),
      TweenSequenceItem(tween: Tween(begin: -0.15, end: 0.25), weight: 25),
      TweenSequenceItem(tween: Tween(begin: 0.25, end: 0.0), weight: 25),
    ]).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));

    // Play once after a short delay, then repeat every 4s
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted) {
        _ctrl.forward().then((_) {
          if (mounted) {
            Timer.periodic(const Duration(seconds: 4), (t) {
              if (!mounted) {
                t.cancel();
                return;
              }
              _ctrl.reset();
              _ctrl.forward();
            });
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _rotation,
        builder: (_, child) => Transform.rotate(
          angle: _rotation.value,
          alignment: Alignment.bottomCenter,
          child: child,
        ),
        child: const Icon(Icons.waving_hand_rounded,
            color: AppTheme.gold, size: 24),
      );
}

// ══════════════════════════════════════════
// SEARCH RESULT TILE
// ══════════════════════════════════════════
class _SearchResultTile extends StatelessWidget {
  final String name;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _SearchResultTile(
      {required this.name,
      required this.icon,
      required this.color,
      required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.border),
          ),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                  color: color.withOpacity(.1),
                  borderRadius: BorderRadius.circular(10)),
              child: Center(child: Icon(icon, size: 20, color: color)),
            ),
            const SizedBox(width: 12),
            Expanded(
                child: Text(name,
                    style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.navy,
                        letterSpacing: 0.3))),
            const Icon(Icons.arrow_forward_ios_rounded,
                size: 14, color: AppTheme.textMute),
          ]),
        ),
      );
}

// ══════════════════════════════════════════
// BOOKING TILE
// ══════════════════════════════════════════
class _BookingTile extends StatelessWidget {
  final Booking booking;
  const _BookingTile({required this.booking});

  Color get _statusColor => switch (booking.status) {
        'active' => AppTheme.green,
        'complete' => AppTheme.navy,
        _ => AppTheme.goldDark,
      };

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.border),
        ),
        child: Row(children: [
          Text(booking.icon, style: const TextStyle(fontSize: 24)),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(
                  booking.service,
                  style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.navy,
                      letterSpacing: 0.3),
                ),
                const SizedBox(height: 3),
                Text(
                  '${booking.date}  •  ${booking.time}',
                  style: GoogleFonts.inter(
                      fontSize: 12,
                      color: AppTheme.textMute,
                      fontWeight: FontWeight.w300),
                ),
              ])),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _statusColor.withOpacity(.1),
              borderRadius: BorderRadius.circular(100),
            ),
            child: Text(
              booking.status.toUpperCase(),
              style: GoogleFonts.poppins(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: _statusColor,
                  letterSpacing: 0.5),
            ),
          ),
        ]),
      );
}

// ══════════════════════════════════════════
// AD CAROUSEL
// ══════════════════════════════════════════
class _AdCarousel extends StatefulWidget {
  const _AdCarousel();
  @override
  State<_AdCarousel> createState() => _AdCarouselState();
}

class _AdCarouselState extends State<_AdCarousel> {
  static const _images = [
    'assets/images/ad_1.jpg',
    'assets/images/ad_2.jpg',
    'assets/images/ad_3.jpg',
    'assets/images/ad_4.jpg',
    'assets/images/ad_5.jpg',
    'assets/images/ad_6.jpg',
    'assets/images/ad_7.jpg',
    'assets/images/ad_8.jpg',
  ];

  late final PageController _pageCtrl;
  Timer? _timer;
  int _current = 0;

  @override
  void initState() {
    super.initState();
    _pageCtrl = PageController();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted) return;
      final next = (_current + 1) % _images.length;
      _pageCtrl.animateToPage(
        next,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(children: [
        // ── Slide area ──
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 190,
            child: PageView.builder(
              controller: _pageCtrl,
              itemCount: _images.length,
              onPageChanged: (i) => setState(() => _current = i),
              itemBuilder: (_, i) => Image.asset(
                _images[i],
                fit: BoxFit.cover,
                width: double.infinity,
                errorBuilder: (_, __, ___) => Container(
                  color: AppTheme.navyDark,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.image_outlined,
                            color: Colors.white24, size: 40),
                        const SizedBox(height: 8),
                        Text(
                          'TEHCS',
                          style: GoogleFonts.poppins(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: AppTheme.gold,
                              letterSpacing: 2),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        // ── Dot indicator ──
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(
            _images.length,
            (i) => AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: _current == i ? 20 : 7,
              height: 7,
              decoration: BoxDecoration(
                color: _current == i
                    ? AppTheme.gold
                    : Colors.grey.withOpacity(.35),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

// ══════════════════════════════════════════
// CIRCLE BUTTON (static)
// ══════════════════════════════════════════
class _CircleBtn extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _CircleBtn(
      {required this.icon, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Center(child: Icon(icon, size: 18, color: Colors.white)),
        ),
      );
}

// ══════════════════════════════════════════
// PULSE CIRCLE BUTTON (for phone — gold)
// ══════════════════════════════════════════
class _PulseCircleBtn extends StatefulWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _PulseCircleBtn(
      {required this.icon, required this.color, required this.onTap});
  @override
  State<_PulseCircleBtn> createState() => _PulseCircleBtnState();
}

class _PulseCircleBtnState extends State<_PulseCircleBtn>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1200))
      ..repeat(reverse: true);
    _pulse = Tween<double>(begin: 1.0, end: 1.18)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (_, child) =>
              Transform.scale(scale: _pulse.value, child: child),
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: widget.color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: widget.color.withOpacity(0.4),
                  blurRadius: 10,
                  spreadRadius: 2,
                ),
              ],
            ),
            child:
                Center(child: Icon(widget.icon, size: 18, color: Colors.white)),
          ),
        ),
      );
}

// ══════════════════════════════════════════
// HEADER STAT (Services / Upcoming / New messages)
// ══════════════════════════════════════════
class _HeaderStat extends StatelessWidget {
  final String value, label;
  final bool highlight;
  final VoidCallback onTap;
  const _HeaderStat(
      {required this.value,
      required this.label,
      required this.onTap,
      this.highlight = false});

  @override
  Widget build(BuildContext context) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
            decoration: BoxDecoration(
              color: highlight
                  ? AppTheme.gold.withValues(alpha: .18)
                  : Colors.white.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: highlight
                      ? AppTheme.gold.withValues(alpha: .5)
                      : Colors.white.withValues(alpha: .1)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(value,
                  style: GoogleFonts.poppins(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.gold,
                      height: 1.1)),
              const SizedBox(height: 2),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                      fontSize: 11.5, color: Colors.white70)),
            ]),
          ),
        ),
      );
}

// ══════════════════════════════════════════
// DIVISION TILE (compact card in the 2-column grid)
// ══════════════════════════════════════════
class _DivisionTile extends StatelessWidget {
  final Map<String, dynamic> division;
  final VoidCallback onTap;
  const _DivisionTile({required this.division, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final accent = division['accent'] as Color;
    final subtitle = (division['subtitle'] as String).replaceAll(' · ', ', ');
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 132,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: .05),
                blurRadius: 14,
                offset: const Offset(0, 5))
          ],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(_divisionIcon(division['id'] as String),
                  color: accent, size: 20),
            ),
            const Spacer(),
            Icon(Icons.arrow_forward_rounded,
                size: 18, color: AppTheme.textMute),
          ]),
          const Spacer(),
          Text(division['title'] as String,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.navy)),
          const SizedBox(height: 2),
          Text(subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                  fontSize: 11.5, color: AppTheme.textMid, height: 1.25)),
        ]),
      ),
    );
  }
}
