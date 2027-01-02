import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../services/fashion_service.dart';
import '../../services/payment_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/dash_theme.dart';
import '../../widgets/pay_box.dart';
import '../../widgets/tell_customer.dart';
import 'fashion_widgets.dart';

String _when(DateTime? d) =>
    d == null ? '' : DateFormat('d MMM yyyy, HH:mm').format(d);

Color _statusColor(String s) => switch (s) {
      'completed' => const Color(0xFF15803D),
      'cancelled' => AppTheme.red,
      'placed' => AppTheme.goldDark,
      _ => AppTheme.blue,
    };

/// The customer's order history.
class FashionOrdersScreen extends StatefulWidget {
  final FashionService? service;
  const FashionOrdersScreen({super.key, this.service});

  @override
  State<FashionOrdersScreen> createState() => _FashionOrdersScreenState();
}

class _FashionOrdersScreenState extends State<FashionOrdersScreen> {
  late final _service = widget.service ?? FashionService.instance;
  late final _orders = _service.myOrders();

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Dash.page,
        appBar: fashionBar('My orders'),
        body: StreamBuilder(
          stream: _orders,
          builder: (context, s) {
            if (s.hasError) {
              return const FashionMessage(Icons.cloud_off_rounded,
                  'Your orders could not be loaded. Check your internet and open this page again.');
            }
            if (!s.hasData) {
              return const Center(
                  child: CircularProgressIndicator(color: kFashionColor));
            }
            if (s.data!.isEmpty) {
              return const FashionMessage(Icons.receipt_long_outlined,
                  'You have no orders yet. What you buy in the store or in Fashion & Style shows here.');
            }
            return ListView(padding: const EdgeInsets.all(16), children: [
              for (final o in s.data!)
                FashionOrderCard(order: o, service: _service)
            ]);
          },
        ),
      );
}

/// One order in a list.
class FashionOrderCard extends StatelessWidget {
  final FashionOrder order;
  final FashionService service;

  /// For the seller or the admin, who can move the order on.
  final bool manage;

  /// The seller of the order: may not touch the payment.
  final bool seller;
  const FashionOrderCard(
      {super.key,
      required this.order,
      required this.service,
      this.manage = false,
      this.seller = false});

  @override
  Widget build(BuildContext context) {
    final o = order;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Dash.card,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: Dash.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => FashionOrderScreen(
                      order: o,
                      service: service,
                      manage: manage,
                      seller: seller))),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: FashionPhoto(o.items.firstOrNull?.image,
                      width: 54, height: 64)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          manage
                              ? '${o.customerName} · ${o.ref}'
                              : 'Order ${o.ref}',
                          style: GoogleFonts.poppins(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: Dash.text)),
                      Text(
                          [
                            '${o.count} item${o.count == 1 ? '' : 's'}',
                            fashionMoney(o.total, o.currency),
                            if (manage) o.paid ? 'Paid' : 'Not paid',
                          ].join(' · '),
                          style: GoogleFonts.inter(
                              fontSize: 13, color: Dash.textMid)),
                      Text(
                          [
                            _when(o.createdAt),
                            'Sold by ${o.vendorName}',
                          ].where((x) => x.isNotEmpty).join(' · '),
                          style: GoogleFonts.inter(
                              fontSize: 12.5, color: Dash.textMid)),
                      const SizedBox(height: 6),
                      FashionStatusChip(o),
                    ]),
              ),
              Icon(Icons.chevron_right_rounded, color: Dash.textMute),
            ]),
          ),
        ),
      ),
    );
  }
}

class FashionStatusChip extends StatelessWidget {
  final FashionOrder order;
  const FashionStatusChip(this.order, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
            color: _statusColor(order.status),
            borderRadius: BorderRadius.circular(100)),
        child: Text(order.statusName,
            style: GoogleFonts.poppins(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Colors.white)),
      );
}

/// One order with its tracking. Sellers and the admin also move it on here.
class FashionOrderScreen extends StatefulWidget {
  final FashionOrder order;
  final FashionService service;
  final bool manage, seller;

  /// Straight from the checkout: opens the payment page.
  final bool payNow;
  const FashionOrderScreen(
      {super.key,
      required this.order,
      required this.service,
      this.manage = false,
      this.seller = false,
      this.payNow = false});

  @override
  State<FashionOrderScreen> createState() => _FashionOrderScreenState();
}

