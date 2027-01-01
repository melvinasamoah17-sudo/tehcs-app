import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../screens/payment/payment_screen.dart';
import '../services/payment_service.dart';
import '../theme/dash_theme.dart';

/// Tells [builder] whether customers can pay online in [currency] right now.
class PayOnlineOpen extends StatefulWidget {
  final String currency;

  /// Null when nobody is signed in, so that nothing can be paid.
  final PaymentService? service;
  final Widget Function(BuildContext context, bool open) builder;
  const PayOnlineOpen(
      {super.key,
      required this.currency,
      required this.service,
      required this.builder});

  @override
  State<PayOnlineOpen> createState() => _PayOnlineOpenState();
}

class _PayOnlineOpenState extends State<PayOnlineOpen> {
  late Stream<bool>? _open = widget.service?.open(widget.currency);

  @override
  void didUpdateWidget(PayOnlineOpen old) {
    super.didUpdateWidget(old);
    if (old.currency != widget.currency || old.service != widget.service) {
      _open = widget.service?.open(widget.currency);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<bool>(
      stream: _open, builder: (c, s) => widget.builder(c, s.data == true));
}

/// Pay now, or what was paid, for one booking or order. Shows nothing while
/// there is nothing to pay or paying in the app is switched off.
class PayBox extends StatefulWidget {
  /// 'booking', or 'fashion' for an order from any of the shops.
  final String kind;
  final String id;
  final PayState state;

  /// What is to be paid, or null when that is not agreed yet.
  final Money? due;
  final PaymentService? service;
  const PayBox(
      {super.key,
      required this.kind,
      required this.id,
      required this.state,
      this.due,
      this.service});

  @override
  State<PayBox> createState() => _PayBoxState();
}

class _PayBoxState extends State<PayBox> with WidgetsBindingObserver {
  late final _service = widget.service ?? PaymentService.instance;
  String? _waiting, _problem;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from the payment page.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed && _waiting != null && !_busy) _check();
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await work();
    } on PaymentException catch (e) {
      _problem = e.message;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _pay() => _run(() async {
        _waiting = await _service.pay(widget.kind, widget.id);
        if (_waiting == null) _problem = 'This is already paid. Thank you.';
      });

  Future<void> _check([String? id]) => _run(() async {
        final status = await _service.check(id ?? _waiting!);
        if (status == 'pending' || status == 'expired') {
          _problem = 'This is not paid yet. You can try again.';
        }
        _waiting = null;
      });

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    if (s.paid || s.givenBack) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(children: [
          Icon(s.paid ? Icons.check_circle_rounded : Icons.undo_rounded,
              size: 20, color: s.paid ? Dash.green : Dash.textMid),
          const SizedBox(width: 8),
          Expanded(
              child: Text(
                  [
                    if (s.givenBack)
                      'Given back: ${s.money}'
                    else
                      'Paid: ${s.money}',
                    if (s.status == 'part_refunded')
                      '${Money(s.refunded, s.currency)} given back',
                    if (s.test) 'test',
                  ].join(' · '),
                  style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Dash.text))),
          TextButton(
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) =>
                          ReceiptScreen(id: s.id, service: _service))),
              child: const Text('Receipt')),
        ]),
      );
    }
    if (s.onItsWay) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              _problem ??
                  'Your payment of ${s.money} is on its way. This way to pay can take a few days, so please do not pay again.',
              style: GoogleFonts.inter(
                  fontSize: 14, height: 1.4, color: Dash.text)),
          TextButton(
              onPressed: _busy ? null : () => _check(s.id),
              child: Text(_busy ? 'Please wait…' : 'Check again')),
        ]),
      );
    }
    final due = widget.due;
    if (due == null) return const SizedBox.shrink();
    return PayOnlineOpen(
      currency: due.currency,
      service: _service,
      builder: (_, open) => !open
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton.icon(
                      onPressed: _busy ? null : _pay,
                      icon: const Icon(Icons.lock_outline_rounded, size: 18),
                      label: Text(_busy ? 'Please wait…' : 'Pay $due now',
                          textAlign: TextAlign.center),
                      style: FilledButton.styleFrom(
                          backgroundColor: Dash.fill,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              vertical: 13, horizontal: 16),
                          textStyle: GoogleFonts.poppins(
                              fontSize: 15, fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(height: 6),
                    Text(
                        _problem ??
                            'Pay safely on Stripe’s page, by card or another way shown there. TEHCS never sees your card number.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                            fontSize: 12.5,
                            color: _problem == null
                                ? Dash.textMid
                                : Dash.red)),
                  ]),
            ),
    );
  }
}
