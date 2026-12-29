import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/fashion_service.dart';
import '../../services/region_service.dart';
import '../../theme/app_theme.dart';
import '../store/store_screen.dart' show openStoreWhatsApp;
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
  final Future<bool> Function(BuildContext, Uri) openLink;
  const FashionHomeScreen(
      {super.key,
      this.service,
      this.basket,
      this.category,
      this.search = '',
      this.tabSearch,
      this.openLink = openStoreWhatsApp});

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

  void _openBasket() => _push(FashionBasketScreen(
      service: _service, basket: _basket, openLink: widget.openLink));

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
                tooltip: 'Cart, ${_basket.count} items',
                onPressed: _openBasket,
                icon: Badge(
                    isLabelVisible: _basket.count > 0,
                    label: Text('${_basket.count}'),
                    backgroundColor: kFashionColor,
                    child: const Icon(Icons.shopping_cart_outlined)),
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
    final scale =
        MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0).toDouble();
    final width = MediaQuery.sizeOf(context).width;
    final columns = (width ~/ 200).clamp(2, 5);
    final cardWidth = (width - 32 - 12 * (columns - 1)) / columns;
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
                  hintText: 'Search products',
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
        SliverToBoxAdapter(child: _chips()),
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
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisExtent: cardWidth * .95 + 68 + 82 * scale,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12),
              delegate: SliverChildBuilderDelegate(
                  (_, i) => _card(shown[i], region, cardWidth * .95),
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
            Icons.shopping_cart_outlined,
            _basket.count == 0 ? 'Cart' : 'Cart (${_basket.count})',
            _openBasket),
        button(Icons.receipt_long_outlined, 'My orders',
            () => _push(FashionOrdersScreen(service: _service))),
        button(Icons.storefront_outlined, 'Sell with us',
            () => _push(FashionSellerScreen(service: _service))),
      ]),
    );
  }

  Widget _chips() => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Row(children: [
          for (final c in [null, ...fashionCategories])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                avatar: c == null
                    ? null
                    : Icon(fashionCategoryIcon(c),
                        size: 18,
                        color: c == _category ? Colors.white : kFashionColor),
                label: Text(c ?? 'All'),
                selected: c == _category,
                showCheckmark: false,
                selectedColor: kFashionColor,
                backgroundColor: AppTheme.light,
                side: BorderSide.none,
                labelStyle: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c == _category ? Colors.white : AppTheme.navyDark),
                onSelected: (_) => setState(() => _category = c),
              ),
            ),
        ]),
      );

  void _open(FashionProduct p) => _push(FashionProductScreen(
      product: p,
      service: _service,
      basket: _basket,
      openLink: widget.openLink));

  /// The same card as in the Twitchempire Store.
  Widget _card(FashionProduct p, AppRegion region, double photoHeight) =>
      Material(
        color: AppTheme.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: AppTheme.border)),
        child: InkWell(
          onTap: () => _open(p),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FashionPhoto(p.images.firstOrNull,
                width: double.infinity, height: photoHeight),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 6, 6),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                              fontSize: 14,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.navyDark)),
                      Text('By ${p.vendorName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                              fontSize: 12, color: AppTheme.textMid)),
                      const SizedBox(height: 2),
                      Text(fashionPrice(p, region),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.navyDark)),
                      const Spacer(),
                      SizedBox(
                        height: 48,
                        child: Align(
                            alignment: Alignment.centerRight,
                            child: _action(p, region)),
                      ),
                    ]),
              ),
            ),
          ]),
        ),
      );

  Widget _action(FashionProduct p, AppRegion region) {
    if (p.soldOut) {
      return Text('Sold out',
          style: GoogleFonts.inter(
              fontWeight: FontWeight.w600, color: AppTheme.red));
    }
    if (p.priceIn(region) == null) {
      return TextButton(onPressed: () => _open(p), child: const Text('Ask us'));
    }
    if (p.variants.length > 1) {
      return TextButton(
          onPressed: () => _open(p),
          child: const FittedBox(
              fit: BoxFit.scaleDown, child: Text('Choose size')));
    }
    final v = p.variants.single;
    final quantity = _basket.quantityOf(p, v);
    if (quantity > 0) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: FashionStepper(
            name: p.name,
            quantity: quantity,
            max: v.max,
            onChanged: (q) => _basket.set(p, v, q)),
      );
    }
    return IconButton.filled(
      tooltip: 'Add ${p.name} to cart',
      style: IconButton.styleFrom(
          backgroundColor: AppTheme.navyDark, foregroundColor: Colors.white),
      onPressed: () => _basket.set(p, v, 1),
      icon: const Icon(Icons.add_shopping_cart_rounded, size: 20),
    );
  }
}
