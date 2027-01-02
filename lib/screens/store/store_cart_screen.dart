import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/exchange_rate.dart';
import '../../services/fashion_service.dart';
import '../../services/payment_service.dart';
import '../../services/push_service.dart';
import '../../services/region_service.dart';
import '../../services/store_service.dart';
import '../../theme/dash_theme.dart';
import '../../widgets/pay_box.dart';
import '../fashion/fashion_basket_screen.dart';
import '../fashion/fashion_orders_screen.dart';
import 'store_screen.dart';
import 'store_widgets.dart';

const _payments = {
  'GH': [
    'MTN MoMo',
    'Telecel Cash',
    'AirtelTigo Money',
    'Cash on delivery',
    'Bank transfer'
  ],
  'GB': ['Bank transfer', 'Cash on delivery'],
};

/// The website sends mobile money as "Mobile Money (MTN MoMo)".
String _paymentText(String p) =>
    p.contains('MoMo') || p.contains('AirtelTigo') || p.contains('Telecel') ? 'Mobile Money ($p)' : p;

/// Cart and checkout. The order is saved, so the customer can follow and pay
/// it in the app, and goes to the store team on WhatsApp. Without an account
/// it is only the message.
class StoreCartScreen extends StatefulWidget {
  final StoreService service;
  final StoreCart cart;

  /// Keeps the orders of all shops.
  final FashionService? orders;
  final Future<bool> Function(BuildContext, Uri) openLink;
  const StoreCartScreen(
      {super.key,
      required this.service,
      required this.cart,
      this.orders,
      this.openLink = openStoreWhatsApp});

  @override
  State<StoreCartScreen> createState() => _StoreCartScreenState();
}

