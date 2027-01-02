import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';
import '../theme/dash_theme.dart';
import '../models/booking.dart';
import 'cleaning/cleaning_home_screen.dart';
import 'delivery/delivery_home_screen.dart';
import 'homecare/homecare_home_screen.dart';
import 'fashion/fashion_home_screen.dart';
import 'fashion/fashion_orders_screen.dart';
import 'fashion/fashion_widgets.dart';
import 'beauty/beauty_home_screen.dart';
import 'laundry/laundry_home_screen.dart';
import 'construction/construction_home_screen.dart';
import 'construction/quote_sheet.dart';
import 'booking_screen.dart';
import 'services_screen.dart';
import '../services/market_service.dart';
import 'market/market_home_screen.dart';
import 'market/market_widgets.dart' show kMarketColor;
import 'stays/stay_widgets.dart' show kStayColor;
import 'stays/stays_home_screen.dart';
import 'store/store_screen.dart';
import 'package:intl/intl.dart';
import 'main_screen.dart';
import 'game/game_common.dart';
import 'game/games_hub_screen.dart';
import '../services/added_services.dart';
import '../services/contact_helper.dart';
import '../services/customer_notices.dart';
import '../services/region_service.dart';
import '../services/fashion_service.dart';
import '../services/stay_service.dart';
import '../services/store_service.dart';
import '../widgets/customer_notification_bell.dart';
import '../widgets/dashboard_widgets.dart' show NightModeSwitch;
import '../widgets/region_picker.dart';
import '../widgets/review_sheet.dart';

IconData _divisionIcon(String id) => switch (id) {
      'cleaning' => Icons.cleaning_services,
      'laundry' => Icons.local_laundry_service,
      'delivery' => Icons.local_shipping,
      'beauty' => Icons.face_retouching_natural,
      'homecare' => Icons.favorite,
      'medical' => Icons.medical_services,
      'nonmedical' => Icons.volunteer_activism,
      'construction' => Icons.construction,
      'fashion' => Icons.checkroom_rounded,
      'store' => Icons.storefront_rounded,
      _ => Icons.star,
    };

