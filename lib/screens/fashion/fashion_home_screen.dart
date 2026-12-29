import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/fashion_service.dart';
import '../../services/region_service.dart';
import '../../theme/app_theme.dart';
import 'fashion_basket_screen.dart';
import 'fashion_orders_screen.dart';
import 'fashion_product_screen.dart';
import 'fashion_seller_screen.dart';
import 'fashion_widgets.dart';

void openFashion(BuildContext context,
        {String? category, String search = ''}) =>
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) =>
                FashionHomeScreen(category: category, search: search)));

/// The front page of TEHCS Fashion & Style.
class FashionHomeScreen extends StatefulWidget {
  final FashionService? service;
  final FashionBasket? basket;
  final String? category;
  final String search;

  /// Set when shown as a tab of the Categories page: no title bar, and the
  /// page's own search box is used.
  final String? tabSearch;
  const FashionHomeScreen(
      {super.key,
      this.service,
      this.basket,
      this.category,
      this.search = '',
      this.tabSearch});

  @override
  State<FashionHomeScreen> createState() => _FashionHomeScreenState();
}

class _FashionHomeScreenState extends State<FashionHomeScreen> {
  late final _service = widget.service ?? FashionService.instance;
  late final _basket = widget.basket ?? FashionBasket.instance;
  late final _search = TextEditingController(text: widget.search);
  late String? _category = widget.category;
  String? _error;

