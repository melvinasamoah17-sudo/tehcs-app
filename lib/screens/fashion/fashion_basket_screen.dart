import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/fashion_service.dart';
import '../../services/payment_service.dart';
import '../../services/push_service.dart';
import '../../services/region_service.dart';
import '../../services/store_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/dash_theme.dart';
import '../../widgets/pay_box.dart';
import '../store/store_screen.dart';
import 'fashion_orders_screen.dart';
import 'fashion_widgets.dart';

/// Cash is only for TEHCS's own products: with sellers, TEHCS is paid first.
List<String> fashionPayments(AppRegion r,
        {required bool delivery, bool cash = true, bool online = false}) =>
    [
      if (online) payOnline,
      if (!r.isUK) ...['MTN MoMo', 'Telecel Cash', 'AirtelTigo Money'],
      'Bank transfer',
      if (cash) delivery ? 'Cash on delivery' : 'Cash on collection',
    ];

/// Basket and checkout.
class FashionBasketScreen extends StatefulWidget {
  final FashionService service;
  final FashionBasket basket;
  final Future<bool> Function(BuildContext, Uri) openLink;
  const FashionBasketScreen(
      {super.key,
      required this.service,
      required this.basket,
      this.openLink = openStoreWhatsApp});

  @override
  State<FashionBasketScreen> createState() => _FashionBasketScreenState();
}