String _divisionCategory(String id) => switch (id) {
      'cleaning' => 'Cleaning',
      'laundry' => 'Laundry',
      'delivery' => 'Delivery',
      'beauty' => 'Beauty Care',
      'homecare' => 'Home Care',
      'medical' => 'Medical',
      'nonmedical' => 'Non-Medical',
      'construction' => 'Construction',
      'fashion' => 'Fashion',
      'store' => 'Store',
      _ => '',
    };

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  // One live query per place that shows it.
  Stream<QuerySnapshot>? _statChats, _statBookings;

  /// Announcements and login welcomes shown under the bell.
  CustomerNotices? _notices;

  /// TEHCS Stays shows only after the admin switched it on.
  StaySettings _stays = const StaySettings();
  StreamSubscription<StaySettings>? _staysFeed;

  /// The same for Twitch African Market.
  bool _market = false, _marketOrders = false;
  StreamSubscription<MarketSettings>? _marketFeed;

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
      'photo': 'assets/images/ad_5.jpg',
      'crop': const Alignment(0, -.75),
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
      'id': 'laundry',
      'photo': 'assets/images/laundry.jpg',
      'crop': Alignment.topCenter,
      'emoji': '🧺',
      'title': 'Twitch Empire Laundry',
      'subtitle': 'Washing · Ironing · Bedding · Collected and delivered',
      'color': const Color(0xFF7A3508),
      'accent': kLaundryColor,
      'services': [for (final s in laundryServices) s['name']!],
    },
    {
      'id': 'delivery',
      'photo': 'assets/images/delivery_rider.jpg',
      'crop': Alignment.topCenter,
      'emoji': '🚚',
      'title': 'Delivery & Mobility',
      'subtitle': 'Motorbike delivery · Car and taxi · Van hire and moving',
      'color': const Color(0xFF0B3B5C),
      'accent': kDeliveryColor,
      'services': [for (final s in deliveryServices) s['name']!],
    },
    {
      'id': 'beauty',
      'photo': 'assets/images/services/braiding.jpg',
      'crop': const Alignment(0, -.3),
      'emoji': '💄',
      'title': 'TEHCS Beauty Care',
      'subtitle': 'Hair · Barbering · Makeup · Nails · Facials at home',
      'color': const Color(0xFF4A1048),
      'accent': kBeautyColor,
      'services': [for (final s in beautyServices) s['name']!],
    },
    {
      'id': 'homecare',
      'photo': 'assets/images/ad_3.jpg',
      'crop': const Alignment(0, -.65),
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
      'photo': 'assets/images/services/nurse.jpg',
      'crop': const Alignment(0, -.6),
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
      'photo': 'assets/images/services/shopper.jpg',
      'crop': const Alignment(0, -.7),
      'emoji': '🤝',
      'title': 'Non-Medical Services',
      'subtitle': 'Childcare · Errands · Events · Moving',
      'color': const Color(0xFF3B2A6B),
      'accent': const Color(0xFF6C4BB5),
      'services': [
        'Childcare & Family Support',
        'Shopping & Errands',
        'Retail & Business Staffing',
        'Hospitality & Events',
        'Home & Lifestyle',
        'Moving & Assistance'
      ],
    },
    {
      'id': 'construction',
      'photo': 'assets/images/ad_4.jpg',
      'crop': const Alignment(0, -.4),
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
    {
      'id': 'fashion',
      'photo': 'assets/images/fashion.jpg',
      'crop': Alignment.center,
      'emoji': '👗',
      'title': 'TEHCS Fashion & Style',
      'subtitle': 'Clothes · Shoes · Wigs · Custom wear',
      'color': const Color(0xFF500724),
      'accent': kFashionColor,
      'services': <String>[], // a shop: nothing to book
    },
    {
      'id': 'store',
      'title': 'Twitchempire Store',
      'subtitle': 'Cereals · Rice · Canned foods · Drinks',
      'emoji': '🛒',
      'color': const Color(0xFF5C4108),
      'accent': AppTheme.goldDark,
      'services': <String>[], // products come from the store itself
    },
  ];

  @override
  void initState() {
    super.initState();
    AddedServices.list.addListener(_refresh);

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final uid = user.uid;
    AddedServices.start();
    _notices = CustomerNotices.forUser(user, _firstName)..start();
    _staysFeed = StayService.instance.settings().listen((s) {
      if (mounted) setState(() => _stays = s);
    });
    _marketFeed = MarketService.instance.settings().listen((s) {
      if (mounted) setState(() => _market = s.open);
    });
    MarketService.instance.hasOrders().then((yes) {
      if (mounted) setState(() => _marketOrders = yes);
    });
    final db = FirebaseFirestore.instance;
    _statChats = db.collection('chats').where('uid', isEqualTo: uid).snapshots();
    _statBookings =
        db.collection('bookings').where('uid', isEqualTo: uid).snapshots();
  }

  @override
  void dispose() {
    AddedServices.list.removeListener(_refresh);
    _searchCtrl.dispose();
    _notices?.dispose();
    _staysFeed?.cancel();
    _marketFeed?.cancel();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _openDivision(Map<String, dynamic> div) {
    Widget screen;
    switch (div['id']) {
      case 'cleaning':
        screen = const CleaningHomeScreen();
        break;
      case 'laundry':
        screen = const LaundryHomeScreen();
        break;
      case 'delivery':
        screen = const DeliveryHomeScreen();
        break;
      case 'beauty':
        screen = const BeautyHomeScreen();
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
      case 'fashion':
        openFashion(context);
        return;
      case 'store':
        openStore(context);
        return;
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

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (ThemeController.isDark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark)
          .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: Dash.plain,
        drawer: _buildMenu(),
        body: SafeArea(
          bottom: false,
          child: Column(children: [
            _buildTopBar(uid),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 24),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildGreeting(),
                      _buildSearchBar(),
                      if (_query.isNotEmpty)
                        _buildSearchResults()
                      else ...[
                        _AdCarousel(onOpen: _openById),
                        _sectionTitle('Categories',
                            action: 'View all',
                            onAction: () => MainScreen.tab.value = 1),
                        ValueListenableBuilder(
                          valueListenable: StoreService.instance.products,
                          builder: (_, __, ___) => _buildCategoryGrid(),
                        ),
                        _sectionTitle('Top services',
                            action: 'View all',
                            onAction: () => MainScreen.tab.value = 1),
                        _buildTopServices(),
                        _sectionTitle('New in the store',
                            action: 'Shop now',
                            onAction: () => openStore(context)),
                        const StoreHomeStrip(),
                        const SizedBox(height: 20),
                        _buildStats(uid),
                        if (uid != null) ...[
                          _sectionTitle('Next visit',
                              action: 'See all',
                              onAction: () => MainScreen.tab.value = 2),
                          _buildNextVisit(uid),
                        ],
                        const SizedBox(height: 16),
                        _buildQuickActions(),
                        _sectionTitle('Play & relax',
                            action: 'All games', onAction: _openGames),
                        _buildGamesStrip(),
                        if (uid != null) ...[
                          _sectionTitle('Recent bookings',
                              action: 'View all',
                              onAction: () => MainScreen.tab.value = 2),
                          _buildRecentBookings(uid),
                        ],
                        _buildHelpStrip(),
                      ],
                    ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  void _openGames() => Navigator.push(
      context, MaterialPageRoute(builder: (_) => const GamesHubScreen()));

  void _openById(String id) =>
      _openDivision(_divisions.firstWhere((d) => d['id'] == id));

  Widget _sectionTitle(String title, {String? action, VoidCallback? onAction}) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 8, 8),
        child: Row(children: [
          Expanded(
            child: Text(title,
                style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Dash.text)),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(foregroundColor: Dash.blue),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(action,
                    style: GoogleFonts.inter(
                        fontSize: 14, fontWeight: FontWeight.w600)),
                const SizedBox(width: 4),
                const Icon(Icons.arrow_forward_rounded, size: 17),
              ]),
            ),
        ]),
      );

  // ─────────────────────────────────────────
  // TOP BAR: menu, country, notifications
  // ─────────────────────────────────────────
  Widget _buildTopBar(String? uid) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
        child: Row(children: [
          Builder(
            builder: (ctx) => IconButton(
              tooltip: 'Menu',
              icon: Icon(Icons.notes_rounded,
                  size: 28, color: Dash.text),
              onPressed: () => Scaffold.of(ctx).openDrawer(),
            ),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: ValueListenableBuilder(
                valueListenable: RegionService.notifier,
                builder: (_, region, __) => TextButton(
                  onPressed: () => showRegionPicker(context),
                  style: TextButton.styleFrom(
                      foregroundColor: Dash.text,
                      padding: const EdgeInsets.symmetric(horizontal: 8)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.location_on_outlined, size: 19),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(region.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                              fontSize: 15, fontWeight: FontWeight.w600)),
                    ),
                    const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                  ]),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: ThemeController.isDark
                ? 'Switch to day mode'
                : 'Switch to night mode',
            icon: Icon(
                ThemeController.isDark
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined,
                size: 25,
                color: Dash.text),
            onPressed: ThemeController.toggle,
          ),
          CustomerNotificationBell(notices: _notices),
        ]),
      );

  /// Counts replies from TEHCS since the customer last opened Chat.
  Widget _unreadBuilder(
          Stream<QuerySnapshot>? chats, Widget Function(int unread) builder) =>
      StreamBuilder<QuerySnapshot>(
        stream: chats,
        builder: (_, snap) => ValueListenableBuilder<DateTime?>(
          valueListenable: MainScreen.chatSeenAt,
          builder: (_, seen, __) => builder((snap.data?.docs ?? []).where((d) {
            final m = d.data() as Map;
            if (m['from'] == 'client') return false;
            final at = (m['createdAt'] as Timestamp?)?.toDate();
            return at != null && (seen == null || at.isAfter(seen));
          }).length),
        ),
      );

  Widget _buildMenu() {
    Widget item(IconData icon, String label, VoidCallback onTap) => Builder(
          builder: (ctx) => ListTile(
            leading: Icon(icon, color: Dash.accent),
            title: Text(label,
                style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Dash.text)),
            onTap: () {
              Scaffold.of(ctx).closeDrawer();
              onTap();
            },
          ),
        );
    return Drawer(
      backgroundColor: Dash.plain,
      child: SafeArea(
        child: ListView(padding: const EdgeInsets.all(8), children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.asset('assets/images/tehcs.jpg',
                    width: 48, height: 48, fit: BoxFit.cover),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('TEHCS',
                          style: GoogleFonts.poppins(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: Dash.text)),
                      Text('Home Care Service',
                          style: GoogleFonts.inter(
                              fontSize: 13, color: Dash.textMid)),
                    ]),
              ),
            ]),
          ),
          item(Icons.grid_view_outlined, 'Categories',
              () => MainScreen.tab.value = 1),
          item(Icons.assignment_outlined, 'Bookings',
              () => MainScreen.tab.value = 2),
          item(Icons.chat_bubble_outline_rounded, 'Chat',
              () => MainScreen.openChat(context)),
          item(Icons.request_quote_outlined, 'Request a quote',
              () => showQuoteSheet(context)),
          item(Icons.checkroom_rounded, 'Fashion & Style',
              () => openFashion(context)),
          item(
              Icons.receipt_long_outlined,
              'My orders',
              () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const FashionOrdersScreen()))),
          item(Icons.storefront_outlined, 'Store', () => openStore(context)),
          if (_market)
            item(Icons.shopping_basket_outlined, 'Twitch African Market',
                () => openMarket(context)),
          if (_market || _marketOrders)
            item(Icons.receipt_outlined, 'My market orders',
                () => openMarketOrders(context)),
          if (_stays.open)
            item(Icons.home_work_outlined, 'TEHCS Stays',
                () => openStays(context)),
          if (_stays.open)
            item(Icons.luggage_outlined, 'My stays',
                () => openMyStays(context, _stays)),
          if (_stays.ownersOpen)
            item(Icons.add_home_outlined, 'List your property',
                () => openStayOwner(context)),
          item(Icons.sports_esports_outlined, 'Games', _openGames),
          item(Icons.phone_outlined, 'Call our offices',
              () => ContactHelper.callOffice(context)),
          item(Icons.star_outline_rounded, 'Rate us',
              () => showReviewSheet(context)),
          item(Icons.person_outline_rounded, 'Account', MainScreen.openAccount),
          const NightModeSwitch(),
        ]),
      ),
    );
  }

  // ─────────────────────────────────────────
  // GREETING + SEARCH
  // ─────────────────────────────────────────
  Widget _buildGreeting() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
        child: Row(children: [
          Flexible(
            child: Text('$_greeting, $_firstName',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: Dash.text)),
          ),
          const SizedBox(width: 8),
          _WavingHand(),
        ]),
      );

  Widget _buildSearchBar() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: DecoratedBox(
          decoration: BoxDecoration(
              color: Dash.light, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                textInputAction: TextInputAction.search,
                style:
                    GoogleFonts.inter(color: Dash.text, fontSize: 15),
                onChanged: (v) => setState(() => _query = v.trim()),
                decoration: InputDecoration(
                  hintText: 'Search for services',
                  hintStyle:
                      GoogleFonts.inter(color: Dash.textMid, fontSize: 15),
                  prefixIcon: Icon(Icons.search_rounded,
                      color: Dash.textMid, size: 22),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: Icon(Icons.close_rounded,
                              color: Dash.textMid, size: 20),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                        ),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 15),
                ),
              ),
            ),
            Container(width: 1, height: 26, color: Dash.textMute),
            IconButton(
              tooltip: 'Browse by category',
              icon: Icon(Icons.tune_rounded,
                  color: Dash.textMid, size: 22),
              onPressed: () => MainScreen.tab.value = 1,
            ),
          ]),
        ),
      );

  // ─────────────────────────────────────────
  // CATEGORIES (3 per row)
  // ─────────────────────────────────────────
  String get _storeCaption {
    final count = StoreService.instance.products.value?.length ?? 0;
    return count == 0 ? 'Shop online' : '$count products';
  }

  Widget _buildCategoryGrid() {
    final tiles = [
      for (final d in _divisions)
        _CategoryTile(
          icon: _divisionIcon(d['id'] as String),
          color: d['accent'] as Color,
          title: _divisionCategory(d['id'] as String),
          caption: d['id'] == 'store'
              ? _storeCaption
              : d['id'] == 'fashion'
                  ? 'Shop the look'
                  : '${ServicesScreen.countFor(_divisionCategory(d['id'] as String))} services',
          onTap: () => _openDivision(d),
        ),
      if (_market)
        _CategoryTile(
          icon: Icons.shopping_basket_rounded,
          color: kMarketColor,
          title: 'African Market',
          caption: 'Groceries in Accra',
          onTap: () => openMarket(context),
        ),
      if (_stays.open)
        _CategoryTile(
          icon: Icons.home_work_rounded,
          color: kStayColor,
          title: 'TEHCS Stays',
          caption: 'Places to stay',
          onTap: () => openStays(context),
        ),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(children: [
        for (var row = 0; row < tiles.length; row += 3) ...[
          if (row > 0) const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // A last row that isn't full shares the whole width.
                  for (var i = row; i < row + 3 && i < tiles.length; i++) ...[
                    if (i > row) const SizedBox(width: 10),
                    Expanded(child: tiles[i]),
                  ],
                ]),
          ),
        ],
      ]),
    );
  }

  // ─────────────────────────────────────────
  // TOP SERVICES (photo cards)
  // ─────────────────────────────────────────
  Widget _buildTopServices() => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: IntrinsicHeight(
          child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < _divisions.length; i++) ...[
                  if (i > 0) const SizedBox(width: 12),
                  _ServicePhotoCard(
                      division: _divisions[i],
                      onTap: () => _openDivision(_divisions[i])),
                ],
              ]),
        ),
      );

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
                  child: Icon(Icons.event_available_rounded,
                      color: Dash.gold),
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
                                color: Dash.accent)),
                        Text('Book a service and it will show here.',
                            style: GoogleFonts.inter(
                                fontSize: 12.5, color: Dash.textMid)),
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
                                color: Dash.accent)),
                        Text(
                            [
                              if (when != null) DateFormat('EEE').format(when),
                              next.time.isEmpty ? 'Time TBD' : next.time,
                              if (next.category.isNotEmpty) next.category,
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                                fontSize: 12.5, color: Dash.textMid)),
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
                                      : Dash.gold)),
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
                      backgroundColor: Dash.fill,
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
                    onPressed: () => MainScreen.openChat(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Dash.accent,
                      side: BorderSide(color: Dash.border),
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
          color: Dash.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Dash.border),
        ),
        child: child,
      );

  // ─────────────────────────────────────────
  // QUICK ACTIONS
  // ─────────────────────────────────────────
  Widget _buildQuickActions() {
    final actions = [
      (Icons.calendar_month_rounded, 'Book', () => MainScreen.tab.value = 1),
      (Icons.chat_bubble_outline_rounded, 'Chat', () => MainScreen.openChat(context)),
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
                  color: i == 0 ? Dash.fill : Dash.light,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(children: [
                  Icon(actions[i].$1,
                      size: 22,
                      color: i == 0 ? AppTheme.gold : Dash.accent),
                  const SizedBox(height: 6),
                  FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(actions[i].$2,
                      style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: i == 0 ? Colors.white : Dash.accent))),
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
      height: 132 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 2),
      child: ListView.separated(
        clipBehavior: Clip.none,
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
  // STATS
  // ─────────────────────────────────────────
  Widget _buildStats(String? uid) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: StreamBuilder<QuerySnapshot>(
          stream: _statBookings,
          builder: (_, bSnap) {
            final upcoming = (bSnap.data?.docs ?? []).where((d) {
              final st = (d.data() as Map)['status'];
              return st == 'pending' || st == 'active';
            }).length;
            return _unreadBuilder(
              _statChats,
              (unread) => Row(children: [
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
                    onTap: () => MainScreen.openChat(context)),
              ]),
            );
          },
        ),
      );

  // ─────────────────────────────────────────
  // SEARCH RESULTS
  // ─────────────────────────────────────────
  Widget _buildSearchResults() {
    final allServices = _divisions
        .expand((d) {
          final names = d['services'] as List<String>;
          final added = AddedServices.of(_divisionCategory(d['id'] as String),
              builtIn: names);
          return [
            for (final n in names) (n, d['emoji']),
            for (final s in added) (s.name, s.icon),
          ].map((s) => {
                'name': s.$1,
                'division': d['id'],
                'emoji': s.$2,
                'icon': _divisionIcon(d['id'] as String),
                'color': d['accent']
              });
        })
        .where((s) =>
            (s['name'] as String).toLowerCase().contains(_query.toLowerCase()))
        .toList();
    final q = _query.trim().toLowerCase();
    final products = (StoreService.instance.products.value ?? [])
        .where((p) => '${p.name} ${p.category} store'.toLowerCase().contains(q))
        .take(20)
        .toList();
    final region = RegionService.current;
    final fashion = [
      for (final c in fashionCategories)
        if ('$c fashion & style'.toLowerCase().contains(q))
          (name: c, open: () => openFashion(context, category: c)),
      for (final p in (FashionService.instance.products.value ?? [])
          .where((p) =>
              p.soldIn(region) && p.name.toLowerCase().contains(q))
          .take(20))
        (name: p.name, open: () => openFashion(context, search: p.name)),
    ];
    final found = allServices.length + products.length + fashion.length;

    if (found == 0) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Column(children: [
          Icon(Icons.search_off_rounded,
              size: 40, color: Dash.textMute),
          const SizedBox(height: 12),
          Text(
            'Nothing found for "$_query"',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(fontSize: 14, color: Dash.textMute),
          ),
        ]),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          '$found result${found != 1 ? 's' : ''} for "$_query"',
          style: GoogleFonts.poppins(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Dash.textMute,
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
        for (final f in fashion)
          _SearchResultTile(
              name: f.name,
              icon: Icons.checkroom_rounded,
              color: kFashionColor,
              onTap: f.open),
        ...products.map((p) => _SearchResultTile(
              name: p.name,
              icon: Icons.storefront_rounded,
              color: Dash.gold,
              onTap: () => openStore(context, search: p.name),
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
          return Padding(
            padding: EdgeInsets.all(24),
            child: Center(
                child: CircularProgressIndicator(
                    color: Dash.accent, strokeWidth: 2)),
          );
        }
        final bookings = snap.data ?? [];
        if (bookings.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Dash.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Dash.border),
              ),
              child: Column(children: [
                Icon(Icons.assignment_outlined,
                    size: 32, color: Dash.textMute),
                const SizedBox(height: 10),
                Text('No bookings yet',
                    style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Dash.textMute)),
                const SizedBox(height: 4),
                Text('Tap a service above to get started',
                    style: GoogleFonts.inter(
                        fontSize: 12,
                        color: Dash.textMute,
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
          color: Dash.panel,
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
            color: Dash.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Dash.border),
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
                        color: Dash.accent,
                        letterSpacing: 0.3))),
            Icon(Icons.arrow_forward_ios_rounded,
                size: 14, color: Dash.textMute),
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
        'complete' => Dash.accent,
        _ => Dash.gold,
      };

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Dash.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Dash.border),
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
                      color: Dash.accent,
                      letterSpacing: 0.3),
                ),
                const SizedBox(height: 3),
                Text(
                  '${booking.date}  •  ${booking.time}',
                  style: GoogleFonts.inter(
                      fontSize: 12,
                      color: Dash.textMute,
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
class _Slide {
  final String image, division;

  /// Null for posters, which already carry their own wording.
  final String? headline;
  final Alignment alignment;

  /// Moves a person in the middle of the picture out from under the headline.
  final bool toRight;
  const _Slide(this.image, this.division,
      {this.headline,
      this.alignment = Alignment.topCenter,
      this.toRight = false});
}

class _AdCarousel extends StatefulWidget {
  final ValueChanged<String> onOpen;
  const _AdCarousel({required this.onOpen});
  @override
  State<_AdCarousel> createState() => _AdCarouselState();
}

class _AdCarouselState extends State<_AdCarousel> {
  static const _slides = [
    _Slide('assets/images/ad_5.jpg', 'cleaning',
        headline: 'Homes, offices\nand windows',
        alignment: Alignment(0, -.95),
        toRight: true),
    _Slide('assets/images/laundry.jpg', 'laundry'),
    _Slide('assets/images/delivery.jpg', 'delivery'),
    _Slide('assets/images/delivery_moving.jpg', 'delivery'),
    _Slide('assets/images/beauty.jpg', 'beauty'),
    _Slide('assets/images/ad_3.jpg', 'homecare',
        headline: 'Personal and\nsenior care',
        alignment: Alignment(0, -.75),
        toRight: true),
    _Slide('assets/images/ad_6.jpg', 'homecare'),
    _Slide('assets/images/services/nurse.jpg', 'medical',
        headline: 'Nursing and\nmedical support',
        alignment: Alignment(0, -.8),
        toRight: true),
    _Slide('assets/images/medical_team_poster.jpg', 'medical',
        headline: 'Doctors, nurses\nand therapists',
        alignment: Alignment(0, -.85)),
    _Slide('assets/images/errand_poster.jpg', 'nonmedical'),
    _Slide('assets/images/home_help_poster.jpg', 'nonmedical',
        headline: 'Help for your\nhome and family',
        alignment: Alignment(0, -.6)),
    _Slide('assets/images/ad_7.jpg', 'nonmedical'),
    _Slide('assets/images/construction_poster.jpg', 'construction',
        headline: 'Building and\nrenovation', alignment: Alignment(0, -.65)),
    _Slide('assets/images/ad_1.jpg', 'construction',
        headline: 'Repairs around\nthe home',
        alignment: Alignment(0, -.75),
        toRight: true),
    _Slide('assets/images/ad_8.jpg', 'construction'),
    _Slide('assets/images/fashion.jpg', 'fashion',
        headline: 'TEHCS Fashion\n& Style', alignment: Alignment.center),
  ];

  final _pageCtrl = PageController();
  Timer? _timer;
  int _current = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    if (MediaQuery.disableAnimationsOf(context)) return;
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_pageCtrl.hasClients) return;
      _pageCtrl.animateToPage(
        (_current + 1) % _slides.length,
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
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Column(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              height: MediaQuery.textScalerOf(context)
                  .scale(170)
                  .clamp(170, 250)
                  .toDouble(),
              child: PageView.builder(
                controller: _pageCtrl,
                itemCount: _slides.length,
                onPageChanged: (i) => setState(() => _current = i),
                itemBuilder: (_, i) => _slide(_slides[i]),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < _slides.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: _current == i ? Dash.blue : Dash.border,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ]),
      );

  Widget _slide(_Slide s) => Semantics(
        button: true,
        label: s.headline == null ? _divisionCategory(s.division) : null,
        child: GestureDetector(
          onTap: () => widget.onOpen(s.division),
          child: Stack(fit: StackFit.expand, children: [
            if (s.toRight) const ColoredBox(color: AppTheme.navyDark),
            Align(
              alignment: Alignment.centerRight,
              child: FractionallySizedBox(
                widthFactor: s.toRight ? .68 : 1,
                heightFactor: 1,
                child: Image.asset(s.image,
                    fit: BoxFit.cover,
                    alignment: s.alignment,
                    excludeFromSemantics: true),
              ),
            ),
            if (s.headline != null) ...[
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: s.toRight
                        ? const [
                            AppTheme.navyDark,
                            AppTheme.navyDark,
                            Color(0x00101D3F)
                          ]
                        : const [
                            Color(0xE6101D3F),
                            Color(0x99101D3F),
                            Color(0x00101D3F)
                          ],
                    stops: s.toRight ? const [0, .33, .6] : const [0, .5, .85],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                                color: AppTheme.gold,
                                borderRadius: BorderRadius.circular(20)),
                            child: Text(_divisionCategory(s.division),
                                style: GoogleFonts.inter(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.navyDark)),
                          ),
                          const SizedBox(height: 8),
                          Text(s.headline!,
                              style: GoogleFonts.poppins(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                  height: 1.25)),
                          const SizedBox(height: 10),
                          Row(mainAxisSize: MainAxisSize.min, children: [
                            Text('Book now',
                                style: GoogleFonts.inter(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white)),
                            const SizedBox(width: 6),
                            const Icon(Icons.arrow_forward_rounded,
                                size: 18, color: Colors.white),
                          ]),
                        ]),
                  ),
                ),
              ),
            ],
          ]),
        ),
      );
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
// STAT (Services / Upcoming / New messages)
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
        child: Material(
          color: highlight ? AppTheme.gold.withValues(alpha: .2) : Dash.light,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(value,
                        style: GoogleFonts.poppins(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            color: Dash.text,
                            height: 1.1)),
                    const SizedBox(height: 2),
                    Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                            fontSize: 12, color: Dash.textMid)),
                  ]),
            ),
          ),
        ),
      );
}

