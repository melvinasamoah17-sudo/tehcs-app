import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../screens/payment/payment_screen.dart';
import '../screens/store/store_screen.dart' show openStoreWhatsApp;
import '../services/payment_service.dart';
import '../services/region_service.dart';
import '../services/store_service.dart' show storeWhatsApp;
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

/// How the customer wants to pay, at a checkout: on the payment page, or
/// another way that is agreed on WhatsApp. Goes inside a [Form].
class PayWays extends StatefulWidget {
  /// The ways to choose from on WhatsApp, such as a bank transfer.
  final List<String> others;

  /// Whether paying online can be chosen.
  final bool online;

  /// [payOnline], one of [others], or null while nothing is chosen.
  final String? value;
  final ValueChanged<String?> onChanged;
  const PayWays(
      {super.key,
      required this.others,
      required this.online,
      required this.value,
      required this.onChanged});

  @override
  State<PayWays> createState() => _PayWaysState();
}

class _PayWaysState extends State<PayWays> {
  bool _whatsApp = false;

  Widget _card(IconData icon, String title, String text, bool on,
          VoidCallback onTap) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Semantics(
          inMutuallyExclusiveGroup: true,
          checked: on,
          child: Material(
            color: Dash.card,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                    color: on ? Dash.accent : Dash.border, width: on ? 2 : 1)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Icon(icon, color: on ? Dash.accent : Dash.textMid),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title,
                              style: GoogleFonts.poppins(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: Dash.text)),
                          Text(text,
                              style: GoogleFonts.inter(
                                  fontSize: 13,
                                  height: 1.35,
                                  color: Dash.textMid)),
                        ]),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                      on
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 20,
                      color: on ? Dash.accent : Dash.textMid),
                ]),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final byCard = widget.online && widget.value == payOnline;
    final chat = !byCard && (_whatsApp || widget.value != null);
    return FormField<String>(
      validator: (_) => widget.value != null
          ? null
          : widget.online && chat
              ? 'Please choose one of these ways to pay.'
              : 'Please choose how to pay.',
      builder: (state) {
        void choose(String? v) {
          setState(() => _whatsApp = v != payOnline);
          widget.onChanged(v);
          state.didChange(v);
        }

        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.online) ...[
                _card(
                    Icons.credit_card_rounded,
                    'Pay by card or online',
                    'Pay now on Stripe’s safe page.',
                    byCard,
                    () => choose(payOnline)),
                _card(
                    Icons.chat_outlined,
                    'Arrange payment on WhatsApp',
                    'Chat with our team and pay another way.',
                    chat,
                    () => choose(chat ? widget.value : null)),
              ],
              if (!widget.online || chat)
                Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final p in widget.others)
                    ChoiceChip(
                        label: Text(p),
                        selected: widget.value == p,
                        onSelected: (_) => choose(p)),
                ]),
              if (state.hasError)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(state.errorText!,
                      style: GoogleFonts.inter(fontSize: 13, color: Dash.red)),
                ),
            ]);
      },
    );
  }
}

/// Pay now or on WhatsApp, or what was paid, for one booking or order. Shows
/// nothing while there is nothing to pay.
class PayBox extends StatefulWidget {
  /// 'booking', or 'fashion' for an order from any of the shops.
  final String kind;
  final String id;
  final PayState state;

  /// What is to be paid, or null when that is not agreed yet.
  final Money? due;

  /// What it is called in a WhatsApp message, such as 'order ABC234'. Not the
  /// service itself: that can be about someone's health.
  final String name;
  final PaymentService? service;

  /// Opens the payment page by itself, right after a checkout.
  final bool payNow;

  /// The customer is back and has paid.
  final VoidCallback? onPaid;
  final Future<bool> Function(BuildContext, Uri) openLink;
  const PayBox(
      {super.key,
      required this.kind,
      required this.id,
      required this.state,
      this.due,
      this.name = 'booking',
      this.service,
      this.payNow = false,
      this.onPaid,
      this.openLink = openStoreWhatsApp});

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
    if (widget.payNow && widget.due != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _pay();
      });
    }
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
        if (status == 'paid' && mounted) widget.onPaid?.call();
      });

  /// Another way to pay, agreed with the team of that country.
  Widget _whatsApp(Money due) => OutlinedButton.icon(
        onPressed: _busy
            ? null
            : () => widget.openLink(
                context,
                storeWhatsApp(
                    due.currency == 'GBP' ? AppRegion.uk : AppRegion.ghana,
                    'Hello TEHCS, I would like to pay $due for my ${widget.name}. How can I pay?')),
        icon: const Icon(Icons.chat_outlined, size: 18),
        label: const Text('Arrange payment on WhatsApp',
            textAlign: TextAlign.center),
        style: OutlinedButton.styleFrom(
            foregroundColor: Dash.accent,
            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
            textStyle: GoogleFonts.poppins(
                fontSize: 14.5, fontWeight: FontWeight.w600)),
      );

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
          ? Padding(
              padding: const EdgeInsets.only(top: 14),
              child: SizedBox(width: double.infinity, child: _whatsApp(due)))
          : Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton.icon(
                      onPressed: _busy ? null : _pay,
                      icon: const Icon(Icons.credit_card_rounded, size: 18),
                      label: Text(_busy ? 'Please wait…' : 'Pay $due now by card',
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
                            'Safe on Stripe’s page, which may offer other ways too. TEHCS never sees your card number.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                            fontSize: 12.5,
                            color: _problem == null
                                ? Dash.textMid
                                : Dash.red)),
                    const SizedBox(height: 10),
                    _whatsApp(due),
                  ]),
            ),
    );
  }
}
