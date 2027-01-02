import 'package:flutter/material.dart';

import '../../services/payment_service.dart' show Money;
import '../../services/stay_booking.dart';
import '../../services/stay_money.dart';
import '../../services/stay_service.dart';
import '../../theme/dash_theme.dart';
import '../fashion/fashion_widgets.dart';
import 'my_stays_screen.dart' show StayBookingBox;
import 'stay_widgets.dart';

/// What the owner earns: what TEHCS still pays, what it paid, and where to.
class StayEarningsScreen extends StatefulWidget {
  final StayService service;
  const StayEarningsScreen({super.key, required this.service});

  @override
  State<StayEarningsScreen> createState() => _StayEarningsScreenState();
}

class _StayEarningsScreenState extends State<StayEarningsScreen> {
  late final _payouts = widget.service.payouts();
  late final _bookings = widget.service.forMyPlaces();
  late final _payTo = widget.service.payTo();

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Dash.page,
        appBar: stayBar('My earnings'),
        body: StreamBuilder(
          stream: _payouts,
          builder: (context, p) => StreamBuilder(
              stream: _bookings,
              builder: (context, b) {
                if (p.hasError || b.hasError) {
                  return const FashionMessage(Icons.cloud_off_rounded,
                      'Your earnings could not be loaded. Check your internet and open this page again.');
                }
                if (p.data == null || b.data == null) {
                  return Center(
                      child: CircularProgressIndicator(color: stayInk));
                }
                return _page(p.data!, b.data!);
              }),
        ),
      );

  Widget _page(List<StayPayout> payouts, List<StayBooking> bookings) {
    final byId = {for (final p in payouts) p.id: p};
    final list = [
      for (final b in bookings)
        if (byId[b.id] case final p? when p.status != 'none') (b, p)
    ];
    // [still to get, got] for each currency.
    final sums = <String, List<int>>{};
    for (final (b, p) in list) {
      if (!p.paid && !b.payState.paid) continue;
      sums.putIfAbsent(p.currency, () => [0, 0])[p.paid ? 1 : 0] +=
          p.share(b).amount;
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      StreamBuilder(stream: _payTo, builder: (_, s) => _where(s.data)),
      const SizedBox(height: 16),
      for (final MapEntry(key: c, value: [open, paid]) in sums.entries) ...[
        Text('TEHCS still pays you ${Money(open, c)}', style: stayTitle()),
        Text('Paid to you so far: ${Money(paid, c)}', style: stayBody),
        const SizedBox(height: 16),
      ],
      if (list.isEmpty)
        const FashionMessage(Icons.payments_outlined,
            'You see your money here once a stay at your place is confirmed.'),
      for (final (b, p) in list)
        StayBookingBox(b, children: [
          Text(p.paid ? 'You got ${p.share(b)}' : 'You get ${p.share(b)}',
              style: stayTitle(15)),
          Text(
              p.paid
                  ? [
                      'Paid',
                      if (p.paidAt case final d?) 'on ${stayDate(stayDay(d))}',
                      if (p.method.isNotEmpty) 'by ${p.method}',
                      if (p.note.isNotEmpty) '(${p.note})',
                    ].join(' ')
                  : !b.payState.paid
                      ? 'The guest has not paid TEHCS yet.'
                      : b.finished || b.status == 'cancelled'
                          ? 'TEHCS pays you soon.'
                          : 'TEHCS pays you after the stay.',
              style: stayBody),
          if (b.status != 'cancelled')
            Text(
                'After the TEHCS commission of ${p.rate == p.rate.roundToDouble() ? p.rate.round() : p.rate}%${p.monthly ? ' of the first month’s rent' : ''}.',
                style: staySmall),
        ]),
    ]);
  }

  Widget _where(String? text) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: Dash.card,
            border: Border.all(color: Dash.border),
            borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Where TEHCS sends your money', style: stayTitle()),
          const SizedBox(height: 4),
          Text(
              text == null
                  ? 'Loading…'
                  : text.isEmpty
                      ? 'Please fill this in, so TEHCS can pay you.'
                      : text,
              style: stayBody),
          if (text != null)
            TextButton(
                style: TextButton.styleFrom(
                    foregroundColor: stayInk, padding: EdgeInsets.zero),
                onPressed: () => showDialog(
                    context: context,
                    builder: (_) => _PayToDialog(widget.service, text)),
                child: Text(text.isEmpty ? 'Fill in' : 'Change')),
        ]),
      );
}

class _PayToDialog extends StatefulWidget {
  final StayService service;
  final String text;
  const _PayToDialog(this.service, this.text);

  @override
  State<_PayToDialog> createState() => _PayToDialogState();
}

class _PayToDialogState extends State<_PayToDialog> {
  final _form = GlobalKey<FormState>();
  late final _text = TextEditingController(text: widget.text);
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final ok = await stayDo(
        context, () => widget.service.savePayTo(_text.text.trim()),
        done: 'Saved. TEHCS may call you to check it');
    if (!mounted) return;
    ok ? Navigator.pop(context) : setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Where should we send your money?'),
        content: Form(
          key: _form,
          child: TextFormField(
              controller: _text,
              minLines: 3,
              maxLines: 6,
              maxLength: 300,
              decoration: const InputDecoration(
                  labelText: 'Mobile money or bank account',
                  helperMaxLines: 4,
                  helperText:
                      'The number and the name on it. For a bank also the name of the bank and the sort code or branch. Never a PIN, password or card number.'),
              validator: (v) => (v ?? '').trim().isEmpty
                  ? 'Please fill this in.'
                  : null),
        ),
        actions: [
          TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: const Text('Close')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: kStayColor),
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'Please wait…' : 'Save')),
        ],
      );
}
