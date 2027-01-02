import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/stay_booking.dart';
import '../../services/stay_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/dash_theme.dart';
import '../fashion/fashion_widgets.dart' show fashionChat;
import 'stay_widgets.dart';

Color _stateColor(StayBooking b) => switch (b.status) {
      'confirmed' => stayInk,
      'declined' || 'cancelled' => AppTheme.red,
      _ => Dash.textMid,
    };

/// The stays the customer asked for: what comes first, then the past.
class MyStaysScreen extends StatefulWidget {
  final StayService? service;
  final StaySettings settings;
  final bool justSent;
  const MyStaysScreen(
      {super.key,
      this.service,
      this.settings = const StaySettings(),
      this.justSent = false});

  @override
  State<MyStaysScreen> createState() => _MyStaysScreenState();
}

class _MyStaysScreenState extends State<MyStaysScreen> {
  late final _service = widget.service ?? StayService.instance;
  late final _feed = _service.myStays();

  Future<void> _cancel(StayBooking b) async {
    final asked = b.status == 'requested';
    final sure = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Cancel this stay?'),
              content: Text(asked
                  ? 'Your request for “${b.title}” is taken back. You have not paid anything for it.'
                  : '${b.refundNow(widget.settings)} TEHCS cancels “${b.title}” and contacts you about any money.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Keep it')),
                TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Cancel the stay',
                        style: TextStyle(color: AppTheme.red))),
              ],
            ));
    if (sure == true && mounted) {
      await stayDo(context, () => _service.cancel(b),
          done: asked ? 'Cancelled' : 'TEHCS got your request to cancel');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Dash.page,
        appBar: stayBar('My stays'),
        body: StreamBuilder(
          stream: _feed,
          builder: (context, s) {
            if (s.hasError) {
              return const FashionMessage(Icons.cloud_off_rounded,
                  'Your stays could not be loaded. Check your internet and open this page again.');
            }
            final list = s.data;
            if (list == null) {
              return Center(child: CircularProgressIndicator(color: stayInk));
            }
            return ListView(padding: const EdgeInsets.all(16), children: [
              if (widget.justSent)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                      color: kStayColor,
                      borderRadius: BorderRadius.circular(14)),
                  child: Text(
                      'Your request was sent. TEHCS checks with the host and contacts you. The dates are yours once it says “Confirmed”.',
                      style: GoogleFonts.inter(
                          fontSize: 14.5,
                          height: 1.45,
                          fontWeight: FontWeight.w600,
                          color: Colors.white)),
                ),
              if (list.isEmpty)
                const FashionMessage(Icons.luggage_outlined,
                    'You have not asked for a stay yet.'),
              for (final b in list) _card(b),
            ]);
          },
        ),
      );

  Widget _card(StayBooking b) => StayBookingBox(b, children: [
        Text(stayMoney(b.total, b.currency), style: stayTitle(15)),
        if (b.reason.isNotEmpty) Text(b.reason, style: stayBody),
        if (b.status == 'confirmed') ...[
          if (b.payInfo.isNotEmpty) Text(b.payInfo, style: stayBody),
          if (b.address.isNotEmpty && !b.finished) ...[
            const SizedBox(height: 8),
            Text('Address', style: stayTitle(14)),
            SelectableText(b.address, style: stayBody),
            if (b.lat != null && b.lng != null)
              TextButton.icon(
                  style: TextButton.styleFrom(
                      foregroundColor: stayInk, padding: EdgeInsets.zero),
                  onPressed: () => launchUrl(
                      Uri.https('www.google.com', '/maps/search/',
                          {'api': '1', 'query': '${b.lat},${b.lng}'}),
                      mode: LaunchMode.externalApplication),
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Open the map')),
          ],
        ],
        if (b.coming)
          Wrap(spacing: 4, children: [
            TextButton(
                onPressed: () => fashionChat(context),
                child: const Text('Message TEHCS')),
            if (b.status != 'cancel_asked')
              TextButton(
                  onPressed: () => _cancel(b),
                  child: const Text('Cancel',
                      style: TextStyle(color: AppTheme.red))),
          ]),
      ]);
}

/// The frame of one booking, for guests and for owners.
class StayBookingBox extends StatelessWidget {
  final StayBooking booking;
  final List<Widget> children;
  const StayBookingBox(this.booking, {super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final nights = b.dates.nights;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: Dash.card,
          border: Border.all(color: Dash.border),
          borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(b.state,
            style: staySmall.copyWith(
                fontWeight: FontWeight.w700, color: _stateColor(b))),
        Text(b.title, style: stayTitle()),
        Text('${b.city} · booking ${b.ref}', style: staySmall),
        const SizedBox(height: 8),
        Text('${b.dates}', style: stayBody.copyWith(color: Dash.text)),
        Text(
            '${nights == 1 ? '1 night' : '$nights nights'}, ${b.guests == 1 ? '1 guest' : '${b.guests} guests'}',
            style: stayBody),
        const SizedBox(height: 4),
        ...children,
      ]),
    );
  }
}

/// What guests ask for at the owner's places.
class StayRequestsScreen extends StatefulWidget {
  final StayService service;
  const StayRequestsScreen({super.key, required this.service});

  @override
  State<StayRequestsScreen> createState() => _StayRequestsScreenState();
}

class _StayRequestsScreenState extends State<StayRequestsScreen> {
  late final _feed = widget.service.forMyPlaces();

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Dash.page,
        appBar: stayBar('Guests at my places'),
        body: StreamBuilder(
          stream: _feed,
          builder: (context, s) {
            if (s.hasError) {
              return const FashionMessage(Icons.cloud_off_rounded,
                  'This page could not be loaded. Check your internet and open it again.');
            }
            final list = s.data;
            if (list == null) {
              return Center(child: CircularProgressIndicator(color: stayInk));
            }
            return ListView(padding: const EdgeInsets.all(16), children: [
              if (list.isEmpty)
                const FashionMessage(Icons.luggage_outlined,
                    'Nobody has asked for one of your places yet.'),
              for (final b in list)
                StayBookingBox(b, children: [
                  Text('Guest: ${b.guestName}', style: stayBody),
                  if (b.note.isNotEmpty) Text('“${b.note}”', style: stayBody),
                  if (b.status == 'requested' && !b.tooLate) ...[
                    const SizedBox(height: 8),
                    Text(
                        switch (b.ownerSays) {
                          'yes' =>
                            'You said: it is free. TEHCS confirms it with the guest.',
                          'no' => 'You said: it is not free.',
                          _ => 'Is your place free on these nights?',
                        },
                        style: stayTitle(14)),
                    Wrap(spacing: 8, children: [
                      if (b.ownerSays != 'yes')
                        FilledButton(
                            style: stayButton(),
                            onPressed: () => _answer(b, true),
                            child: const Text('Yes, it is free')),
                      if (b.ownerSays != 'no')
                        OutlinedButton(
                            onPressed: () => _answer(b, false),
                            child: const Text('No')),
                    ]),
                  ],
                ]),
            ]);
          },
        ),
      );

  Future<void> _answer(StayBooking b, bool free) =>
      stayDo(context, () => widget.service.answer(b, free),
          done: 'TEHCS got your answer');
}
