import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Pages on tehcs.com. The drafts are in the project's `legal` folder.
const kPrivacyUrl = 'https://tehcs.com/tehcs_privacy_policy.html';
const kTermsUrl = 'https://tehcs.com/tehcs_terms.html';

Future<void> openLegalPage(BuildContext context, String url) async {
  var opened = false;
  try {
    opened =
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open the page. Visit $url')));
  }
}

/// "[prefix] Terms of Service and Privacy Policy." with both names tappable.
class LegalText extends StatefulWidget {
  final String prefix;
  final TextStyle style;
  final Color linkColor;
  final TextAlign textAlign;
  final Future<void> Function(BuildContext, String) open;
  const LegalText({
    super.key,
    required this.prefix,
    required this.style,
    required this.linkColor,
    this.textAlign = TextAlign.start,
    this.open = openLegalPage,
  });

  @override
  State<LegalText> createState() => _LegalTextState();
}

class _LegalTextState extends State<LegalText> {
  late final _terms = TapGestureRecognizer()
    ..onTap = () => widget.open(context, kTermsUrl);
  late final _privacy = TapGestureRecognizer()
    ..onTap = () => widget.open(context, kPrivacyUrl);

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final link = TextStyle(
        color: widget.linkColor,
        fontWeight: FontWeight.w700,
        decoration: TextDecoration.underline,
        decorationColor: widget.linkColor);
    return Text.rich(
      TextSpan(text: '${widget.prefix} ', children: [
        TextSpan(text: 'Terms of Service', style: link, recognizer: _terms),
        const TextSpan(text: ' and '),
        TextSpan(text: 'Privacy Policy', style: link, recognizer: _privacy),
        const TextSpan(text: '.'),
      ]),
      style: widget.style,
      textAlign: widget.textAlign,
    );
  }
}