class _FashionBasketScreenState extends State<FashionBasketScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _note = TextEditingController();
  bool _delivery = true, _sending = false;
  String? _payment, _message;

  @override
  void initState() {
    super.initState();
    _refresh();
    widget.service.profile().then((p) {
      if (!mounted) return;
      for (final (c, key) in [
        (_name, 'name'),
        (_phone, 'phone'),
        (_address, 'address')
      ]) {
        if (c.text.isEmpty) c.text = p[key] ?? '';
      }
    });
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _address, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Today's prices and stock.
  Future<void> _refresh() async {
    try {
      await widget.basket.load();
      final gone = widget.basket.tidy(await widget.service.load());
      if (gone > 0 && mounted) {
        setState(() => _message = gone == 1
            ? 'One item is no longer sold, so we took it out of your cart.'
            : '$gone items are no longer sold, so we took them out of your cart.');
      }
    } on FashionException catch (e) {
      if (mounted) setState(() => _message = e.message);
    }
  }

  Future<void> _order(List<FashionLine> lines, AppRegion region) async {
    if (_sending) return;
    if (!_form.currentState!.validate()) {
      setState(() => _message = 'Please check the boxes marked in red.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _message = null;
    });
    try {
      final ids = await widget.service.placeOrders(
          lines,
          (
            name: _name.text.trim(),
            phone: _phone.text.trim(),
            delivery: _delivery,
            address: _address.text.trim(),
            payment: _payment!,
            note: _note.text.trim()
          ),
          region);
      widget.basket.remove(lines);
      // Now there is something to be told about.
      await PushService.init();
      if (!mounted) return;
      // The order is saved; WhatsApp is for agreeing how to pay.
      final online = _payment == payOnline;
      if (!online) {
        try {
          final orders = [for (final id in ids) await widget.service.orderNow(id)]
              .whereType<FashionOrder>()
              .toList();
          if (orders.isNotEmpty && mounted) {
            await widget.openLink(
                context, storeWhatsApp(region, fashionOrderMessage(orders)));
          }
        } catch (_) {} // the order itself is safe
      }
      // Straight to the payment page; with more sellers, one order at a time.
      FashionOrder? only;
      if (online && ids.length == 1) {
        try {
          only = await widget.service.orderNow(ids.single);
        } catch (_) {}
      }
      if (!mounted) return;
      Navigator.pushReplacement(
          context,
          MaterialPageRoute(
              builder: (_) => only != null
                  ? FashionOrderScreen(
                      order: only, service: widget.service, payNow: true)
                  : FashionOrderedScreen(
                      service: widget.service,
                      orderIds: ids,
                      online: online)));
      return;
    } on FashionException catch (e) {
      _message = e.message;
      _refreshQuietly();
    } catch (_) {
      _message = 'Your order could not be sent. Please try again.';
    }
    if (mounted) setState(() => _sending = false);
  }

  void _refreshQuietly() => widget.service.load().ignore();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge(
            [widget.basket, widget.service.products, RegionService.notifier]),
        builder: (context, _) {
          final products = widget.service.products.value;
          final lines = widget.basket.lines(products ?? const []);
          return PopScope(
            canPop: !_sending,
            child: Scaffold(
              backgroundColor: Dash.plain,
              appBar: fashionBar('Your cart'),
              body: lines.isNotEmpty
                  ? PayOnlineOpen(
                      currency: currencyOf(RegionService.current),
                      service: widget.service.payments,
                      builder: (_, online) => _checkout(lines, online))
                  : products == null && _message == null
                      ? const Center(
                          child:
                              CircularProgressIndicator(color: kFashionColor))
                      : FashionMessage(
                          Icons.shopping_bag_outlined,
                          [
                            if (_message != null) _message!,
                            'Your cart is empty.'
                          ].join('\n\n')),
            ),
          );
        },
      );

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 10),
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
          decoration: InputDecoration(
              labelText: label, hintText: hint, hintMaxLines: 3),
          validator: (v) {
            final t = (v ?? '').trim();
            if (t.isEmpty) return error;
            return t.length > max ? 'Please make this shorter.' : null;
          },
        ),
      );

  Widget _checkout(List<FashionLine> all, bool online) {
    final region = RegionService.current;
    final currency = currencyOf(region);
    // Changing country can leave items without a price there.
    final lines = all.where((l) => l.product.priceIn(region) != null).toList();
    final total =
        lines.fold(0.0, (a, l) => a + l.product.priceIn(region)! * l.qty);
    final sellers = {for (final l in lines) l.product.vendorId}.length;
    final tooMany =
        lines.any((l) => l.variant.qty != null && l.qty > l.variant.qty!);
    final payments = fashionPayments(region,
        delivery: _delivery,
        online: online,
        cash: lines.every((l) => l.product.vendorId.isEmpty));
    if (!payments.contains(_payment)) {
      _payment = (_payment ?? '').startsWith('Cash') &&
              payments.last.startsWith('Cash')
          ? payments.last
          : null;
    }
    final small = GoogleFonts.inter(
        fontSize: 13.5, height: 1.45, color: Dash.textMid);

    return Form(
      key: _form,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final l in all) _line(l, region),
          const Divider(height: 24),
          Row(children: [
            Expanded(
                child: Text('Total for items',
                    style: GoogleFonts.poppins(
                        fontSize: 16, fontWeight: FontWeight.w600))),
            Expanded(
              child: Text(fashionMoney(total, currency),
                  textAlign: TextAlign.end,
                  style: GoogleFonts.poppins(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Dash.text)),
            ),
          ]),
          if (sellers > 1)
            Text(
                'Your items come from $sellers sellers, so they arrive as $sellers separate orders.',
                style: small),
          _heading('Delivery or collection?'),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                  value: true,
                  icon: Icon(Icons.local_shipping_outlined),
                  label: Text('Deliver')),
              ButtonSegment(
                  value: false,
                  icon: Icon(Icons.storefront_outlined),
                  label: Text('Collect')),
            ],
            selected: {_delivery},
            onSelectionChanged: (s) => setState(() => _delivery = s.first),
          ),
          const SizedBox(height: 8),
          Text(
              _delivery
                  ? 'The delivery cost is agreed with you by phone or in person.'
                  : 'We tell you where and when to collect once your order is ready.',
              style: small),
          _heading('Your details'),
          _field(_name, 'Your name',
              max: 100, error: 'Please enter your name.'),
          _field(_phone, 'Phone number',
              hint: region.phoneHint,
              type: TextInputType.phone,
              max: 30,
              error: 'Please enter your phone number.'),
          if (_delivery)
            _field(_address, 'Delivery address',
                hint: region.addressHint,
                lines: 3,
                max: 500,
                error: 'Please enter your delivery address.'),
          _field(_note, 'Note (optional)',
              hint: 'For example your measurements for custom wear',
              lines: 5,
              max: 1000),
          _heading('How would you like to pay?'),
          PayWays(
            key: ValueKey('${region.code}$_delivery'),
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
              _payment != payOnline
                  ? 'Nothing is charged now. We agree the final price, the payment and the delivery with you by phone or in person, then text you the details.'
                  : _delivery
                      ? deliveryByPhone
                      : 'You pay for the items now.',
              style: small),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Semantics(
                liveRegion: true,
                child: Text(_message!,
                    style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Dash.red)),
              ),
            ),
          const SizedBox(height: 18),
          FilledButton(
            style: shopButton(),
            onPressed: lines.isEmpty || tooMany || _sending
                ? null
                : () => _order(lines, region),
            child: Text(
                _sending
                    ? 'Sending your order…'
                    : _payment == payOnline
                        ? 'Order and pay ${fashionMoney(total, currency)}'
                        : 'Send order on WhatsApp'),
          ),
        ]),
      ),
    );
  }

  Widget _line(FashionLine l, AppRegion region) {
    final p = l.product;
    final price = p.priceIn(region);
    final left = l.variant.qty;
    final short = left != null && l.qty > left;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: FashionPhoto(p.images.firstOrNull, width: 60, height: 72)),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                    fontSize: 14, fontWeight: FontWeight.w600)),
            if (l.variant.label.isNotEmpty)
              Text(l.variant.label,
                  style:
                      GoogleFonts.inter(fontSize: 13, color: Dash.textMid)),
            Text(
                price == null
                    ? 'Not sold in ${region.isUK ? 'the UK' : 'Ghana'}, so it is not in this order'
                    : short
                        ? left <= 0
                            ? 'Sold out. Please remove it.'
                            : 'Only $left left'
                        : fashionMoney(price * l.qty, currencyOf(region)),
                style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: price == null || short
                        ? Dash.red
                        : Dash.text)),
          ]),
        ),
        FashionStepper(
            name: p.name,
            quantity: l.qty,
            max: l.variant.max,
            onChanged: (q) => widget.basket.set(p, l.variant, q)),
      ]),
    );
  }
}

