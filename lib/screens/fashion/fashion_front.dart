import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/fashion_service.dart';
import '../../services/region_service.dart';
import 'fashion_widgets.dart';

/// The parts of the shop's front page. The website has the same ones in
/// fashion.html: keep the two in step.

/// Handwritten line, as in "Find your perfect match".
Text shopScript(String text, {double size = 30, Color color = kShopGoldDark}) =>
    Text(text,
        style:
            GoogleFonts.sacramento(fontSize: size, height: 1.2, color: color));

Text shopTitle(String text, {double size = 24, Color color = kShopInk}) =>
    Text(text.toUpperCase(),
        style: GoogleFonts.playfairDisplay(
            fontSize: size,
            height: 1.2,
            fontWeight: FontWeight.w600,
            color: color));

typedef _Slide = ({
  String script,
  String title,
  String text,
  String button,
  String? category,
  Alignment look
});

/// The sliding banner at the top.
class FashionHero extends StatefulWidget {
  /// Called with a category, or null for everything.
  final ValueChanged<String?> onShop;
  const FashionHero({super.key, required this.onShop});

  @override
  State<FashionHero> createState() => _FashionHeroState();
}

class _FashionHeroState extends State<FashionHero> {
  static const _slides = <_Slide>[
    (
      script: 'Dress with',
      title: 'Confidence.',
      text: 'Clothes for every day and every occasion.',
      button: 'Shop everything',
      category: null,
      look: Alignment(.35, 0)
    ),
    (
      script: 'Finish the',
      title: 'Look.',
      text: 'Shoes, bags and accessories.',
      button: 'Shop accessories',
      category: 'Shoes and Accessories',
      look: Alignment(-.1, 0)
    ),
    (
      script: 'Made to',
      title: 'Fit you.',
      text: 'Tailoring and custom wear, to your measurements.',
      button: 'Shop custom wear',
      category: 'Tailoring and Custom Wear',
      look: Alignment(-.75, 0)
    ),
  ];
  static const _benefits = [
    (Icons.local_shipping_outlined, 'Delivery\nor collection'),
    (Icons.account_balance_wallet_outlined, 'Mobile money,\nbank or cash'),
    (Icons.chat_outlined, 'Order on\nWhatsApp'),
  ];

  int _at = 0;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _restart();
  }

  /// Moves on by itself, unless the phone is set to show less movement.
  void _restart() {
    _timer?.cancel();
    if (MediaQuery.disableAnimationsOf(context)) return;
    _timer = Timer.periodic(const Duration(seconds: 7), (_) {
      if (TickerMode.valuesOf(context).enabled) _show(_at + 1, byHand: false);
    });
  }

  void _show(int i, {bool byHand = true}) {
    setState(() => _at = i % _slides.length);
    if (byHand) _restart();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = _slides[_at];
    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() > 100) _show(_at + (v < 0 ? 1 : _slides.length - 1));
      },
      child: ColoredBox(
        color: kShopNight,
        child: Stack(children: [
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 600),
              child: SizedBox.expand(
                key: ValueKey(_at),
                child: Image.asset('assets/images/fashion.jpg',
                    fit: BoxFit.cover,
                    alignment: s.look,
                    excludeFromSemantics: true),
              ),
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [Color(0xF216100D), Color(0x9916100D)]),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 430),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 30, 20, 10),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    shopScript(s.script, size: 46, color: kShopGold),
                    shopTitle(s.title, size: 38, color: kShopCard),
                    const SizedBox(height: 8),
                    Text(s.text,
                        style: GoogleFonts.inter(
                            fontSize: 15.5, height: 1.45, color: kShopCard)),
                    const SizedBox(height: 20),
                    Wrap(spacing: 20, runSpacing: 12, children: [
                      for (final (icon, text) in _benefits)
                        Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(icon, size: 22, color: kShopGold),
                              const SizedBox(height: 5),
                              Text(text,
                                  style: GoogleFonts.inter(
                                      fontSize: 12.5,
                                      height: 1.35,
                                      fontWeight: FontWeight.w500,
                                      color: kShopCard)),
                            ]),
                    ]),
                    const SizedBox(height: 24),
                    FilledButton(
                      style: shopButton(gold: true),
                      onPressed: () => widget.onShop(s.category),
                      child: Text(s.button),
                    ),
                    const SizedBox(height: 18),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      for (var i = 0; i < _slides.length; i++)
                        IconButton(
                          tooltip: 'Banner ${i + 1} of ${_slides.length}',
                          isSelected: i == _at,
                          onPressed: () => _show(i),
                          icon: AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            width: i == _at ? 24 : 8,
                            height: 8,
                            decoration: BoxDecoration(
                                color: i == _at
                                    ? kShopGold
                                    : kShopCard.withValues(alpha: .6),
                                borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                    ]),
                  ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Paper with torn edges at the top and bottom.