class _FashionOrderScreenState extends State<FashionOrderScreen> {
  late final _stream = widget.service.order(widget.order.id);
  late final _payDetails = widget.service.payDetails();
  late final _warnings = widget.manage && widget.order.status == 'placed'
      ? widget.service.priceWarnings(widget.order)
      : null;
  // Where the customer pays stays at the top until this page closes.
  late final _payFirst =
      !widget.manage && (widget.payNow || widget.order.due != null);
  bool _busy = false;

  Future<bool> _run(Future<void> Function() work, String done) async {
    if (_busy) return false;
    setState(() => _busy = true);
    final ok = await fashionDo(context, work, done: done);
    if (mounted) setState(() => _busy = false);
    return ok;
  }

  Future<void> _cancel(FashionOrder o) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel this order?'),
        content: Text(widget.manage
            ? 'The customer will see that order ${o.ref} is cancelled.${o.stockTaken && !o.fromStore ? ' The items go back into stock.' : ''}${o.paid ? widget.seller ? ' TEHCS gives the customer the money back.' : ' It is marked as paid, so remember to give the money back.' : ''}'
            : 'Order ${o.ref} will not be prepared.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep order')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Cancel order',
                  style: TextStyle(color: Dash.red))),
        ],
      ),
    );
    if (yes == true) {
      await _run(
          () => widget.service.setStatus(o, 'cancelled'), 'Order cancelled');
    }
  }

  Future<void> _next(FashionOrder o) async {
    if (o.status != 'placed') {
      await _run(() => widget.service.setStatus(o, o.next!), 'Order updated');
      return;
    }
    await _agree(o);
  }

  /// Saves what was agreed with the customer, and confirms a new order.
  Future<void> _agree(FashionOrder o) async {
    var last = o.payInfo;
    if (o.paid && o.payment == payOnline) {
      last = last.isEmpty || last == payOnlineHow ? payOnlinePaid : last;
    } else if (last.isEmpty && o.payment == payOnline) {
      last = payOnlineHow;
    }
    if (last.isEmpty && !widget.seller && !o.payment.startsWith('Cash')) {
      try {
        last = (await widget.service.payDetailsNow())[
                FashionService.payDetailsKey(o.currency, o.payment)] ??
            '';
      } catch (_) {} // the admin types it instead
    }
    if (!mounted) return;
    final typed = await showDialog<FashionAgreement>(
        context: context,
        builder: (_) => FashionConfirmDialog(
            order: o, payInfo: last, seller: widget.seller));
    if (typed == null) return;
    final payInfo = widget.seller ? null : typed.payInfo;
    final isNew = o.status == 'placed';
    final ok = await _run(
        () => isNew
            ? widget.service.setStatus(o, 'confirmed',
                deliveryFee: typed.fee,
                agreedPrice: typed.price,
                payInfo: payInfo)
            : widget.service.saveAgreement(o,
                deliveryFee: typed.fee,
                agreedPrice: typed.price,
                payInfo: payInfo),
        !isNew
            ? 'Saved'
            : o.fromStore
                ? 'Order confirmed. Remember to lower the stock in the store.'
                : 'Order confirmed. The items are out of your stock.');
    if (!ok || widget.seller || !mounted) return;
    final FashionOrder? now;
    try {
      now = await widget.service.orderNow(o.id);
    } catch (_) {
      return; // saved; the details are on the order's page
    }
    if (now == null || !mounted) return;
    await showTellCustomer(context,
        title: isNew ? 'Order confirmed' : 'Saved',
        name: now.customerName,
        phone: now.phone,
        message: fashionAgreedMessage(now, howToPay: now.payInfo),
        uk: now.currency == 'GBP');
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: _stream,
        initialData: widget.order,
        builder: (context, s) {
          final o = s.data;
          return Scaffold(
            backgroundColor: Dash.bg,
            appBar: AppBar(title: Text('Order ${widget.order.ref}')),
            body: o == null
                ? const FashionMessage(Icons.receipt_long_outlined,
                    'This order is no longer available.')
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    children: _content(o)),
          );
        },
      );

  /// What happens next, right after paying.
  void _thanks(FashionOrder o) => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.check_circle_rounded,
              size: 52, color: AppTheme.green),
          title: const Text('Payment received'),
          content: Text(
              !o.delivery
                  ? 'Thank you! We tell you when order ${o.ref} is ready to collect.'
                  : o.deliveryFee != null
                      ? 'Thank you! We are getting order ${o.ref} ready.'
                      : 'Thank you! Our delivery person will call you on ${o.phone} to agree the delivery price. Please keep your phone near you.',
              textAlign: TextAlign.center),
          actions: [
            FilledButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
          ],
        ),
      );

  Widget _payment(FashionOrder o) => _box('Payment', [
          _row('Paying by', o.payment),
          _row(
              'Payment',
              o.paid
                  ? 'Received'
                  : o.pay.givenBack
                      ? 'Given back'
                      : o.pay.onItsWay
                          ? 'On its way'
                          : 'Not received yet'),
          if (!widget.manage)
            PayBox(
                kind: 'fashion',
                id: o.id,
                state: o.pay,
                due: o.due,
                name: 'order ${o.ref}',
                payNow: widget.payNow,
                onPaid: () => _thanks(o),
                service: widget.service.payments),
          if (o.stillToPay != null) _row('Still to pay', '${o.stillToPay}'),
          if (widget.manage && o.fromSeller && o.paid)
            _row('Money to the seller',
                o.sellerPaid ? 'Paid by TEHCS' : 'Still with TEHCS'),
          if (!widget.manage && o.delivery && o.payment == payOnline && o.deliveryFee == null)
            Text(
                o.paid
                    ? 'Our delivery person will call you on ${o.phone} to agree the delivery price.'
                    : deliveryByPhone,
                style: _small),
          if (widget.seller)
            Text(
                'Customers pay TEHCS. TEHCS pays you after the order is finished.',
                style: _small)
          else if (o.payInfo.isNotEmpty)
            _howToPay(o.payInfo)
          else if (o.payment == payOnline)
            const SizedBox.shrink()
          else if (o.status != 'placed' && o.open && !o.paid)
            StreamBuilder(
                stream: _payDetails,
                builder: (_, s) => _howToPay(s.data?[
                        FashionService.payDetailsKey(o.currency, o.payment)] ??
                    'We tell you by phone or text.')),
          if (!widget.manage &&
              !o.paid &&
              o.status == 'placed' &&
              o.payment != payOnline)
            Text(
                'We agree the price, payment and delivery with you by phone or in person first.',
                style: _small),
        ]);

  List<Widget> _content(FashionOrder o) => [
        if (_payFirst) _payment(o),
        _box('Tracking', [
          if (o.status == 'cancelled')
            _step('Cancelled', o.reached('cancelled'),
                done: true, last: true, color: Dash.red)
          else
            for (final (i, step) in o.steps.indexed)
              _step(fashionStatus(step, delivery: o.delivery), o.reached(step),
                  done: i <= o.steps.indexOf(o.status),
                  last: i == o.steps.length - 1),
        ]),
        if (o.status == 'placed' && _warnings != null)
          FutureBuilder(
            future: _warnings,
            builder: (_, s) => (s.data ?? const []).isEmpty
                ? const SizedBox.shrink()
                : _box('Check before you confirm',
                    [for (final w in s.data!) Text(w, style: _text)]),
          ),
        if (widget.manage && o.open) ..._sellerButtons(o),
        if (widget.manage &&
            !widget.seller &&
            (o.owedToSeller || o.sellerPaid)) ...[
          OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _run(
                      () => widget.service.setSellerPaid(o, !o.sellerPaid),
                      'Saved'),
              style: OutlinedButton.styleFrom(foregroundColor: Dash.accent),
              child: Text(
                  o.sellerPaid
                      ? 'Seller is not paid yet'
                      : 'I have paid the seller',
                  textAlign: TextAlign.center)),
          const SizedBox(height: 14),
        ],
        _box('Items', [
          for (final i in o.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(children: [
                ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: FashionPhoto(i.image, width: 48, height: 56)),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(i.name,
                            style: _text.copyWith(fontWeight: FontWeight.w600)),
                        Text(
                            [
                              if (i.details.isNotEmpty) i.details,
                              '${i.qty} × ${fashionMoney(i.price, o.currency)}'
                            ].join(' · '),
                            style: _small),
                      ]),
                ),
                Expanded(
                    flex: 2,
                    child: Text(fashionMoney(i.price * i.qty, o.currency),
                        textAlign: TextAlign.end, style: _text)),
              ]),
            ),
          Divider(color: Dash.border),
          _row('Items', fashionMoney(o.itemsTotal, o.currency)),
          if (o.itemsPrice != o.itemsTotal)
            _row('Agreed price', fashionMoney(o.itemsPrice, o.currency)),
          if (o.delivery)
            _row(
                'Delivery',
                o.deliveryFee == null
                    ? 'To be agreed'
                    : o.deliveryFee == 0
                        ? 'Free'
                        : fashionMoney(o.deliveryFee!, o.currency)),
          _row('Total to pay', fashionMoney(o.total, o.currency), strong: true),
        ]),
        if (!_payFirst) _payment(o),
        _box(o.delivery ? 'Delivery' : 'Collection', [
          if (widget.manage) _row('Customer', o.customerName),
          if (widget.manage && o.customerEmail.isNotEmpty)
            _row('Email', o.customerEmail),
          _row('Phone', o.phone),
          if (o.delivery) _row('Address', o.address),
          if (o.note.isNotEmpty) _row('Note', o.note),
          _row('Sold by', o.vendorName),
          if (widget.manage && !widget.seller) ...[
            const SizedBox(height: 8),
            TellCustomer(
                phone: o.phone,
                message: o.status == 'placed'
                    ? 'Hello ${o.customerName}, this is TEHCS about your order ${o.ref}.'
                    : fashionAgreedMessage(o, howToPay: o.payInfo),
                uk: o.currency == 'GBP'),
          ],
        ]),
        if (!widget.manage) ...[
          if (o.status == 'placed')
            OutlinedButton(
                onPressed: _busy ? null : () => _cancel(o),
                child: const Text('Cancel order')),
          TextButton.icon(
              onPressed: () => fashionChat(context),
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
              label: const Text('Ask TEHCS about this order')),
        ],
      ];

  Widget _howToPay(String text) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('How to pay TEHCS', style: _small),
          SelectableText(text, style: _text),
        ]),
      );

  /// A seller sends nothing before TEHCS has the money.
  bool _waiting(FashionOrder o) =>
      o.fromSeller && !o.paid && o.status != 'placed';

  List<Widget> _sellerButtons(FashionOrder o) => [
        FilledButton(
          style: fashionButton(),
          onPressed: _busy || _waiting(o) ? null : () => _next(o),
          child: Text(_busy
              ? 'Saving…'
              : o.status == 'placed'
                  ? 'Confirm this order'
                  : 'Mark as “${fashionStatus(o.next!, delivery: o.delivery)}”'),
        ),
        if (_waiting(o))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
                widget.seller
                    ? 'Please do not send anything yet. This button works as soon as TEHCS has received the payment.'
                    : 'Mark it as paid first. The seller waits for this.',
                textAlign: TextAlign.center,
                style: _small),
          ),
        const SizedBox(height: 8),
        if (!widget.seller &&
            o.status != 'placed' &&
            !o.pay.paid &&
            !o.pay.onItsWay)
          TextButton(
              onPressed: _busy ? null : () => _agree(o),
              child: const Text('Change price, delivery or payment')),
        if (!widget.seller)
          OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _run(() => widget.service.setPaid(o, !o.paid),
                      o.paid ? 'Marked as not paid' : 'Marked as paid'),
              style: OutlinedButton.styleFrom(foregroundColor: Dash.accent),
              child: Text(o.paid ? 'Mark as not paid' : 'Mark as paid')),
        TextButton(
            onPressed: _busy ? null : () => _cancel(o),
            child: Text('Cancel order',
                style: TextStyle(color: Dash.red))),
        const SizedBox(height: 8),
      ];

  TextStyle get _text => GoogleFonts.inter(fontSize: 14, color: Dash.text);
  TextStyle get _small =>
      GoogleFonts.inter(fontSize: 13, height: 1.4, color: Dash.textMid);

  Widget _box(String title, List<Widget> children) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: Dash.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Dash.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: GoogleFonts.poppins(
                  fontSize: 16, fontWeight: FontWeight.w700, color: Dash.text)),
          const SizedBox(height: 10),
          ...children,
        ]),
      );

  Widget _row(String label, String value, {bool strong = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 2, child: Text(label, style: _small)),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Text(value,
                textAlign: TextAlign.end,
                style: _text.copyWith(
                    fontSize: strong ? 17 : 14,
                    fontWeight: strong ? FontWeight.w700 : FontWeight.w500)),
          ),
        ]),
      );

  Widget _step(String label, DateTime? at,
      {required bool done, required bool last, Color? color}) {
    final c = done ? color ?? Dash.green : Dash.textMute;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Column(children: [
          Icon(
              !done
                  ? Icons.radio_button_unchecked_rounded
                  : color == null
                      ? Icons.check_circle_rounded
                      : Icons.cancel_rounded,
              size: 22,
              color: c),
          if (!last)
            Expanded(
                child: Container(
                    width: 2,
                    constraints: const BoxConstraints(minHeight: 14),
                    color: Dash.border)),
        ]),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: last ? 0 : 12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label,
                  semanticsLabel: done ? '$label, done' : '$label, not yet',
                  style: _text.copyWith(
                      fontWeight: done ? FontWeight.w600 : FontWeight.w400,
                      color: done ? Dash.text : Dash.textMid)),
              if (at != null) Text(_when(at), style: _small),
            ]),
          ),
        ),
      ]),
    );
  }
}

