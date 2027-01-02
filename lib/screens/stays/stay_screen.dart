import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/push_service.dart';
import '../../services/stay_booking.dart';
import '../../services/stay_service.dart';
import '../../theme/dash_theme.dart';
import '../fashion/fashion_widgets.dart' show fashionChat;
import 'stay_book_screen.dart';
import 'stay_feedback.dart';
import 'stay_widgets.dart';

/// Everything about one place.
class StayScreen extends StatefulWidget {
  final StayProperty property;
  final StaySettings settings;

  /// The owner looks at their own place: no button to ask about it.
  final bool own;
  final StayService? service;

  /// What the customer looked for.
  final StayDates? dates;
  final int guests;
  const StayScreen(
      {super.key,
      required this.property,
      required this.settings,
      this.own = false,
      this.service,
      this.dates,
      this.guests = 1});

  @override
  State<StayScreen> createState() => _StayScreenState();
}

class _StayScreenState extends State<StayScreen> {
  int _photo = 0;

  Future<void> _map() async {
    final p = widget.property;
    await launchUrl(
        Uri.https('www.google.com', '/maps/search/',
            {'api': '1', 'query': '${p.lat},${p.lng}'}),
        mode: LaunchMode.externalApplication);
  }

  Widget _part(String title, List<Widget> children) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: stayTitle(17)),
          const SizedBox(height: 8),
          ...children,
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final p = widget.property;
    return Scaffold(
      backgroundColor: Dash.plain,
      appBar: stayBar(p.type),
      bottomNavigationBar: widget.own
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(children: [
                  IconButton.outlined(
                      tooltip: 'Ask TEHCS about this place',
                      onPressed: () => fashionChat(context),
                      icon: Icon(Icons.chat_bubble_outline_rounded,
                          color: stayInk)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                        style: stayButton(),
                        onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => StayBookScreen(
                                    service: widget.service ??
                                        StayService.instance,
                                    property: p,
                                    settings: widget.settings,
                                    dates: widget.dates,
                                    guests: widget.guests,
                                    askForAlerts: PushService.init))),
                        child: const Text('Choose dates')),
                  ),
                ]),
              ),
            ),
      body: ListView(padding: const EdgeInsets.only(bottom: 28), children: [
        AspectRatio(
          aspectRatio: 1.4,
          child: p.images.isEmpty
              ? const FashionPhoto(null, icon: Icons.home_work_outlined)
              : PageView(
                  onPageChanged: (i) => setState(() => _photo = i),
                  children: [
                      for (final (i, u) in p.images.indexed)
                        FashionPhoto(u,
                            icon: Icons.home_work_outlined,
                            width: double.infinity,
                            label:
                                'Photo ${i + 1} of ${p.images.length} of ${p.title}')
                    ]),
        ),
        if (p.images.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Photo ${_photo + 1} of ${p.images.length}',
                textAlign: TextAlign.center, style: staySmall),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.title, style: stayTitle(21)),
            const SizedBox(height: 4),
            Text(
                [p.area, p.city, p.region, p.country]
                    .where((s) => s.isNotEmpty)
                    .join(', '),
                style: stayBody),
            Text(p.rooms, style: stayBody),
            StayRating(p),
            const SizedBox(height: 12),
            StayPrices(p, widget.settings, size: 21),
            if (p.minNights > 1)
              Text('Stay at least ${p.minNights} nights', style: staySmall),
          ]),
        ),
        if (p.description.isNotEmpty)
          _part('About this place', [Text(p.description, style: stayBody)]),
        if (p.facilities.isNotEmpty)
          _part('What it has', [
            for (final f in p.facilities)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  Icon(stayFacilityIcon(f), size: 21, color: stayInk),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Text(f,
                          style: GoogleFonts.inter(
                              fontSize: 15, color: Dash.text))),
                ]),
              )
          ]),
        if (p.reviews > 0)
          _part('What guests say', [
            StayReviews(
                service: widget.service ?? StayService.instance,
                propertyId: p.id)
          ]),
        _part('Where it is', [
          Text('You get the exact address once your stay is confirmed.',
              style: stayBody),
          if (p.lat != null && p.lng != null)
            TextButton.icon(
                style: TextButton.styleFrom(
                    foregroundColor: stayInk, padding: EdgeInsets.zero),
                onPressed: _map,
                icon: const Icon(Icons.map_outlined),
                label: const Text('See roughly where on the map')),
        ]),
        _part('Good to know', [
          Text(
              [
                'Check in from ${p.checkIn}. Check out by ${p.checkOut}.',
                if (p.houseRules.isNotEmpty) p.houseRules,
              ].join('\n'),
              style: stayBody),
        ]),
        _part('If you cancel',
            [Text(widget.settings.cancellation, style: stayBody)]),
        if (p.ownerName.isNotEmpty)
          _part('Your host', [
            Text('${p.ownerName}. TEHCS checked this place before showing it.',
                style: stayBody)
          ]),
      ]),
    );
  }
}
