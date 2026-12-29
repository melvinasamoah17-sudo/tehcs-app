import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/fashion_service.dart';
import '../../services/region_service.dart';
import '../../services/store_service.dart';
import '../../theme/app_theme.dart';
import '../store/store_screen.dart' show openStoreWhatsApp;
import 'fashion_basket_screen.dart';
import 'fashion_front.dart';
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

  /// Every product, instead of the front page.
  bool _all = false;
  final _scroll = ScrollController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _basket.load();
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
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

  /// Shows one category, or everything, from the top.
  void _shop(String? category) {
    setState(() {
      _category = category;
      _all = category == null;
    });
    if (widget.tabSearch == null && _scroll.hasClients) _scroll.jumpTo(0);
  }

  void _askUs() => widget.openLink(
      context,
      storeWhatsApp(RegionService.current,
          'Hello, I have a question about TEHCS Fashion & Style.'));

  // The shop front keeps its cream and black look, day and night.
  @override
  Widget build(BuildContext context) =>
      Theme(data: AppTheme.theme, child: _page());

  Widget _page() => ListenableBuilder(
        listenable: Listenable.merge(
            [_service.products, _basket, RegionService.notifier]),
        builder: (context, _) {
          final front = _category == null &&
              !_all &&
              (widget.tabSearch ?? _search.text).trim().isEmpty;
          final body = Material(
            color: kShopCream,
            child: RefreshIndicator(
                onRefresh: _load,
                child: CustomScrollView(
                  // Inside a tab, the page around it does the scrolling.
                  controller: widget.tabSearch == null ? _scroll : null,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    if (widget.tabSearch == null)
                      SliverToBoxAdapter(child: _searchBox()),
                    SliverToBoxAdapter(child: _chips(front)),
                    ...(front ? _front() : _results()),
                    const SliverToBoxAdapter(child: SizedBox(height: 96)),
                  ],
                )),
          );
          if (widget.tabSearch != null) return body;
          return PopScope(
            // Back goes to the front page first.
            canPop: front || widget.category != null || widget.search != '',
            onPopInvokedWithResult: (done, _) {
              if (done) return;
              _search.clear();
              setState(() {
                _category = null;
                _all = false;
              });
            },
            child: Scaffold(
              backgroundColor: kShopCream,
              appBar: fashionBar('Fashion & Style', actions: [
                IconButton(
                  tooltip: 'Cart, ${_basket.count} items',
                  onPressed: _openBasket,
                  icon: Badge(
                      isLabelVisible: _basket.count > 0,
                      label: Text('${_basket.count}'),
                      backgroundColor: kShopGold,
                      textColor: kShopInk,
                      child: const Icon(Icons.shopping_cart_outlined)),
                ),
                const SizedBox(width: 6),
              ]),
              floatingActionButton: FloatingActionButton(
                  tooltip: 'Ask us on WhatsApp',
                  backgroundColor: const Color(0xFF0F7A43),
                  foregroundColor: Colors.white,
                  shape: const CircleBorder(),
                  onPressed: _askUs,
                  child: const Icon(Icons.chat_rounded)),
              body: body,
            ),
          );
        },
      );

  Widget _searchBox() => Container(
        color: kShopNight,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: TextField(
          controller: _search,
          textInputAction: TextInputAction.search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white,
            hintText: 'Search products',
            prefixIcon: const Icon(Icons.search_rounded, color: kShopInk),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close_rounded, color: kShopInk),
                    onPressed: () => setState(_search.clear)),
          ),
        ),
      );

  /// What stands in for the products while there are none to show.
  Widget? _waiting() => _service.products.value != null
      ? null
      : _error != null
          ? FashionMessage(Icons.cloud_off_rounded, _error!,
              action: 'Try again', onAction: _load)
          : const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator(color: kShopInk)));

  List<Widget> _front() {
    final region = RegionService.current;
    final all = [
      for (final p in _service.products.value ?? const <FashionProduct>[])
        if (p.soldIn(region)) p
    ];
    final best = all.where((p) => p.best).toList();
    final featured = [...best, ...all]
        .where((p) => p.images.isNotEmpty && !p.soldOut)
        .firstOrNull;
    final waiting = _waiting();
    Widget box(Widget child) => SliverToBoxAdapter(child: child);
    return [
      box(FashionHero(onShop: _shop)),
      box(_shortcuts()),
      box(Padding(
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
          child: FashionStyles(products: all, onShop: _shop))),
      if (featured != null)
        box(Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
            child: FashionFeatured(
                product: featured,
                region: region,
                onOpen: (size) => _open(featured, size: size)))),
      box(Padding(
          padding: const EdgeInsets.only(top: 16),
          child: FashionStory(
              onShop: _shop,
              onSell: () => _push(FashionSellerScreen(service: _service))))),
      if (waiting != null) box(waiting),
      if (best.isNotEmpty) ...[
        box(_heading('Best sellers')),
        _grid(best.take(6).toList(), region),
      ],
      if (waiting == null)
        box(_heading('New arrivals', viewAll: all.isNotEmpty)),
      if (all.isNotEmpty)
        _grid(all.take(6).toList(), region)
      else if (waiting == null)
        box(const FashionMessage(Icons.checkroom_rounded,
            'New clothes are on their way. Please look again soon.')),
      box(const FashionHelp()),
    ];
  }

  List<Widget> _results() {
    final region = RegionService.current;
    final shown = _shown(_service.products.value ?? const [], region);
    final waiting = _waiting();
    return [
      if (waiting != null)
        SliverToBoxAdapter(child: waiting)
      else ...[
        SliverToBoxAdapter(child: _heading(_category ?? 'All products')),
        if (shown.isEmpty)
          const SliverToBoxAdapter(
              child: FashionMessage(Icons.checkroom_rounded,
                  'Nothing here yet. Try another word or category.'))
        else
          _grid(shown, region),
      ],
    ];
  }

  Widget _heading(String title, {bool viewAll = false}) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 28, 10, 12),
        child: Row(children: [
          Expanded(child: shopTitle(title)),
          if (viewAll)
            TextButton(
                style: TextButton.styleFrom(foregroundColor: kShopInk),
                onPressed: () => _shop(null),
                child: const Text('View all')),
        ]),
      );

  Widget _grid(List<FashionProduct> products, AppRegion region) {
    final scale =
        MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0).toDouble();
    final width = MediaQuery.sizeOf(context).width;
    final columns = (width ~/ 200).clamp(2, 5);
    final photo = (width - 32 - 14 * (columns - 1)) / columns * 1.25;
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisExtent: photo + 62 + 82 * scale,
            mainAxisSpacing: 14,
            crossAxisSpacing: 14),
        delegate: SliverChildBuilderDelegate(
            (_, i) => _card(products[i], region, photo),
            childCount: products.length),
      ),
    );
  }

  Widget _shortcuts() {
    Widget button(IconData icon, String label, VoidCallback onTap) => Expanded(
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              child: Column(children: [
                Icon(icon, color: kShopGoldDark),
                const SizedBox(height: 4),
                Text(label,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: kShopInk)),
              ]),
            ),
          ),
        );
    return Material(
      color: kShopCard,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        button(
            Icons.shopping_cart_outlined,
            _basket.count == 0 ? 'Cart' : 'Cart (${_basket.count})',
            _openBasket),
        button(Icons.receipt_long_outlined, 'My orders',
            () => _push(FashionOrdersScreen(service: _service))),
      ]),
    );
  }

  Widget _chips(bool front) {
    Widget chip(String label, bool on, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
            label: Text(label),
            selected: on,
            showCheckmark: false,
            selectedColor: kShopGold,
            backgroundColor: const Color(0xFF2B201A),
            side: BorderSide.none,
            labelStyle: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: on ? kShopInk : kShopCard),
            onSelected: (_) => onTap(),
          ),
        );
    return Container(
      color: kShopNight,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
        child: Row(children: [
          chip('Home', front, () {
            _search.clear();
            setState(() {
              _category = null;
              _all = false;
            });
          }),
          chip('All', !front && _category == null, () => _shop(null)),
          for (final c in fashionCategories)
            chip(c, c == _category, () => _shop(c)),
        ]),
      ),
    );
  }

  void _open(FashionProduct p, {String? size}) => _push(FashionProductScreen(
      product: p,
      size: size,
      service: _service,
      basket: _basket,
      openLink: widget.openLink));

  Widget _card(FashionProduct p, AppRegion region, double photoHeight) =>
      InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _open(p),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Stack(children: [
              FashionPhoto(p.images.firstOrNull,
                  width: double.infinity, height: photoHeight),
              if (p.best || p.isNew)
                Positioned(
                  left: 10,
                  top: 10,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                        color: kShopGold,
                        borderRadius: BorderRadius.circular(5)),
                    child: Text(p.best ? 'Best seller' : 'New',
                        style: GoogleFonts.inter(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: kShopInk)),
                  ),
                ),
            ]),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 0, 0),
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
                            color: kShopInk)),
                    Text('By ${p.vendorName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            GoogleFonts.inter(fontSize: 12, color: kShopMuted)),
                    const SizedBox(height: 2),
                    Text(fashionPrice(p, region),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: kShopInk)),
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
      );

  Widget _action(FashionProduct p, AppRegion region) {
    if (p.soldOut) {
      return Text('Sold out',
          style: GoogleFonts.inter(
              fontWeight: FontWeight.w600, color: AppTheme.red));
    }
    if (p.priceIn(region) == null) {
      return TextButton(
          style: TextButton.styleFrom(foregroundColor: kShopInk),
          onPressed: () => _open(p),
          child: const Text('Ask us'));
    }
    if (p.variants.length > 1) {
      return TextButton(
          style: TextButton.styleFrom(foregroundColor: kShopInk),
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
          backgroundColor: kShopInk, foregroundColor: kShopCard),
      onPressed: () => _basket.set(p, v, 1),
      icon: const Icon(Icons.add_shopping_cart_rounded, size: 20),
    );
  }
}
