import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/exchange_rate.dart';
import '../../services/region_service.dart';
import '../../services/store_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/dash_theme.dart';
import '../../widgets/region_picker.dart';
import 'store_cart_screen.dart';
import 'store_widgets.dart';

void openStore(BuildContext context, {String search = ''}) => Navigator.push(
    context, MaterialPageRoute(builder: (_) => StoreScreen(search: search)));

/// Opens WhatsApp to the store team; says so if it can't.
Future<bool> openStoreWhatsApp(BuildContext context, Uri link) async {
  var opened = false;
  try {
    opened = await launchUrl(link, mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('WhatsApp could not be opened.')));
  }
  return opened;
}

/// The Twitchempire Store inside the app.
class StoreScreen extends StatefulWidget {
  final StoreService? service;
  final StoreCart? cart;

  /// Text to look for when the store opens.
  final String search;

  /// Set when shown as a tab of the Categories page: no title bar, and the
  /// page's own search box is used.
  final String? tabSearch;
  const StoreScreen(
      {super.key, this.service, this.cart, this.search = '', this.tabSearch});

  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> {
  static const _all = 'All', _deals = 'Deals';
  late final _service = widget.service ?? StoreService.instance;
  late final _cart = widget.cart ?? StoreCart.instance;
  late final _search = TextEditingController(text: widget.search);
  String _category = _all;
  String? _error;

  @override
  void initState() {
    super.initState();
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
      await _cart.load();
      _cart.sync(await _service.load());
    } on StoreException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() =>
            _error = 'The products could not be loaded. Please try again.');
      }
    }
  }

  void _openCart() => Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => StoreCartScreen(service: _service, cart: _cart)));

  void _openProduct(StoreProduct p) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: Dash.plain,
        builder: (_) => _ProductSheet(product: p, cart: _cart),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge(
            [_service.products, _cart, RegionService.notifier, ExchangeRate.ghsPerGbp]),
        builder: (context, _) => widget.tabSearch != null
            ? Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 4, 0),
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: _actions()),
                ),
                Expanded(child: _body()),
              ])
            : Scaffold(
                backgroundColor: Dash.plain,
                appBar: AppBar(
                  backgroundColor: Dash.plain,
                  foregroundColor: Dash.text,
                  surfaceTintColor: Colors.transparent,
                  title: Text('Store',
                      style: GoogleFonts.poppins(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: Dash.text)),
                  actions: [..._actions(), const SizedBox(width: 4)],
                ),
                body: _body(),
              ),
      );

  List<Widget> _actions() => [
        TextButton(
          onPressed: () => showRegionPicker(context),
          child: Text(RegionService.current.isUK ? 'UK · £' : 'Ghana · GH₵',
              style: GoogleFonts.inter(
                  fontWeight: FontWeight.w600, color: Dash.blue)),
        ),
        IconButton(
          tooltip: 'Cart, ${_cart.count} items',
          onPressed: _openCart,
          icon: Badge(
            isLabelVisible: _cart.count > 0,
            label: Text('${_cart.count}'),
            backgroundColor: AppTheme.red,
            child: const Icon(Icons.shopping_cart_outlined),
          ),
        ),
      ];

  Widget _body() {
    final products = _service.products.value;
    if (products == null) {
      return Center(
        child: _error == null
            ? const CircularProgressIndicator()
            : _Message(
                icon: Icons.cloud_off_rounded, text: _error!, onRetry: _load),
      );
    }
    final region = RegionService.current;
    final categories = products
        .map((p) => p.category)
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final tabs = [
      _all,
      if (products.any((p) => p.offPercent(region) > 0)) _deals,
      ...categories
    ];
    final category = tabs.contains(_category) ? _category : _all;
    final query = (widget.tabSearch ?? _search.text).trim().toLowerCase();
    final shown = products
        .where((p) =>
            (category == _all ||
                (category == _deals
                    ? p.offPercent(region) > 0
                    : p.category == category)) &&
            '${p.name} ${p.category} ${p.description}'
                .toLowerCase()
                .contains(query))
        .toList();

    final width = MediaQuery.sizeOf(context).width;
    final scale =
        MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0).toDouble();
    final columns = (width / 200).floor().clamp(2, 5);
    final cardWidth = (width - 32 - 12 * (columns - 1)) / columns;

    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          if (widget.tabSearch == null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Search products',
                    fillColor: Dash.light,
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
          SliverToBoxAdapter(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [
                for (final c in tabs)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(c),
                      selected: c == category,
                      showCheckmark: false,
                      selectedColor: AppTheme.blue,
                      backgroundColor: Dash.light,
                      side: BorderSide.none,
                      labelStyle: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color:
                              c == category ? Colors.white : Dash.text),
                      onSelected: (_) => setState(() => _category = c),
                    ),
                  ),
              ]),
            ),
          ),
          if (_error != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Text(_error!,
                    style: GoogleFonts.inter(color: Dash.red)),
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: RateCredit(shown)),
          ),
          if (shown.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _Message(
                  icon: Icons.search_off_rounded,
                  text: products.isEmpty
                      ? 'There are no products yet.'
                      : 'No products found.'),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  mainAxisExtent: cardWidth * .85 + 68 + 62 * scale,
                ),
                itemCount: shown.length,
                itemBuilder: (_, i) => _ProductCard(
                  product: shown[i],
                  region: region,
                  photoHeight: cardWidth * .85,
                  quantity: _cart.quantityOf(shown[i].id),
                  onOpen: () => _openProduct(shown[i]),
                  onQuantity: (q) => _cart.set(shown[i], q),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String text;
  final VoidCallback? onRetry;
  const _Message({required this.icon, required this.text, this.onRetry});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 44, color: Dash.textMute),
          const SizedBox(height: 12),
          Text(text,
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(fontSize: 15, color: Dash.textMid)),
          if (onRetry != null) ...[
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ]),
      );
}

