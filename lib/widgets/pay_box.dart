import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../screens/payment/payment_screen.dart';
import '../services/payment_service.dart';
import '../theme/dash_theme.dart';

/// Pay now, or what was paid, for one booking or order. Shows nothing while
/// there is nothing to pay or paying in the app is switched off.
class PayBox extends StatefulWidget {
  /// 'booking' or 'fashion'.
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
  Stream<bool>? _open;
  String? _openFor, _waiting, _problem;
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

  Future<void> _check() => _run(() async {
        final status = await _service.check(_waiting!);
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
    final due = widget.due;
    if (due == null) return const SizedBox.shrink();
    if (_openFor != due.currency) {
      _openFor = due.currency;
      _open = _service.open(due.currency);
    }
    return StreamBuilder<bool>(
      stream: _open,
      builder: (_, snap) => snap.data != true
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
                            'Pay safely by card, Apple Pay or Google Pay on Stripe’s page. TEHCS never sees your card number.',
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
