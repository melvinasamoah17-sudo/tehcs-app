import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/exchange_rate.dart';
import '../../services/region_service.dart';
import '../../services/store_service.dart';
import '../../theme/dash_theme.dart';

/// Product photo, or a basket when there is none or it can't load.
class StorePhoto extends StatelessWidget {
  final String? url;
  final double? size;
  final BoxFit fit;
  const StorePhoto(this.url, {super.key, this.size, this.fit = BoxFit.cover});

  @override
  Widget build(BuildContext context) {
    final empty = Container(
      width: size,
      height: size,
      color: Dash.light,
      alignment: Alignment.center,
      child: Icon(Icons.shopping_basket_outlined,
          color: Dash.textMute, size: 28),
    );
    if (url == null) return empty;
    return Image.network(url!,
        width: size,
        height: size,
        fit: fit,
        // Photos are large; decode them near the size shown to save memory.
        cacheWidth: size == null
            ? 700
            : (size! * MediaQuery.devicePixelRatioOf(context)).round(),
        // Many store photos are 1-3 MB, so show something while they arrive.
        frameBuilder: (_, image, frame, __) => frame == null ? empty : image,
        errorBuilder: (_, __, ___) => empty);
  }
}

/// "GH₵ 85.00", with the old price crossed out when it's on offer.
class StorePrice extends StatelessWidget {
  final StoreProduct product;
  final AppRegion region;
  final double fontSize;
  const StorePrice(this.product, this.region, {super.key, this.fontSize = 15});

  @override
  Widget build(BuildContext context) {
    final price = product.priceIn(region), was = product.wasIn(region);
    return Text.rich(
      TextSpan(
        text: price == null ? 'Ask for price' : storeMoney(price, region),
        style: GoogleFonts.poppins(
            fontSize: price == null ? fontSize - 2 : fontSize,
            fontWeight: FontWeight.w700,
            color: price == null ? Dash.textMid : Dash.text),
        children: [
          if (was != null)
            TextSpan(
              text: '  ${storeMoney(was, region)}',
              style: GoogleFonts.inter(
                  fontSize: fontSize - 4,
                  fontWeight: FontWeight.w400,
                  color: Dash.textMid,
                  decoration: TextDecoration.lineThrough),
            ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// Says where prices in pounds come from. The rate service asks for the link.
class RateCredit extends StatelessWidget {
  final Iterable<StoreProduct> products;
  const RateCredit(this.products, {super.key});

  @override
  Widget build(BuildContext context) {
    final rate = ExchangeRate.ghsPerGbp.value;
    if (rate == null ||
        !RegionService.current.isUK ||
        !products.any((p) => p.converted)) {
      return const SizedBox.shrink();
    }
    return InkWell(
      onTap: () => launchUrl(ExchangeRate.credit,
          mode: LaunchMode.externalApplication),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text.rich(
          TextSpan(
              text:
                  'Prices in £ follow today’s rate: £1 = GH₵ ${rate.toStringAsFixed(2)}. ',
              children: const [
                TextSpan(
                    text: 'Rates By Exchange Rate API',
                    style: TextStyle(decoration: TextDecoration.underline))
              ]),
          style: GoogleFonts.inter(fontSize: 12, color: Dash.textMid),
        ),
      ),
    );
  }
}

class StoreStepper extends StatelessWidget {
  final StoreProduct product;
  final int quantity;
  final ValueChanged<int> onChanged;
  const StoreStepper(
      {super.key,
      required this.product,
      required this.quantity,
      required this.onChanged});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton.filledTonal(
            tooltip: 'One fewer ${product.name}',
            onPressed: () => onChanged(quantity - 1),
            icon: Icon(
                quantity == 1
                    ? Icons.delete_outline_rounded
                    : Icons.remove_rounded,
                size: 18),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 24),
            child: Text('$quantity',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                    fontSize: 15, fontWeight: FontWeight.w700)),
          ),
          IconButton.filledTonal(
            tooltip: 'One more ${product.name}',
            onPressed: quantity >= product.maxQuantity
                ? null
                : () => onChanged(quantity + 1),
            icon: const Icon(Icons.add_rounded, size: 18),
          ),
        ],
      );
}
