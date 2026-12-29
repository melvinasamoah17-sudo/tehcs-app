import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../services/fashion_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/dash_theme.dart';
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
        backgroundColor: AppTheme.offWhite,
        appBar: fashionBar('My fashion orders'),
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
                  'You have no orders yet. What you buy in Fashion & Style shows here.');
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
  const FashionOrderCard(
      {super.key,
      required this.order,
      required this.service,
      this.manage = false});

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
                      order: o, service: service, manage: manage))),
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
  final bool manage;
  const FashionOrderScreen(
      {super.key,
      required this.order,
      required this.service,
      this.manage = false});

  @override
  State<FashionOrderScreen> createState() => _FashionOrderScreenState();
}

class _FashionOrderScreenState extends State<FashionOrderScreen> {
  late final _stream = widget.service.order(widget.order.id);
  late final _warnings = widget.manage && widget.order.status == 'placed'
      ? widget.service.priceWarnings(widget.order)
      : null;
  bool _busy = false;

  Future<void> _run(Future<void> Function() work, String done) async {
    if (_busy) return;
    setState(() => _busy = true);
    await fashionDo(context, work, done: done);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _cancel(FashionOrder o) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel this order?'),
        content: Text(widget.manage
            ? 'The customer will see that order ${o.ref} is cancelled.${o.stockTaken ? ' The items go back into stock.' : ''}${o.paid ? ' It is marked as paid, so remember to give the money back.' : ''}'
            : 'Order ${o.ref} will not be prepared.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep order')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Cancel order',
                  style: TextStyle(color: AppTheme.red))),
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
    final last = await widget.service.lastPayInfo(o);
    if (!mounted) return;
    final typed = await showDialog<({double? fee, String payInfo})>(
        context: context,
        builder: (_) => FashionConfirmDialog(order: o, payInfo: last));
    if (typed == null) return;
    widget.service.rememberPayInfo(o, typed.payInfo).ignore();
    await _run(
        () => widget.service.setStatus(o, 'confirmed',
            deliveryFee: typed.fee, payInfo: typed.payInfo),
        'Order confirmed. The items are out of your stock.');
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

  List<Widget> _content(FashionOrder o) => [
        _box('Tracking', [
          if (o.status == 'cancelled')
            _step('Cancelled', o.reached('cancelled'),
                done: true, last: true, color: AppTheme.red)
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
          if (o.delivery)
            _row(
                'Delivery',
                o.deliveryFee == null
                    ? 'Added when confirmed'
                    : o.deliveryFee == 0
                        ? 'Free'
                        : fashionMoney(o.deliveryFee!, o.currency)),
          _row('Total to pay', fashionMoney(o.total, o.currency), strong: true),
        ]),
        _box('Payment', [
          _row('Paying by', o.payment),
          _row('Payment', o.paid ? 'Received' : 'Not received yet'),
          if (o.payInfo.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('How to pay', style: _small),
            SelectableText(o.payInfo, style: _text),
          ],
          if (!widget.manage && !o.paid && o.status == 'placed')
            Text('Please wait until your order is confirmed before you pay.',
                style: _small),
        ]),
        _box(o.delivery ? 'Delivery' : 'Collection', [
          if (widget.manage) _row('Customer', o.customerName),
          if (widget.manage && o.customerEmail.isNotEmpty)
            _row('Email', o.customerEmail),
          _row('Phone', o.phone),
          if (o.delivery) _row('Address', o.address),
          if (o.note.isNotEmpty) _row('Note', o.note),
          _row('Sold by', o.vendorName),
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

  List<Widget> _sellerButtons(FashionOrder o) => [
        FilledButton(
          style: fashionButton(),
          onPressed: _busy ? null : () => _next(o),
          child: Text(_busy
              ? 'Saving…'
              : o.status == 'placed'
                  ? 'Confirm this order'
                  : 'Mark as “${fashionStatus(o.next!, delivery: o.delivery)}”'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
            onPressed: _busy
                ? null
                : () => _run(() => widget.service.setPaid(o, !o.paid),
                    o.paid ? 'Marked as not paid' : 'Marked as paid'),
            style: OutlinedButton.styleFrom(foregroundColor: Dash.accent),
            child: Text(o.paid ? 'Mark as not paid' : 'Mark as paid')),
        TextButton(
            onPressed: _busy ? null : () => _cancel(o),
            child: const Text('Cancel order',
                style: TextStyle(color: AppTheme.red))),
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
    final c = done ? color ?? const Color(0xFF15803D) : Dash.textMute;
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

/// Asks the seller for the delivery cost and how the customer can pay.
class FashionConfirmDialog extends StatefulWidget {
  final FashionOrder order;
  final String payInfo;
  const FashionConfirmDialog(
      {super.key, required this.order, this.payInfo = ''});

  @override
  State<FashionConfirmDialog> createState() => _FashionConfirmDialogState();
}

class _FashionConfirmDialogState extends State<FashionConfirmDialog> {
  final _form = GlobalKey<FormState>();
  final _fee = TextEditingController();
  late final _pay = TextEditingController(text: widget.payInfo);

  @override
  void dispose() {
    _fee.dispose();
    _pay.dispose();
    super.dispose();
  }

  double? get _typedFee =>
      double.tryParse(_fee.text.replaceAll(',', '').trim());

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final cash = o.payment.startsWith('Cash');
    return AlertDialog(
      title: const Text('Confirm this order'),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
                'The customer pays by ${o.payment}. The items come out of your stock.'),
            const SizedBox(height: 14),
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
            TextFormField(
              controller: _pay,
              minLines: 2,
              maxLines: 5,
              maxLength: 500,
              decoration: InputDecoration(
                  labelText: cash
                      ? 'Message to the customer (optional)'
                      : 'How to pay',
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
                payInfo: _pay.text.trim()
              ));
            },
            child: const Text('Confirm order')),
      ],
    );
  }
}
