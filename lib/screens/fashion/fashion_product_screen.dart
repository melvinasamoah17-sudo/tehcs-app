import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/fashion_service.dart';
import '../../services/region_service.dart';
import '../../services/store_service.dart';
import '../../theme/app_theme.dart';
import '../store/store_screen.dart';
import 'fashion_basket_screen.dart';
import 'fashion_widgets.dart';

/// One product: photos, description, size, colour and amount.
class FashionProductScreen extends StatefulWidget {
  final FashionProduct product;

  /// Chosen before opening, on the front page.
  final String? size;
  final FashionService service;
  final FashionBasket basket;
  final Future<bool> Function(BuildContext, Uri) openLink;
  const FashionProductScreen(
      {super.key,
      required this.product,
      this.size,
      required this.service,
      required this.basket,
      this.openLink = openStoreWhatsApp});

  @override
  State<FashionProductScreen> createState() => _FashionProductScreenState();
}

class _FashionProductScreenState extends State<FashionProductScreen> {
  late final _p = widget.product;
  late final _sizes = {for (final v in _p.variants) v.size}.toList();
  late final _colours = {for (final v in _p.variants) v.colour}.toList();
  // A single choice needs no question.
  late String? _size = _sizes.length == 1
      ? _sizes.first
      : _sizes.contains(widget.size)
          ? widget.size
          : null;
  late String? _colour = _colours.length == 1 ? _colours.first : null;
  int _qty = 1, _photo = 0;

  FashionVariant? get _chosen =>
      _size == null || _colour == null ? null : _p.variant(_size!, _colour!);

  /// Can this size (or colour) still be bought with the other choice made?
  bool _available({String? size, String? colour}) => _p.variants.any((v) =>
      !v.soldOut &&
      (size == null || v.size == size) &&
      (colour == null || v.colour == colour));

  void _add() {
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final v = _chosen;
    if (v == null) {
      final need = [
        if (_size == null) 'a size',
        if (_colour == null) 'a colour',
      ].join(' and ');
      messenger.showSnackBar(SnackBar(
          content: Text(need.isEmpty
              ? 'This size and colour are not sold together.'
              : 'Please choose $need.')));
      return;
    }
    final had = widget.basket.quantityOf(_p, v);
    final want = had + _qty;
    widget.basket.set(_p, v, want);
    messenger.showSnackBar(SnackBar(
      content: Text(want > v.max
          ? 'Your cart now has all ${v.max} we can sell you.'
          : 'Added to your cart.'),
      action: SnackBarAction(label: 'View cart', onPressed: _openBasket),
    ));
  }

  void _ask() {
    final region = RegionService.current;
    widget.openLink(
        context,
        storeWhatsApp(
            region,
            _p.priceIn(region) == null
                ? 'Hello, what is the price of ${_p.name} in TEHCS Fashion & Style?'
                : 'Hello, I have a question about ${_p.name} in TEHCS Fashion & Style.'));
  }

  void _openBasket() {
    if (!mounted) return;
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => FashionBasketScreen(
                service: widget.service,
                basket: widget.basket,
                openLink: widget.openLink)));
  }

  @override
  Widget build(BuildContext context) {
    final region = RegionService.current;
    final price = _p.priceIn(region);
    final chosen = _chosen;
    final canBuy = price != null && !_p.soldOut;
    return Scaffold(
      backgroundColor: AppTheme.white,
      appBar: fashionBar(_p.category),
      body: ListView(padding: const EdgeInsets.only(bottom: 28), children: [
        _photos(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_p.name,
                style: GoogleFonts.poppins(
                    fontSize: 20,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.navyDark)),
            Text('Sold by ${_p.vendorName}',
                style:
                    GoogleFonts.inter(fontSize: 13.5, color: AppTheme.textMid)),
            const SizedBox(height: 8),
            Text(fashionPrice(_p, region),
                style: GoogleFonts.poppins(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: kShopInk)),
            _choices('Size', _sizes, _size,
                (v) => _available(size: v, colour: _colour), (v) => _size = v),
            _choices('Colour', _colours, _colour,
                (v) => _available(size: _size, colour: v), (v) => _colour = v),
            const SizedBox(height: 14),
            Text(
                _p.soldOut
                    ? 'Sold out'
                    : _p.madeToOrder
                        ? 'Made to order. Tell us your measurements at checkout.'
                        : chosen == null
                            ? '${_p.stock} in stock'
                            : chosen.soldOut
                                ? 'This choice is sold out'
                                : '${chosen.qty} in stock',
                style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: _p.soldOut || (chosen?.soldOut ?? false)
                        ? AppTheme.red
                        : const Color(0xFF15803D))),
            if (price != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                    onPressed: _ask,
                    icon: const Icon(Icons.chat_outlined, size: 19),
                    label: const Text('Ask on WhatsApp')),
              ),
            if (_p.description.isNotEmpty) ...[
              _label('About this item'),
              Text(_p.description,
                  style: GoogleFonts.inter(
                      fontSize: 14.5, height: 1.55, color: AppTheme.textMid)),
            ],
          ]),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: price == null
              ? FilledButton.icon(
                  style: shopButton(),
                  onPressed: _ask,
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 19),
                  label: const Text('Ask for the price on WhatsApp'))
              : Row(children: [
                  FashionStepper(
                      name: _p.name,
                      quantity: _qty,
                      min: 1,
                      max: chosen?.max ?? 20,
                      onChanged: (q) => setState(() => _qty = q)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                        style: shopButton(),
                        onPressed:
                            canBuy && !(chosen?.soldOut ?? false) ? _add : null,
                        child: Text(_p.soldOut ? 'Sold out' : 'Add to cart',
                            textAlign: TextAlign.center)),
                  ),
                ]),
        ),
      ),
    );
  }

  Widget _photos() => Stack(alignment: Alignment.bottomCenter, children: [
        AspectRatio(
          aspectRatio: 1,
          child: _p.images.isEmpty
              ? const FashionPhoto(null)
              : PageView(
                  onPageChanged: (i) => setState(() => _photo = i),
                  children: [
                      for (final (i, u) in _p.images.indexed)
                        FashionPhoto(u, label: '${_p.name}, photo ${i + 1}'),
                    ]),
        ),
        if (_p.images.length > 1)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: .65),
                borderRadius: BorderRadius.circular(100)),
            child: Text('${_photo + 1} of ${_p.images.length}',
                style: GoogleFonts.inter(fontSize: 13, color: Colors.white)),
          ),
      ]);

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 6),
        child: Text(text,
            style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppTheme.navyDark)),
      );

  Widget _choices(String title, List<String> all, String? chosen,
      bool Function(String) available, void Function(String?) choose) {
    if (all.length == 1 && all.first.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _label(title),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final v in all)
          ChoiceChip(
            label: Text(v.isEmpty ? 'Standard' : v),
            selected: chosen == v,
            onSelected: chosen == v || available(v)
                ? (on) => setState(() {
                      choose(on || all.length == 1 ? v : null);
                      final most = _chosen?.max ?? 20;
                      if (_qty > most) _qty = most < 1 ? 1 : most;
                    })
                : null,
          ),
      ]),
    ]);
  }
}
