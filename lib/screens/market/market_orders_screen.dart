import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/market_service.dart';
import '../../services/payment_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/dash_theme.dart';
import '../../widgets/pay_box.dart';
import 'market_widgets.dart';

/// The customer's market orders, newest first.
class MarketOrdersScreen extends StatefulWidget {
  final MarketService? service;
  final PaymentService? payments;
  final bool justSent;
  const MarketOrdersScreen(
      {super.key, this.service, this.payments, this.justSent = false});

  @override
  State<MarketOrdersScreen> createState() => _MarketOrdersScreenState();
}

class _MarketOrdersScreenState extends State<MarketOrdersScreen> {
  late final _service = widget.service ?? MarketService.instance;
  late final _feed = _service.myOrders();

  Future<void> _cancel(MarketOrder o) async {
    final sure = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Cancel this order?'),
              content: Text(
                  'Order ${o.ref} is cancelled at once. You have not paid anything for it.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Keep it')),
                TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Cancel the order',
                        style: TextStyle(color: AppTheme.red))),
              ],
            ));
    if (sure != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    var text = 'Order cancelled';
    try {
      await _service.cancel(o);
    } on MarketException catch (e) {
      text = e.message;
    }
    messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Dash.page,
        appBar: marketBar('My market orders'),
        body: StreamBuilder(
          stream: _feed,
          builder: (context, s) {
            if (s.hasError) {
              return const FashionMessage(Icons.cloud_off_rounded,
                  'Your orders could not be loaded. Check your internet and open this page again.');
            }
            final list = s.data;
            if (list == null) {
              return Center(child: CircularProgressIndicator(color: marketInk));
            }
            return ListView(padding: const EdgeInsets.all(16), children: [
              if (widget.justSent)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                      color: kMarketColor,
                      borderRadius: BorderRadius.circular(14)),
                  child: Text(
                      'Your order was sent. TEHCS confirms it and tells you how to pay. We shop once the money is here.',
                      style: GoogleFonts.inter(
                          fontSize: 14.5,
                          height: 1.45,
                          fontWeight: FontWeight.w600,
                          color: Colors.white)),
                ),
              if (list.isEmpty)
                const FashionMessage(Icons.shopping_basket_outlined,
                    'You have not ordered from the market yet.'),
              for (final o in list) _card(o),
            ]);
          },
        ),
      );

  Widget _card(MarketOrder o) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: Dash.card,
            border: Border.all(color: Dash.border),
            borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(o.state,
              style: stayTitle().copyWith(
                  color: o.status == 'cancelled' ? AppTheme.red : marketInk)),
          Text('Order ${o.ref}', style: staySmall),
          if (o.open) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
                value: (marketSteps.indexOf(o.status) + 1) / marketSteps.length,
                semanticsLabel: 'Progress of your order',
                color: marketInk,
                backgroundColor: Dash.border,
                borderRadius: BorderRadius.circular(4)),
          ],
          const SizedBox(height: 8),
          if (o.reason.isNotEmpty) Text(o.reason, style: stayBody),
          Text('Delivery: ${o.when}',
              style: stayBody.copyWith(color: Dash.text)),
          Text(o.address, style: stayBody),
          const Divider(height: 20),
          for (final i in o.items)
            MarketSum('${i.qty} × ${i.name} (${i.unit})', i.price * i.qty),
          MarketSum('Shopping fee', o.shoppingFee),
          MarketSum('Delivery to ${o.area}', o.deliveryFee),
          if (o.expressFee > 0) MarketSum('Express', o.expressFee),
          MarketSum('Total (estimate)', o.total, strong: true),
          if (o.payInfo.isNotEmpty && o.due != null && !o.payState.paid) ...[
            const SizedBox(height: 8),
            Text('How to pay', style: stayTitle(14)),
            SelectableText(o.payInfo, style: stayBody),
            Text('Write ${o.ref} with your payment.', style: stayBody),
          ],
          if (o.due != null || o.payState.paid || o.payState.givenBack)
            PayBox(
                key: ValueKey('pay ${o.id}'),
                kind: 'market',
                id: o.id,
                state: o.payState,
                due: o.due,
                name: 'market order ${o.ref}',
                service: widget.payments),
          if (o.open)
            Wrap(spacing: 4, children: [
              TextButton(
                  onPressed: () => fashionChat(context),
                  child: const Text('Message TEHCS')),
              if (o.canCancel)
                TextButton(
                    onPressed: () => _cancel(o),
                    child: const Text('Cancel order',
                        style: TextStyle(color: AppTheme.red))),
            ]),
        ]),
      );
}
