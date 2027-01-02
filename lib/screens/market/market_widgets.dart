import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/market_service.dart';
import '../../theme/dash_theme.dart';

export '../fashion/fashion_widgets.dart'
    show FashionMessage, FashionPhoto, FashionStepper, fashionChat;
export '../stays/stay_widgets.dart' show stayBody, staySmall, stayTitle;

const kMarketColor = Color(0xFF1B6B3A);

/// [kMarketColor] for words and icons, brighter at night.
Color get marketInk =>
    ThemeController.isDark ? const Color(0xFF86D3A2) : kMarketColor;

IconData marketIcon(String category) => switch (category) {
      'vegetables' => Icons.eco_outlined,
      'fish' => Icons.set_meal_outlined,
      'staples' => Icons.rice_bowl_outlined,
      'spices' => Icons.local_fire_department_outlined,
      'pantry' => Icons.kitchen_outlined,
      'traditional' => Icons.soup_kitchen_outlined,
      _ => Icons.shopping_basket_outlined,
    };

AppBar marketBar(String title, {List<Widget>? actions}) => AppBar(
      backgroundColor: kMarketColor,
      foregroundColor: Colors.white,
      title: Text(title,
          style: GoogleFonts.poppins(
              fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white)),
      actions: actions,
    );

ButtonStyle marketButton() => FilledButton.styleFrom(
    backgroundColor: kMarketColor,
    foregroundColor: Colors.white,
    minimumSize: const Size(48, 48),
    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
    textStyle: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600));

/// A name on the left and an amount on the right; wraps with large text.
class MarketSum extends StatelessWidget {
  final String label;
  final double amount;
  final bool strong;
  const MarketSum(this.label, this.amount, {super.key, this.strong = false});

  @override
  Widget build(BuildContext context) {
    final style = strong
        ? GoogleFonts.poppins(
            fontSize: 16, fontWeight: FontWeight.w700, color: Dash.text)
        : GoogleFonts.inter(fontSize: 14.5, height: 1.5, color: Dash.textMid);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Text(label, style: style)),
        const SizedBox(width: 12),
        Flexible(
            child: Text(marketMoney(amount),
                textAlign: TextAlign.end, style: style)),
      ]),
    );
  }
}
