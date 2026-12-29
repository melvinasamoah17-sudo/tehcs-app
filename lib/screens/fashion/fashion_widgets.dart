import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/fashion_service.dart';
import '../../services/region_service.dart';
import '../../theme/app_theme.dart';
import '../main_screen.dart';

const kFashionColor = Color(0xFF9D174D);

IconData fashionCategoryIcon(String c) => switch (c) {
      "Women's Fashion" => Icons.woman_rounded,
      "Men's Fashion" => Icons.man_rounded,
      "Children's Fashion" => Icons.child_care_rounded,
      'Shoes and Accessories' => Icons.shopping_bag_outlined,
      'Wigs and Hair Extensions' => Icons.face_3_outlined,
      'Tailoring and Custom Wear' => Icons.content_cut_rounded,
      _ => Icons.checkroom_rounded,
    };

/// Product photo, or a hanger when there is none or it can't load.
class FashionPhoto extends StatelessWidget {
  final String? url;
  final double? width, height;
  final String? label;
  const FashionPhoto(this.url,
      {super.key, this.width, this.height, this.label});

  @override
  Widget build(BuildContext context) {
    final empty = Container(
      width: width,
      height: height,
      color: AppTheme.light,
      alignment: Alignment.center,
      child: const Icon(Icons.checkroom_rounded,
          color: AppTheme.textMute, size: 30),
    );
    if (url == null || url!.isEmpty) return empty;
    final shown = width != null && width!.isFinite ? width! : 400;
    return Image.network(url!,
        width: width,
        height: height,
        fit: BoxFit.cover,
        semanticLabel: label,
        excludeFromSemantics: label == null,
        // Decode near the size shown to save memory.
        cacheWidth: (shown * MediaQuery.devicePixelRatioOf(context)).round(),
        frameBuilder: (_, image, frame, __) => frame == null ? empty : image,
        errorBuilder: (_, __, ___) => empty);
  }
}

String fashionPrice(FashionProduct p, AppRegion r) {
  final price = p.priceIn(r);
  return price == null ? 'Ask for price' : fashionMoney(price, currencyOf(r));
}

/// Shows what went wrong, or [done] when nothing did.
Future<bool> fashionDo(BuildContext context, Future<void> Function() work,
    {String? done}) async {
  final messenger = ScaffoldMessenger.of(context);
  String? message = done;
  var ok = true;
  try {
    await work();
  } on FashionException catch (e) {
    message = e.message;
    ok = false;
  } catch (_) {
    message = 'Something went wrong. Please try again.';
    ok = false;
  }
  if (message != null) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
  return ok;
}

/// Goes back to the app's main page and opens Chat.
void fashionChat(BuildContext context) {
  final nav = Navigator.of(context);
  final messengerContext = nav.context;
  nav.popUntil((r) => r.isFirst);
  MainScreen.openChat(messengerContext);
}

class FashionMessage extends StatelessWidget {
  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onAction;
  const FashionMessage(this.icon, this.text,
      {super.key, this.action, this.onAction});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 42, color: AppTheme.textMute),
            const SizedBox(height: 12),
            Text(text,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                    fontSize: 14.5,
                    height: 1.45,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? Colors.white70
                        : AppTheme.textMid)),
            if (action != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: OutlinedButton(
                    onPressed: onAction,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Text(action!),
                    )),
              ),
          ]),
        ),
      );
}

/// White app bar used by the shop pages.
AppBar fashionBar(String title, {List<Widget>? actions}) => AppBar(
      backgroundColor: AppTheme.white,
      foregroundColor: AppTheme.navyDark,
      surfaceTintColor: Colors.transparent,
      title: Text(title,
          style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppTheme.navyDark)),
      actions: actions,
    );

ButtonStyle fashionButton() => FilledButton.styleFrom(
    backgroundColor: kFashionColor,
    foregroundColor: Colors.white,
    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
    textStyle: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600));

/// Amount picker for one size and colour.
class FashionStepper extends StatelessWidget {
  final String name;
  final int quantity, max;
  final int min;
  final ValueChanged<int> onChanged;
  const FashionStepper(
      {super.key,
      required this.name,
      required this.quantity,
      required this.max,
      this.min = 0,
      required this.onChanged});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton.filledTonal(
            tooltip: 'One fewer $name',
            onPressed: quantity <= min ? null : () => onChanged(quantity - 1),
            icon: Icon(
                quantity == 1 && min == 0
                    ? Icons.delete_outline_rounded
                    : Icons.remove_rounded,
                size: 18),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 26),
            child: Text('$quantity',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                    fontSize: 15, fontWeight: FontWeight.w700)),
          ),
          IconButton.filledTonal(
            tooltip: 'One more $name',
            onPressed: quantity >= max ? null : () => onChanged(quantity + 1),
            icon: const Icon(Icons.add_rounded, size: 18),
          ),
        ],
      );
}