class _ProductCard extends StatelessWidget {
  final StoreProduct product;
  final AppRegion region;
  final double photoHeight;
  final int quantity;
  final VoidCallback onOpen;
  final ValueChanged<int> onQuantity;
  const _ProductCard({
    required this.product,
    required this.region,
    required this.photoHeight,
    required this.quantity,
    required this.onOpen,
    required this.onQuantity,
  });

  @override
  Widget build(BuildContext context) {
    final off = product.offPercent(region);
    return Material(
      color: Dash.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Dash.border),
      ),
      child: InkWell(
        onTap: onOpen,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            height: photoHeight,
            width: double.infinity,
            child: Stack(fit: StackFit.expand, children: [
              StorePhoto(product.imageUrl),
              if (off > 0 && !product.soldOut)
                Positioned(
                  left: 8,
                  top: 8,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                        color: AppTheme.red,
                        borderRadius: BorderRadius.circular(20)),
                    child: Text('-$off%',
                        style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.white)),
                  ),
                ),
            ]),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 6, 6),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(product.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                            fontSize: 14,
                            height: 1.25,
                            fontWeight: FontWeight.w600,
                            color: Dash.text)),
                    const SizedBox(height: 4),
                    StorePrice(product, region),
                    const Spacer(),
                    SizedBox(
                      height: 48,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: _action(),
                      ),
                    ),
                  ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _action() {
    if (product.soldOut) {
      return Text('Sold out',
          style: GoogleFonts.inter(
              fontWeight: FontWeight.w600, color: Dash.red));
    }
    if (!product.canBuy(region)) {
      return TextButton(onPressed: onOpen, child: const Text('Ask us'));
    }
    if (quantity > 0) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: StoreStepper(
            product: product, quantity: quantity, onChanged: onQuantity),
      );
    }
    return IconButton.filled(
      tooltip: 'Add ${product.name} to cart',
      style: IconButton.styleFrom(
          backgroundColor: Dash.fill, foregroundColor: Colors.white),
      onPressed: () => onQuantity(1),
      icon: const Icon(Icons.add_shopping_cart_rounded, size: 20),
    );
  }
}