typedef FashionAgreement = ({double? fee, double? price, String payInfo});

/// Asks the seller for the delivery cost and how the customer can pay.
class FashionConfirmDialog extends StatefulWidget {
  final FashionOrder order;
  final String payInfo;
  final bool seller;
  const FashionConfirmDialog(
      {super.key, required this.order, this.payInfo = '', this.seller = false});

  @override
  State<FashionConfirmDialog> createState() => _FashionConfirmDialogState();
}

class _FashionConfirmDialogState extends State<FashionConfirmDialog> {
  final _form = GlobalKey<FormState>();
  late final _fee =
      TextEditingController(text: widget.order.deliveryFee?.toStringAsFixed(2));
  late final _pay = TextEditingController(text: widget.payInfo);
  late final _price =
      TextEditingController(text: widget.order.itemsPrice.toStringAsFixed(2));

  @override
  void dispose() {
    _fee.dispose();
    _pay.dispose();
    _price.dispose();
    super.dispose();
  }

  static double? _number(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '').trim());
  double? get _typedFee => _number(_fee);

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final cash = o.payment.startsWith('Cash');
    return AlertDialog(
      title: Text(o.status == 'placed'
          ? 'Confirm this order'
          : 'Price, delivery and payment'),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(widget.seller
                ? 'The items come out of your stock. The customer pays TEHCS, and we tell you when to send the order.'
                : 'Agree everything with ${o.customerName} by phone or in person first. They would like to pay by ${o.payment}.'),
            const SizedBox(height: 14),
            if (!widget.seller) ...[
              TextFormField(
                controller: _price,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                    labelText:
                        'Agreed price for the items (${o.currency == 'GBP' ? '£' : 'GH₵'})'),
                validator: (_) {
                  final n = _number(_price);
                  return n == null || !n.isFinite || n <= 0
                      ? 'Enter the agreed price.'
                      : null;
                },
              ),
              const SizedBox(height: 14),
            ],
            if (o.delivery)
              TextFormField(
                controller: _fee,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                    labelText:
                        'Delivery cost (${o.currency == 'GBP' ? '£' : 'GH₵'})',
                    helperText: 'Type 0 if delivery is free.'),
                validator: (_) {
                  final n = _typedFee;
                  return n == null || !n.isFinite || n < 0
                      ? 'Enter the delivery cost.'
                      : null;
                },
              ),
            const SizedBox(height: 14),
            if (!widget.seller)
              TextFormField(
                controller: _pay,
                minLines: 2,
                maxLines: 5,
                maxLength: 500,
                decoration: InputDecoration(
                    labelText: cash
                        ? 'Message to the customer (optional)'
                        : 'How to pay TEHCS',
                    helperText: cash
                        ? null
                        : 'For example the mobile money number and name, or the bank details.',
                    helperMaxLines: 3),
                validator: (v) => !cash && (v ?? '').trim().isEmpty
                    ? 'Tell the customer how to pay.'
                    : null,
              ),
          ]),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('Back')),
        FilledButton(
            onPressed: () {
              if (!_form.currentState!.validate()) return;
              Navigator.pop(context, (
                fee: o.delivery ? _typedFee : null,
                price: widget.seller ? null : _number(_price),
                payInfo: _pay.text.trim()
              ));
            },
            child: Text(o.status == 'placed' ? 'Confirm order' : 'Save')),
      ],
    );
  }
}