// ══════════════════════════════════════════
// CATEGORY TILE
// ══════════════════════════════════════════
class _CategoryTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title, caption;
  final VoidCallback onTap;
  const _CategoryTile(
      {required this.icon,
      required this.color,
      required this.title,
      required this.caption,
      required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: Dash.light,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 8, 12),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Align(
                    alignment: Alignment.topRight,
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                          color: color, borderRadius: BorderRadius.circular(14)),
                      child: Icon(icon, color: Colors.white, size: 26),
                    ),
                  ),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(title,
                        maxLines: 1,
                        style: GoogleFonts.poppins(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Dash.text)),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(caption,
                        maxLines: 1,
                        style: GoogleFonts.inter(
                            fontSize: 12.5, color: Dash.textMid)),
                  ),
                ]),
          ),
        ),
      );
}

// ══════════════════════════════════════════
// TOP SERVICE CARD (photo + what's included)
// ══════════════════════════════════════════
class _ServicePhotoCard extends StatelessWidget {
  final Map<String, dynamic> division;
  final VoidCallback onTap;
  const _ServicePhotoCard({required this.division, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 220,
      child: Material(
        color: Dash.light,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                division['photo'] == null
                        ? const StoreCoverPhoto(width: 220, height: 130)
                        : Image.asset(division['photo'] as String,
                        width: 220,
                        height: 130,
                        fit: BoxFit.cover,
                        alignment: division['crop'] as Alignment,
                        excludeFromSemantics: true),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(division['title'] as String,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: Dash.text)),
                        const SizedBox(height: 2),
                        Text(
                            (division['subtitle'] as String)
                                .replaceAll(' · ', ', '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                                fontSize: 12.5,
                                color: Dash.textMid,
                                height: 1.35)),
                      ]),
                ),
              ]),
        ),
      ),
    );
  }
}