class _ProductSheet extends StatelessWidget {
  final StoreProduct product;
  final StoreCart cart;
  const _ProductSheet({required this.product, required this.cart});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge(
            [cart, RegionService.notifier, ExchangeRate.ghsPerGbp]),
        builder: (context, _) {
          final region = RegionService.current;
          final quantity = cart.quantityOf(product.id);
          final stock = product.stock;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: SizedBox(
                        height: 260,
                        child:
                            StorePhoto(product.imageUrl, fit: BoxFit.contain)),
                  ),
                  const SizedBox(height: 16),
                  Text(product.name,
                      style: GoogleFonts.poppins(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: Dash.text)),
                  if (product.unit.isNotEmpty)
                    Text('Per ${product.unit}',
                        style: GoogleFonts.inter(color: Dash.textMid)),
                  const SizedBox(height: 6),
                  StorePrice(product, region, fontSize: 20),
                  const SizedBox(height: 4),
                  Text(
                      product.soldOut
                          ? 'Sold out'
                          : stock != null && stock <= 5
                              ? 'Only $stock left'
                              : 'In stock',
                      style: GoogleFonts.inter(
                          fontWeight: FontWeight.w600,
                          color: product.soldOut
                              ? Dash.red
                              : Dash.green)),
                  if (product.description.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(product.description,
                        style: GoogleFonts.inter(
                            fontSize: 15,
                            height: 1.5,
                            color: Dash.textMid)),
                  ],
                  const SizedBox(height: 18),
                  if (product.canBuy(region))
                    quantity == 0
                        ? FilledButton.icon(
                            onPressed: () => cart.set(product, 1),
                            icon: const Icon(Icons.add_shopping_cart_rounded),
                            label: const Text('Add to cart'))
                        : Center(
                            child: StoreStepper(
                                product: product,
                                quantity: quantity,
                                onChanged: (q) => cart.set(product, q))),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => openStoreWhatsApp(
                        context,
                        storeWhatsApp(
                            region,
                            product.priceIn(region) == null
                                ? 'Hello, what is the price of ${product.name}?'
                                : 'Hello, I have a question about ${product.name}.')),
                    icon: const Icon(Icons.chat_outlined),
                    label: const Text('Ask on WhatsApp'),
                  ),
                ]),
          );
        },
      );
}

/// Newest products, shown on the customer home page.
class StoreHomeStrip extends StatefulWidget {
  final StoreService? service;
  const StoreHomeStrip({super.key, this.service});

  @override
  State<StoreHomeStrip> createState() => _StoreHomeStripState();
}

class _StoreHomeStripState extends State<StoreHomeStrip> {
  late final _service = widget.service ?? StoreService.instance;

  @override
  void initState() {
    super.initState();
    // Offline: the banner below stays and the store itself shows the error.
    if (_service.products.value == null) _service.load().ignore();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable:
            Listenable.merge([
          _service.products,
          RegionService.notifier,
          ExchangeRate.ghsPerGbp
        ]),
        builder: (context, _) {
          final region = RegionService.current;
          final newest = (_service.products.value ?? [])
              .where((p) => !p.soldOut)
              .toList()
            ..sort((a, b) => (b.createdAt ?? DateTime(0))
                .compareTo(a.createdAt ?? DateTime(0)));
          if (newest.isEmpty) return _banner(context);
          final scale = MediaQuery.textScalerOf(context)
              .scale(1)
              .clamp(1.0, 2.0)
              .toDouble();
          return SizedBox(
            height: 126 + 72 * scale,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: newest.length.clamp(0, 10),
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) => SizedBox(
                width: 140,
                child: Material(
                  color: Dash.light,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => openStore(context),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                              height: 110,
                              width: 140,
                              child: StorePhoto(newest[i].imageUrl)),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(newest[i].name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.inter(
                                          fontSize: 13,
                                          height: 1.25,
                                          fontWeight: FontWeight.w600,
                                          color: Dash.text)),
                                  StorePrice(newest[i], region, fontSize: 14),
                                ]),
                          ),
                        ]),
                  ),
                ),
              ),
            ),
          );
        },
      );

  Widget _banner(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Material(
          color: Dash.light,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: Icon(Icons.storefront_rounded, color: Dash.blue),
            title: Text('Twitchempire Store',
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600, color: Dash.text)),
            subtitle:
                const Text('Cereals, rice, canned foods, drinks and more'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => openStore(context),
          ),
        ),
      );
}

/// A product photo that stands for the store on its service card.
class StoreCoverPhoto extends StatelessWidget {
  final double width, height;
  const StoreCoverPhoto({super.key, required this.width, required this.height});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        height: height,
        child: ValueListenableBuilder(
          valueListenable: StoreService.instance.products,
          builder: (_, products, __) => StorePhoto(
              products?.where((p) => p.imageUrl != null).firstOrNull?.imageUrl),
        ),
      );
}
