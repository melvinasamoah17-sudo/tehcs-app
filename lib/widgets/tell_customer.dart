import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';
import '../theme/dash_theme.dart';

/// A number WhatsApp understands: country code first, digits only. A local
/// number (starting with 0) gets the code of the customer's country.
String whatsAppNumber(String phone, {required bool uk}) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  if (digits.startsWith('00')) return digits.substring(2);
  return digits.startsWith('0')
      ? '${uk ? 44 : 233}${digits.substring(1)}'
      : digits;
}

Uri callUri(String phone) =>
    Uri.parse('tel:${phone.replaceAll(RegExp(r'[^\d+]'), '')}');
Uri textUri(String phone, String message) => Uri.parse(
    'sms:${phone.replaceAll(RegExp(r'[^\d+]'), '')}?body=${Uri.encodeComponent(message)}');
Uri whatsAppUri(String phone, String message, {required bool uk}) => Uri.parse(
    'https://wa.me/${whatsAppNumber(phone, uk: uk)}?text=${Uri.encodeComponent(message)}');

/// Passes on what was agreed: call the customer, or send [message] as a text
/// or on WhatsApp. Nothing goes out until the person presses send there.
class TellCustomer extends StatelessWidget {
  final String phone, message;
  final bool uk;
  const TellCustomer(
      {super.key,
      required this.phone,
      required this.message,
      required this.uk});

  @override
  Widget build(BuildContext context) {
    Future<void> open(Uri uri) async {
      final messenger = ScaffoldMessenger.of(context);
      var ok = false;
      try {
        ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {}
      if (!ok) {
        messenger.showSnackBar(
            const SnackBar(content: Text('This could not be opened.')));
      }
    }

    Widget button(IconData icon, String label, Uri uri) => OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
            foregroundColor: Dash.accent,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10)),
        onPressed: () => open(uri),
        icon: Icon(icon, size: 18),
        label: Text(label));
    return Wrap(spacing: 8, runSpacing: 8, children: [
      button(Icons.phone_outlined, 'Call', callUri(phone)),
      button(Icons.sms_outlined, 'Text', textUri(phone, message)),
      button(
          Icons.chat_outlined, 'WhatsApp', whatsAppUri(phone, message, uk: uk)),
    ]);
  }
}

/// Asks the admin to pass on what was just saved.
Future<void> showTellCustomer(BuildContext context,
        {required String title,
        required String name,
        required String phone,
        required String message,
        required bool uk}) =>
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Dash.card,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Dash.text)),
            Text('Now tell $name:',
                style: GoogleFonts.inter(fontSize: 14, color: Dash.textMid)),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                  color: Dash.field,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Dash.border)),
              child: Text(message,
                  style: GoogleFonts.inter(
                      fontSize: 14, height: 1.45, color: Dash.text)),
            ),
            const SizedBox(height: 14),
            if (phone.trim().isEmpty)
              const Text('This customer gave no phone number.',
                  style: TextStyle(color: AppTheme.red))
            else
              TellCustomer(phone: phone, message: message, uk: uk),
          ]),
        ),
      ),
    );