class TornPaper extends StatelessWidget {
  final Color color;
  final EdgeInsets padding;
  final Widget child;
  const TornPaper(
      {super.key,
      this.color = kShopCard,
      this.padding = const EdgeInsets.fromLTRB(18, 28, 18, 30),
      required this.child});

  @override
  Widget build(BuildContext context) => ClipPath(
        clipper: const _TornEdge(),
        child: Container(
            width: double.infinity,
            color: color,
            padding: padding,
            child: child),
      );
}

class _TornEdge extends CustomClipper<Path> {
  const _TornEdge();
  // How far each tooth goes in; repeated along the edge.
  static const _teeth = <double>[2, 6, 3, 8, 4, 1, 5, 9, 4, 7, 2, 5];

  @override
  Path getClip(Size size) {
    const step = 11.0;
    final p = Path()..moveTo(0, _teeth[0]);
    final n = (size.width / step).ceil();
    for (var i = 1; i <= n; i++) {
      p.lineTo(i * step, _teeth[i % _teeth.length]);
    }
    for (var i = n; i >= 0; i--) {
      p.lineTo(i * step, size.height - _teeth[(i * 5 + 3) % _teeth.length]);
    }
    return p..close();
  }

  @override
  bool shouldReclip(_TornEdge old) => false;
}

/// Round pictures of the categories.
class FashionStyles extends StatelessWidget {
  final List<FashionProduct> products;
  final ValueChanged<String?> onShop;
  const FashionStyles(
      {super.key, required this.products, required this.onShop});

  @override
  Widget build(BuildContext context) => TornPaper(
        child: Column(children: [
          Align(
            alignment: Alignment.centerLeft,
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              shopTitle('Shop by style'),
              shopScript('Find your perfect match'),
            ]),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, box) {
            final columns = box.maxWidth >= 640 ? 6 : 3;
            final width = (box.maxWidth - 12 * (columns - 1)) / columns;
            return Wrap(spacing: 12, runSpacing: 16, children: [
              for (final c in fashionCategories)
                SizedBox(
                  width: width,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => onShop(c),
                    child: Column(children: [
                      ClipOval(child: _picture(c, width)),
                      const SizedBox(height: 8),
                      Text(c,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(
                              fontSize: 13,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                              color: kShopInk)),
                    ]),
                  ),
                ),
            ]);
          }),
          const SizedBox(height: 20),
          OutlinedButton(
              style: shopOutline(),
              onPressed: () => onShop(null),
              child: const Text('View everything')),
        ]),
      );

  /// The newest product of the category, or its icon until there is one.
  Widget _picture(String category, double size) {
    final p = products
        .where((p) => p.category == category && p.images.isNotEmpty)
        .firstOrNull;
    if (p != null) {
      return FashionPhoto(p.images.first, width: size, height: size);
    }
    return Container(
        width: size,
        height: size,
        color: kShopCream,
        child: Icon(fashionCategoryIcon(category),
            size: size * .42, color: kShopGoldDark));
  }
}

/// One product shown large, with its sizes.
class FashionFeatured extends StatelessWidget {
  final FashionProduct product;
  final AppRegion region;

  /// Opens the product, with a size already chosen when one was tapped.
  final void Function(String? size) onOpen;
  const FashionFeatured(
      {super.key,
      required this.product,
      required this.region,
      required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final sizes = {
      for (final v in product.variants)
        if (!v.soldOut && v.size.isNotEmpty) v.size
    };
    return TornPaper(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: GestureDetector(
              onTap: () => onOpen(null),
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                    top: Radius.elliptical(210, 190)),
                child: AspectRatio(
                    aspectRatio: .95,
                    child: FashionPhoto(product.images.first,
                        label: product.name)),
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text('FEATURED',
            style: GoogleFonts.inter(
                fontSize: 12.5,
                letterSpacing: 1.4,
                fontWeight: FontWeight.w700,
                color: kShopGoldDark)),
        shopTitle(product.name, size: 26),
        const SizedBox(height: 4),
        Text(fashionPrice(product, region),
            style: GoogleFonts.poppins(
                fontSize: 21, fontWeight: FontWeight.w700, color: kShopInk)),
        if (product.description.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(product.description,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                  fontSize: 14.5, height: 1.5, color: kShopMuted)),
        ],
        if (sizes.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('Choose your size',
              style: GoogleFonts.inter(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: kShopInk)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in sizes)
              OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      foregroundColor: kShopInk,
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      side: const BorderSide(color: kShopGoldDark),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6))),
                  onPressed: () => onOpen(s),
                  child: Text(s)),
          ]),
        ],
        const SizedBox(height: 18),
        FilledButton(
            style: shopButton(),
            onPressed: () => onOpen(null),
            child: const Text('See details')),
      ]),
    );
  }
}