  @override
  void initState() {
    super.initState();
    _basket.load();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      await _service.load();
    } on FashionException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
            () => _error = 'The shop could not be opened. Please try again.');
      }
    }
  }

  void _push(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  void _openBasket() =>
      _push(FashionBasketScreen(service: _service, basket: _basket));

  List<FashionProduct> _shown(List<FashionProduct> all, AppRegion region) {
    final words = (widget.tabSearch ?? _search.text)
        .toLowerCase()
        .split(' ')
        .where((w) => w.isNotEmpty);
    return all.where((p) {
      if (!p.soldIn(region)) return false;
      if (_category != null && p.category != _category) return false;
      final text = '${p.name} ${p.category} ${p.vendorName} '
              '${p.description} ${p.variants.map((v) => v.label).join(' ')}'
          .toLowerCase();
      return words.every(text.contains);
    }).toList();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge(
            [_service.products, _basket, RegionService.notifier]),
        builder: (context, _) {
          final body = RefreshIndicator(onRefresh: _load, child: _body());
          if (widget.tabSearch != null) return body;
          return Scaffold(
            backgroundColor: AppTheme.white,
            appBar: fashionBar('Fashion & Style', actions: [
              IconButton(
                tooltip: 'Your basket, ${_basket.count} items',
                onPressed: _openBasket,
                icon: Badge(
                    isLabelVisible: _basket.count > 0,
                    label: Text('${_basket.count}'),
                    backgroundColor: kFashionColor,
                    child: const Icon(Icons.shopping_bag_outlined)),
              ),
              const SizedBox(width: 6),
            ]),
            body: body,
          );
        },
      );

  Widget _body() {
    final region = RegionService.current;
    final all = _service.products.value;
    final shown = _shown(all ?? const [], region);
    final searching = (widget.tabSearch ?? _search.text).trim().isNotEmpty ||
        _category != null;
    final scaler = MediaQuery.textScalerOf(context);
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(child: _cover()),
        SliverToBoxAdapter(child: _shortcuts()),
        if (widget.tabSearch == null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search clothes, shoes, wigs…',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => setState(_search.clear)),
                ),
              ),
            ),
          ),
        SliverToBoxAdapter(child: _heading('Shop by category')),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 200,
                mainAxisExtent: 34 + scaler.scale(36),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10),
            delegate: SliverChildListDelegate(
                [for (final c in fashionCategories) _categoryTile(c)]),
          ),
        ),
        SliverToBoxAdapter(
            child: _heading(_category ?? 'New in',
                action: _category == null
                    ? null
                    : TextButton(
                        onPressed: () => setState(() => _category = null),
                        child: const Text('Show all')))),
        if (_error != null && all == null)
          SliverToBoxAdapter(
              child: FashionMessage(Icons.cloud_off_rounded, _error!,
                  action: 'Try again', onAction: _load))
        else if (all == null)
          const SliverToBoxAdapter(
              child: Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(
                      child: CircularProgressIndicator(color: kFashionColor))))
        else if (shown.isEmpty)
          SliverToBoxAdapter(
              child: FashionMessage(
                  Icons.checkroom_rounded,
                  searching
                      ? 'Nothing here yet. Try another word or category.'
                      : 'New clothes are on their way. Please look again soon.'))
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 230,
                  mainAxisExtent: 200 + scaler.scale(88),
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 12),
              delegate: SliverChildBuilderDelegate(
                  (_, i) => _card(shown[i], region),
                  childCount: shown.length),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }

  Widget _cover() => Stack(children: [
        AspectRatio(
          aspectRatio: 1248 / 832,
          child: Image.asset('assets/images/fashion.jpg',
              fit: BoxFit.cover, excludeFromSemantics: true),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [
                    .3,
                    1
                  ],
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: .82)
                  ]),
            ),
          ),
        ),
        Positioned(
          left: 18,
          right: 18,
          bottom: 16,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('TEHCS Fashion & Style',
                style: GoogleFonts.poppins(
                    fontSize: 23,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                    color: Colors.white)),
            Text('Clothes, shoes, wigs and custom wear, brought to you',
                style: GoogleFonts.inter(
                    fontSize: 14, height: 1.4, color: Colors.white)),
          ]),
        ),
      ]);

  Widget _shortcuts() {
    Widget button(IconData icon, String label, VoidCallback onTap) => Expanded(
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              child: Column(children: [
                Icon(icon, color: kFashionColor),
                const SizedBox(height: 4),
                Text(label,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.navyDark)),
              ]),
            ),
          ),
        );
    return Material(
      color: const Color(0xFFFDF2F8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        button(
            Icons.shopping_bag_outlined,
            _basket.count == 0 ? 'Basket' : 'Basket (${_basket.count})',
            _openBasket),
        button(Icons.receipt_long_outlined, 'My orders',
            () => _push(FashionOrdersScreen(service: _service))),
        button(Icons.storefront_outlined, 'Sell with us',
            () => _push(FashionSellerScreen(service: _service))),
      ]),
    );
  }

  Widget _heading(String text, {Widget? action}) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 8, 10),
        child: Row(children: [
          Expanded(
            child: Text(text,
                style: GoogleFonts.poppins(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.navyDark)),
          ),
          if (action != null) action,
        ]),
      );

  Widget _categoryTile(String c) {
    final on = _category == c;
    return Semantics(
      selected: on,
      button: true,
      child: Material(
        color: on ? kFashionColor : AppTheme.light,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => _category = on ? null : c),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Icon(fashionCategoryIcon(c),
                  size: 24, color: on ? Colors.white : kFashionColor),
              const SizedBox(width: 10),
              Expanded(
                child: Text(c,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                        fontSize: 13,
                        height: 1.25,
                        fontWeight: FontWeight.w600,
                        color: on ? Colors.white : AppTheme.navyDark)),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _card(FashionProduct p, AppRegion region) => Material(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _push(FashionProductScreen(
              product: p, service: _service, basket: _basket)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(fit: StackFit.expand, children: [
                  FashionPhoto(p.images.firstOrNull),
                  if (p.soldOut)
                    Positioned(
                      left: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                            color: AppTheme.navyDark,
                            borderRadius: BorderRadius.circular(100)),
                        child: Text('Sold out',
                            style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.white)),
                      ),
                    ),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: SizedBox(
                height: MediaQuery.textScalerOf(context).scale(80),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                              fontSize: 13.5,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.navyDark)),
                      Text('By ${p.vendorName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                              fontSize: 12, color: AppTheme.textMid)),
                      Text(fashionPrice(p, region),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: kFashionColor)),
                    ]),
              ),
            ),
          ]),
        ),
      );
}
