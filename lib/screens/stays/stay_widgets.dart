import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/stay_service.dart';
import '../../theme/dash_theme.dart';
import '../fashion/fashion_widgets.dart';

export '../fashion/fashion_widgets.dart' show FashionMessage, FashionPhoto;

const kStayColor = Color(0xFF0F5C63);

/// [kStayColor] for words and icons, brighter at night.
Color get stayInk =>
    ThemeController.isDark ? const Color(0xFF7FD1D8) : kStayColor;

TextStyle get stayBody =>
    GoogleFonts.inter(fontSize: 14.5, height: 1.5, color: Dash.textMid);
TextStyle get staySmall =>
    GoogleFonts.inter(fontSize: 13, height: 1.4, color: Dash.textMid);
TextStyle stayTitle([double size = 16]) => GoogleFonts.poppins(
    fontSize: size,
    height: 1.3,
    fontWeight: FontWeight.w700,
    color: Dash.text);

ButtonStyle stayButton() => FilledButton.styleFrom(
    backgroundColor: kStayColor,
    foregroundColor: Colors.white,
    minimumSize: const Size(48, 48),
    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
    textStyle: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600));

AppBar stayBar(String title) => AppBar(
      backgroundColor: kStayColor,
      foregroundColor: Colors.white,
      title: Text(title,
          style: GoogleFonts.poppins(
              fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white)),
    );

IconData stayFacilityIcon(String f) => switch (f) {
      'Wi-Fi' => Icons.wifi_rounded,
      'Air conditioning' => Icons.ac_unit_rounded,
      'Heating' => Icons.thermostat_rounded,
      'Kitchen' => Icons.kitchen_outlined,
      'Hot water' => Icons.shower_outlined,
      'Washing machine' => Icons.local_laundry_service_outlined,
      'TV' => Icons.tv_rounded,
      'Workspace' => Icons.laptop_mac_rounded,
      'Parking' => Icons.local_parking_rounded,
      'Security' => Icons.security_rounded,
      'Backup power' => Icons.bolt_rounded,
      'Water storage' => Icons.water_drop_outlined,
      'Lift' => Icons.elevator_outlined,
      'Balcony' => Icons.balcony_rounded,
      'Garden' => Icons.yard_outlined,
      'Swimming pool' => Icons.pool_rounded,
      'Gym' => Icons.fitness_center_rounded,
      'Cot' => Icons.crib_outlined,
      'Step-free access' => Icons.accessible_rounded,
      'Smoke alarm' => Icons.sensors_rounded,
      _ => Icons.check_rounded,
    };

/// Runs [work] and shows what happened. Returns whether it worked.
Future<bool> stayDo(BuildContext context, Future<void> Function() work,
    {String? done}) async {
  final messenger = ScaffoldMessenger.of(context);
  String? message = done;
  var ok = true;
  try {
    await work();
  } on StayException catch (e) {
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

/// "★ 4.8 (12 reviews)", or nothing without reviews.
class StayRating extends StatelessWidget {
  final StayProperty property;
  const StayRating(this.property, {super.key});

  
  Widget build(BuildContext context) {
    final p = property;
    if (p.rating == null || p.reviews == 0) return const SizedBox.shrink();
    final count = p.reviews == 1 ? '1 review' : '${p.reviews} reviews';
    return Semantics(
      label: '${p.rating} of 5 stars, $count',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.star_rounded, size: 18, color: stayInk),
          const SizedBox(width: 4),
          Flexible(
              child: Text('${p.rating!.toStringAsFixed(1)} ($count)',
                  style: staySmall.copyWith(
                      fontWeight: FontWeight.w700, color: Dash.text))),
        ]),
      ),
    );
  }
}

/// "GH₵ 450 a night", with the other prices smaller below.
class StayPrices extends StatelessWidget {
  final StayProperty property;
  final StaySettings settings;
  final double size;
  const StayPrices(this.property, this.settings, {super.key, this.size = 16});

  @override
  Widget build(BuildContext context) {
    final prices = property.prices(settings);
    if (prices.isEmpty) return const SizedBox.shrink();
    final (first, unit) = prices.first;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text.rich(TextSpan(children: [
        TextSpan(text: first, style: stayTitle(size)),
        TextSpan(text: ' a $unit', style: stayBody),
      ])),
      if (prices.length > 1)
        Text([for (final (p, u) in prices.skip(1)) '$p a $u'].join(' · '),
            style: staySmall),
    ]);
  }
}

class StayCard extends StatelessWidget {
  final StayProperty property;
  final StaySettings settings;
  final VoidCallback onTap;

  /// What the chosen dates cost, instead of the prices by night.
  final ({int nights, double price})? total;

  /// Extra lines under the place, for the owner's own list.
  final Widget? below;
  const StayCard(
      {super.key,
      required this.property,
      required this.settings,
      required this.onTap,
      this.total,
      this.below});

  @override
  Widget build(BuildContext context) => Card(
        color: Dash.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 16),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
            side: BorderSide(color: Dash.border),
            borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InkWell(
            onTap: onTap,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AspectRatio(
                    aspectRatio: 1.7,
                    child: FashionPhoto(property.images.firstOrNull,
                        icon: Icons.home_work_outlined,
                        width: double.infinity),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(property.title, style: stayTitle()),
                          const SizedBox(height: 2),
                          Text('${property.type} in ${property.where}',
                              style: staySmall),
                          StayRating(property),
                          const SizedBox(height: 6),
                          Text(property.rooms, style: staySmall),
                          const SizedBox(height: 10),
                          if (total == null)
                            StayPrices(property, settings)
                          else
                            Text.rich(TextSpan(children: [
                              TextSpan(
                                  text: stayMoney(
                                      total!.price, property.currency),
                                  style: stayTitle()),
                              TextSpan(
                                  text: total!.nights == 1
                                      ? ' for 1 night'
                                      : ' for ${total!.nights} nights',
                                  style: stayBody),
                            ])),
                        ]),
                  ),
                ]),
          ),
          if (below != null) below!,
        ]),
      );
}