/// Photo cards on a dark background.
class FashionStory extends StatelessWidget {
  final ValueChanged<String?> onShop;
  final VoidCallback onSell;
  const FashionStory({super.key, required this.onShop, required this.onSell});

  static const _cards = <(String, String, String?)>[
    ('fashion_dresses', 'Sunday Best', "Women's Fashion"),
    ('fashion_bags', 'Finishing Touch', 'Shoes and Accessories'),
    ('fashion_tailored', 'Made for You', 'Tailoring and Custom Wear'),
    ('fashion_mirror', 'Mirror Moment', null),
  ];

  @override
  Widget build(BuildContext context) => TornPaper(
        color: kShopNight,
        padding: const EdgeInsets.fromLTRB(18, 34, 18, 40),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          shopScript('Style your way', size: 40, color: kShopGold),
          Text('One shop. Every side of you.',
              style: GoogleFonts.inter(fontSize: 15, color: kShopCard)),
          const SizedBox(height: 14),
          OutlinedButton(
              style: shopOutline(light: true),
              onPressed: onSell,
              child: const Text('Sell with us')),
          const SizedBox(height: 26),
          LayoutBuilder(builder: (context, box) {
            final columns = box.maxWidth >= 640 ? 4 : 2;
            final width = (box.maxWidth - 14 * (columns - 1)) / columns;
            return Wrap(spacing: 14, runSpacing: 20, children: [
              for (final (i, (image, title, category)) in _cards.indexed)
                Transform.rotate(
                  angle: i.isEven ? -.03 : .035,
                  child: Material(
                    color: kShopCard,
                    child: InkWell(
                      onTap: () => onShop(category),
                      child: Container(
                        width: width,
                        padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
                        child: Column(children: [
                          AspectRatio(
                              aspectRatio: .8,
                              child: Image.asset('assets/images/$image.jpg',
                                  fit: BoxFit.cover,
                                  excludeFromSemantics: true)),
                          const SizedBox(height: 4),
                          FittedBox(
                              fit: BoxFit.scaleDown,
                              child:
                                  shopScript(title, size: 27, color: kShopInk)),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]);
          }),
        ]),
      );
}

/// How to order, and the questions people ask most.
class FashionHelp extends StatelessWidget {
  const FashionHelp({super.key});

  static const _steps = [
    (
      'Pick your item',
      'Choose your size and colour, then add it to your cart.'
    ),
    (
      'Send it on WhatsApp',
      'Fill in your details and we write the message. You just press Send.'
    ),
    (
      'We agree and deliver',
      'We call or text you to agree the price, the payment and the delivery.'
    ),
  ];
  static const _questions = [
    (
      'How do I pay?',
      'Nothing is charged in the app. We agree the final price with you by phone or in person, then send you how to pay TEHCS.'
    ),
    (
      'How does delivery work?',
      'Choose delivery or collection when you order. We agree the delivery cost and time with you before we send anything.'
    ),
    (
      'How do I choose my size?',
      'If you are not sure, open the item and tap Ask on WhatsApp. For custom wear, tell us your measurements when you order.'
    ),
    (
      'Who sells the clothes?',
      'TEHCS, and sellers we have approved. The seller\'s name is on every item, and you always pay TEHCS.'
    ),
  ];

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 30, 18, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          shopTitle('How to order'),
          const SizedBox(height: 14),
          for (final (i, (title, text)) in _steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(
                    radius: 18,
                    backgroundColor: kShopInk,
                    child: Text('${i + 1}',
                        textScaler: TextScaler.noScaling,
                        style: GoogleFonts.playfairDisplay(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: kShopCard))),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            style: GoogleFonts.inter(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: kShopInk)),
                        const SizedBox(height: 2),
                        Text(text,
                            style: GoogleFonts.inter(
                                fontSize: 14, height: 1.5, color: kShopMuted)),
                      ]),
                ),
              ]),
            ),
          const SizedBox(height: 16),
          shopTitle('Common questions'),
          const SizedBox(height: 6),
          for (final (question, answer) in _questions)
            Theme(
              data: Theme.of(context)
                  .copyWith(dividerColor: const Color(0xFFC9B598)),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 16),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                iconColor: kShopInk,
                collapsedIconColor: kShopInk,
                title: Text(question,
                    style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: kShopInk)),
                children: [
                  Text(answer,
                      style: GoogleFonts.inter(
                          fontSize: 14.5, height: 1.55, color: kShopMuted)),
                ],
              ),
            ),
        ]),
      );
}