/// Order confirmation.
class FashionOrderedScreen extends StatelessWidget {
  final FashionService service;
  final List<String> orderIds;

  /// The customer pays in the app, so nothing was sent on WhatsApp.
  final bool online;
  const FashionOrderedScreen(
      {super.key,
      required this.service,
      required this.orderIds,
      this.online = false});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Dash.plain,
        appBar: fashionBar('Order received'),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          const SizedBox(height: 12),
          const Icon(Icons.check_circle_rounded,
              size: 72, color: AppTheme.green),
          const SizedBox(height: 14),
          Text('Thank you!',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: Dash.text)),
          const SizedBox(height: 6),
          Text(
              online
                  ? 'Your items come from different sellers. Open each order below and tap Pay now. We agree the delivery with you by phone or text.'
                  : 'Press send in WhatsApp so our team sees your order straight away. We then agree the price, payment and delivery with you by phone or in person. Follow every step in My orders.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                  fontSize: 14.5, height: 1.5, color: Dash.textMid)),
          const SizedBox(height: 20),
          for (final id in orderIds)
            StreamBuilder(
              stream: service.order(id),
              builder: (_, s) => s.data == null
                  ? const SizedBox.shrink()
                  : FashionOrderCard(order: s.data!, service: service),
            ),
          const SizedBox(height: 14),
          FilledButton(
              style: shopButton(),
              onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                      builder: (_) => FashionOrdersScreen(service: service))),
              child: const Text('See my orders')),
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Keep shopping')),
        ]),
      );
}