class _StoreCartScreenState extends State<StoreCartScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _note = TextEditingController();
  String? _payment, _problem;
  bool _sending = false;

  /// Null without an account.
  late final FashionService? _orders = () {
    final s = widget.orders ??
        (Firebase.apps.isEmpty ? null : FashionService.instance);
    return s == null || s.uid.isEmpty ? null : s;
  }();

  @override
  void initState() {
    super.initState();
    _orders?.profile().then((p) {
      if (!mounted) return;
      for (final (c, key) in [
        (_name, 'name'),
        (_phone, 'phone'),
        (_address, 'address')
      ]) {
        if (c.text.isEmpty) c.text = p[key] ?? '';
      }
    });
    if (Firebase.apps.isEmpty) return;
    final user = FirebaseAuth.instance.currentUser;
    _name.text = user?.displayName ?? '';
    _phone.text = user?.phoneNumber ?? '';
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _address, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  List<StoreLine> get _lines => [
        for (final p in widget.service.products.value ?? <StoreProduct>[])
          if (widget.cart.quantityOf(p.id) > 0)
            (product: p, quantity: widget.cart.quantityOf(p.id))
      ];

  Uri _message(String ref, List<StoreLine> lines, AppRegion region) =>
      storeWhatsApp(
          region,
          storeOrderMessage(
            ref: ref,
            lines: lines,
            region: region,
            payment: _paymentText(_payment!),
            name: _name.text.trim(),
            phone: _phone.text.trim(),
            address: _address.text.trim(),
            note: _note.text.trim(),
          ));

  Future<void> _save(
      FashionService orders, List<StoreLine> lines, AppRegion region) async {
    FocusScope.of(context).unfocus();
    final FashionOrder order;
    try {
      order = await orders.placeStoreOrder(
          lines,
          (
            name: _name.text.trim(),
            phone: _phone.text.trim(),
            delivery: true,
            address: _address.text.trim(),
            payment: _payment!,
            note: _note.text.trim()
          ),
          region);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _problem = e is FashionException
            ? e.message
            : 'Your order could not be sent. Please try again.';
      });
      return;
    }
    widget.cart.remove(lines.map((l) => l.product.id));
    // Now there is something to be told about.
    await PushService.init();
    if (!mounted) return;
    // The order is saved; WhatsApp is for agreeing how to pay.
    final online = _payment == payOnline;
    if (!online) {
      await widget.openLink(context, _message(order.ref, lines, region));
      if (!mounted) return;
    }
    Navigator.pushReplacement(
        context,
        MaterialPageRoute(
            builder: (_) => online
                ? FashionOrderScreen(
                    order: order, service: orders, payNow: true)
                : FashionOrderedScreen(
                    service: orders, orderIds: [order.id])));
  }

  Future<void> _send(List<StoreLine> lines) async {
    if (_sending || !_form.currentState!.validate()) return;
    setState(() {
      _sending = true;
      _problem = null;
    });
    final region = RegionService.current;
    final orders = _orders;
    if (orders != null) return _save(orders, lines, region);
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final ref =
        List.generate(6, (_) => chars[Random().nextInt(chars.length)]).join();
    final opened =
        await widget.openLink(context, _message(ref, lines, region));
    if (!mounted) return;
    setState(() => _sending = false);
    if (!opened) return;
    final sent = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Did you press send in WhatsApp?'),
        content: Text(
            'Your order $ref only reaches us after you press send there. We then confirm the total and delivery with you.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Not yet')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Yes, sent')),
        ],
      ),
    );
    if (sent != true || !mounted) return;
    widget.cart.remove(lines.map((l) => l.product.id));
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(
        SnackBar(content: Text('Thank you! We will reply about order $ref.')));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge(
            [widget.cart, widget.service.products, RegionService.notifier, ExchangeRate.ghsPerGbp]),
        builder: (context, _) {
          final lines = _lines;
          return Scaffold(
            backgroundColor: Dash.plain,
            appBar: AppBar(
              backgroundColor: Dash.plain,
              foregroundColor: Dash.text,
              surfaceTintColor: Colors.transparent,
              title: Text('Your cart',
                  style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Dash.text)),
            ),
            body: lines.isEmpty
                ? Center(
                    child: Text('Your cart is empty.',
                        style: GoogleFonts.inter(
                            fontSize: 15, color: Dash.textMid)))
                : PayOnlineOpen(
                    currency: currencyOf(RegionService.current),
                    service: _orders?.payments,
                    builder: (_, online) => _checkout(lines, online)),
          );
        },
      );

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Text(text,
            style: GoogleFonts.poppins(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: Dash.text)),
      );

  Widget _field(TextEditingController c, String label,
          {String? hint,
          TextInputType? type,
          int lines = 1,
          required int max,
          String? error}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: c,
          keyboardType: type,
          minLines: 1,
          maxLines: lines,
          decoration: InputDecoration(labelText: label, hintText: hint),
          validator: (v) {
            final t = (v ?? '').trim();
            if (t.isEmpty) return error;
            return t.length > max ? 'Please make this shorter.' : null;
          },
        ),
      );

  Widget _checkout(List<StoreLine> all, bool online) {
    final region = RegionService.current;
    // Changing country can leave items without a price there.
    final lines = all.where((l) => l.product.canBuy(region)).toList();
    final payments = [if (online) payOnline, ..._payments[region.code]!];
    if (!payments.contains(_payment)) _payment = null;

    return Form(
      key: _form,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final l in all) _line(l, region),
          RateCredit(lines.map((l) => l.product)),
          const Divider(height: 24),
          Row(children: [
            Expanded(
                child: Text('Total',
                    style: GoogleFonts.poppins(
                        fontSize: 16, fontWeight: FontWeight.w600))),
            Text(storeMoney(storeTotal(lines, region), region),
                style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Dash.text)),
          ]),
          Text('The delivery cost is agreed with you by phone or text.',
              style: GoogleFonts.inter(fontSize: 13, color: Dash.textMid)),
          _heading('Delivery details'),
          _field(_name, 'Your name', max: 100, error: 'Please enter your name.'),
          _field(_phone, 'Phone number',
              hint: region.phoneHint,
              type: TextInputType.phone,
              max: 30,
              error: 'Please enter your phone number.'),
          _field(_address, 'Delivery address',
              hint: region.addressHint,
              lines: 3,
              max: 500,
              error: 'Please enter your delivery address.'),
          _field(_note, 'Note (optional)', lines: 3, max: 1000),
          _heading('How would you like to pay?'),
          PayWays(
            key: ValueKey(region.code),
            online: online,
            others: [
              for (final p in payments)
                if (p != payOnline) p
            ],
            value: _payment,
            onChanged: (p) => setState(() => _payment = p),
          ),
          const SizedBox(height: 8),
          Text(
              _payment == payOnline
                  ? deliveryByPhone
                  : 'Nothing is charged now. You pay after we confirm your order and the delivery cost.',
              style: GoogleFonts.inter(fontSize: 13, color: Dash.textMid)),
          if (_problem != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Semantics(
                liveRegion: true,
                child: Text(_problem!,
                    style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Dash.red)),
              ),
            ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: lines.isEmpty || _sending ? null : () => _send(lines),
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF15803D),
                padding: const EdgeInsets.symmetric(vertical: 14)),
            icon: Icon(
                _payment == payOnline
                    ? Icons.credit_card_rounded
                    : Icons.send_rounded,
                size: 19),
            label: Text(
                _sending
                    ? 'Sending your order…'
                    : _payment == payOnline
                        ? 'Order and pay ${storeMoney(storeTotal(lines, region), region)}'
                        : 'Send order on WhatsApp'),
          ),
        ]),
      ),
    );
  }

  Widget _line(StoreLine l, AppRegion region) {
    final p = l.product;
    final price = p.priceIn(region);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: StorePhoto(p.imageUrl, size: 60)),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                    fontSize: 14, fontWeight: FontWeight.w600)),
            Text(
                price == null
                    ? 'No ${region.isUK ? 'UK' : 'Ghana'} price yet, so it is not in this order'
                    : storeMoney(price * l.quantity, region),
                style: GoogleFonts.inter(
                    fontSize: 13,
                    color: price == null ? Dash.red : Dash.textMid)),
          ]),
        ),
        StoreStepper(
            product: p,
            quantity: l.quantity,
            onChanged: (q) => widget.cart.set(p, q)),
      ]),
    );
  }
}
