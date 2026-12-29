import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/fashion_service.dart';
import '../../services/region_service.dart';
import '../../theme/app_theme.dart';
import 'fashion_manage.dart';
import 'fashion_widgets.dart';

/// "Sell with us": ask to become a seller, then run the shop once approved.
class FashionSellerScreen extends StatefulWidget {
  final FashionService service;
  const FashionSellerScreen({super.key, required this.service});

  @override
  State<FashionSellerScreen> createState() => _FashionSellerScreenState();
}

class _FashionSellerScreenState extends State<FashionSellerScreen> {
  late final _shop = widget.service.myShop();
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _about = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    for (final c in [_name, _phone, _about]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _sending = true);
    await fashionDo(
        context,
        () => widget.service.register(
            shopName: _name.text.trim(),
            phone: _phone.text.trim(),
            about: _about.text.trim()),
        done: 'Your request was sent');
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: _shop,
        builder: (context, s) {
          final shop = s.data;
          final approved = shop?.status == 'approved';
          return Scaffold(
            backgroundColor: approved ? AppTheme.offWhite : AppTheme.white,
            appBar: fashionBar(approved ? shop!.shopName : 'Sell with us'),
            body: s.hasError
                ? const FashionMessage(Icons.cloud_off_rounded,
                    'This page could not be loaded. Check your internet and open it again.')
                : s.connectionState == ConnectionState.waiting
                    ? const Center(
                        child: CircularProgressIndicator(color: kFashionColor))
                    : switch (shop?.status) {
                        null => _register(),
                        'approved' =>
                          FashionManage(service: widget.service, shop: shop),
                        'suspended' => FashionMessage(
                            Icons.pause_circle_outline,
                            'Your shop is paused, so customers cannot see your products. Please contact TEHCS to talk about it.',
                            action: 'Message TEHCS',
                            onAction: () => fashionChat(context)),
                        _ => FashionMessage(Icons.hourglass_top_rounded,
                            'Thank you! TEHCS is checking your request for “${shop!.shopName}”. When it is approved, you add your products here.'),
                      },
          );
        },
      );

  Widget _register() => Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Text('Open your own fashion shop in the TEHCS app',
              style: GoogleFonts.poppins(
                  fontSize: 20,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.navyDark)),
          const SizedBox(height: 8),
          Text(
              'Tell us about your shop. We check every seller before they start. Once approved, you add products, set your prices and prepare your own orders. Customers pay TEHCS, and TEHCS pays you after the order is finished.',
              style: GoogleFonts.inter(
                  fontSize: 14.5, height: 1.5, color: AppTheme.textMid)),
          const SizedBox(height: 20),
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
                labelText: 'Shop name', helperText: 'Customers see this name.'),
            validator: (v) {
              final t = (v ?? '').trim();
              if (t.isEmpty) return 'Please enter your shop name.';
              if (t.length > 60) return 'Please use a shorter name.';
              // Customers must not mistake a seller for TEHCS itself.
              return RegExp('tehcs|twitch ?empire', caseSensitive: false)
                      .hasMatch(t)
                  ? 'Please choose a name without TEHCS or Twitch Empire.'
                  : null;
            },
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
                labelText: 'Phone number',
                hintText: RegionService.current.phoneHint),
            validator: (v) {
              final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
              return digits.length < 9 || (v ?? '').trim().length > 30
                  ? 'Please enter your phone number.'
                  : null;
            },
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _about,
            minLines: 3,
            maxLines: 6,
            maxLength: 1000,
            decoration: const InputDecoration(
                labelText: 'What do you sell, and where are you based?'),
            validator: (v) => (v ?? '').trim().isEmpty
                ? 'Please tell us about your shop.'
                : null,
          ),
          const SizedBox(height: 14),
          FilledButton(
              style: fashionButton(),
              onPressed: _sending ? null : _send,
              child: Text(_sending ? 'Sending…' : 'Send request')),
        ]),
      );
}
