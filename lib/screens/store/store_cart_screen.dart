import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/region_service.dart';
import '../../services/store_service.dart';
import '../../theme/app_theme.dart';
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
  'GB': ['Bank transfer', 'Card payment', 'Cash on delivery'],
};

/// The website sends mobile money as "Mobile Money (MTN MoMo)".
String _paymentText(String p) =>
    p.contains('Mo') || p.contains('Telecel') ? 'Mobile Money ($p)' : p;

/// Cart and checkout. The order goes to the store team on WhatsApp.
class StoreCartScreen extends StatefulWidget {
  final StoreService service;
  final StoreCart cart;
  final Future<bool> Function(BuildContext, Uri) openLink;
  const StoreCartScreen(
      {super.key,
      required this.service,
      required this.cart,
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
  String? _payment;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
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

  Future<void> _send(List<StoreLine> lines) async {
    if (_sending || !_form.currentState!.validate()) return;
    setState(() => _sending = true);
    final region = RegionService.current;
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final ref =
        List.generate(6, (_) => chars[Random().nextInt(chars.length)]).join();
    final link = storeWhatsApp(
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
    final opened = await widget.openLink(context, link);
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
            [widget.cart, widget.service.products, RegionService.notifier]),
        builder: (context, _) {
          final lines = _lines;
          return Scaffold(
            backgroundColor: AppTheme.white,
            appBar: AppBar(
              backgroundColor: AppTheme.white,
              foregroundColor: AppTheme.navyDark,
              surfaceTintColor: Colors.transparent,
              title: Text('Your cart',
                  style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.navyDark)),
            ),
            body: lines.isEmpty
                ? Center(
                    child: Text('Your cart is empty.',
                        style: GoogleFonts.inter(
                            fontSize: 15, color: AppTheme.textMid)))
                : _checkout(lines),
          );
        },
      );

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Text(text,
            style: GoogleFonts.poppins(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppTheme.navyDark)),
      );

  Widget _field(TextEditingController c, String label,
          {String? hint, TextInputType? type, int lines = 1, String? error}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: c,
          keyboardType: type,
          minLines: 1,
          maxLines: lines,
          decoration: InputDecoration(labelText: label, hintText: hint),
          validator: error == null
              ? null
              : (v) => (v ?? '').trim().isEmpty ? error : null,
        ),
      );

  Widget _checkout(List<StoreLine> all) {
    final region = RegionService.current;
    // Changing country can leave items without a price there.
    final lines = all.where((l) => l.product.canBuy(region)).toList();
    final payments = _payments[region.code]!;
    if (!payments.contains(_payment)) _payment = null;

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
                child: Text('Total',
                    style: GoogleFonts.poppins(
                        fontSize: 16, fontWeight: FontWeight.w600))),
            Text(storeMoney(storeTotal(lines, region), region),
                style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.navyDark)),
          ]),
          Text('Delivery cost is agreed with you on WhatsApp.',
              style: GoogleFonts.inter(fontSize: 13, color: AppTheme.textMid)),
          _heading('Delivery details'),
          _field(_name, 'Your name', error: 'Please enter your name.'),
          _field(_phone, 'Phone number',
              hint: region.phoneHint,
              type: TextInputType.phone,
              error: 'Please enter your phone number.'),
          _field(_address, 'Delivery address',
              hint: region.addressHint,
              lines: 3,
              error: 'Please enter your delivery address.'),
          _field(_note, 'Note (optional)', lines: 3),
          _heading('How would you like to pay?'),
          FormField<String>(
            key: ValueKey(region.code),
            validator: (_) =>
                _payment == null ? 'Please choose how to pay.' : null,
            builder: (state) =>
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final p in payments)
                  ChoiceChip(
                    label: Text(p),
                    selected: _payment == p,
                    onSelected: (_) {
                      setState(() => _payment = p);
                      state.didChange(p);
                    },
                  ),
              ]),
              if (state.hasError)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(state.errorText!,
                      style:
                          GoogleFonts.inter(fontSize: 13, color: AppTheme.red)),
                ),
            ]),
          ),
          const SizedBox(height: 8),
          Text('Nothing is charged now. You pay after we confirm your order.',
              style: GoogleFonts.inter(fontSize: 13, color: AppTheme.textMid)),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: lines.isEmpty || _sending ? null : () => _send(lines),
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF15803D),
                padding: const EdgeInsets.symmetric(vertical: 14)),
            icon: const Icon(Icons.send_rounded, size: 19),
            label: const Text('Send order on WhatsApp'),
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
                    color: price == null ? AppTheme.red : AppTheme.textMid)),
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
