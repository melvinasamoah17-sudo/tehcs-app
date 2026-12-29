import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../screens/booking_screen.dart';
import '../services/added_services.dart';
import '../theme/app_theme.dart';
import '../theme/dash_theme.dart';

/// One titled list of services on a [ServicePage].
class ServiceSection {
  final String title;
  final String? text, photo;
  final List<Map<String, String>> services;
  const ServiceSection(
      {required this.title, required this.services, this.text, this.photo});
}

/// The page of one service area: poster, introduction, what can be booked,
/// how it works and why to choose it.
class ServicePage extends StatefulWidget {
  final String category, title, tagline, about, action, closing;
  final String poster, posterLabel, whyTitle;
  final String? whyPhoto;
  final Color color;
  final IconData Function(String service) iconOf;
  final List<ServiceSection> sections;
  final List<(IconData, String, String)> steps;
  final List<String> reasons;
  const ServicePage({
    super.key,
    required this.category,
    required this.title,
    required this.tagline,
    required this.about,
    required this.action,
    required this.closing,
    required this.poster,
    required this.posterLabel,
    required this.whyTitle,
    required this.color,
    required this.iconOf,
    required this.sections,
    required this.steps,
    required this.reasons,
    this.whyPhoto,
  });
  @override
  State<ServicePage> createState() => _ServicePageState();
}

class _ServicePageState extends State<ServicePage> {
  final _servicesKey = GlobalKey();

  void _book(Map<String, dynamic> s) => Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => BookingScreen(
              service: s['name'] as String,
              icon: s['icon'] as String,
              category: widget.category)));

  @override
  Widget build(BuildContext context) {
    final w = widget;
    return Scaffold(
      backgroundColor: Dash.page,
      appBar: AppBar(
        backgroundColor: AppTheme.navyDark,
        foregroundColor: Colors.white,
        title: Text(w.category,
            style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Colors.white)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 32),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _photo(w.poster, 1024 / 500, label: w.posterLabel),
          _intro(),
          SizedBox(key: _servicesKey),
          for (final s in w.sections) ...[
            _heading(s.title),
            if (s.photo != null) _rounded(_photo(s.photo!, 1.35)),
            if (s.text != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Text(s.text!, style: _body),
              ),
            for (final service in s.services) _service(service),
          ],
          ValueListenableBuilder(
            valueListenable: AddedServices.list,
            builder: (_, __, ___) {
              final added = AddedServices.of(w.category, builtIn: [
                for (final s in w.sections)
                  for (final service in s.services) service['name']!
              ]);
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (added.isNotEmpty && w.sections.length > 1)
                      _heading('More services'),
                    for (final s in added) _service(s.toCard()),
                  ]);
            },
          ),
          _heading('How it works'),
          for (var i = 0; i < w.steps.length; i++) _step(i),
          _heading(w.whyTitle),
          if (w.whyPhoto != null) ...[
            _rounded(_photo(w.whyPhoto!, 1)),
            const SizedBox(height: 16),
          ],
          for (final r in w.reasons) _reason(r),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
            child: Text(w.closing,
                style: GoogleFonts.poppins(
                    fontSize: 15,
                    height: 1.5,
                    fontWeight: FontWeight.w600,
                    color: Dash.accent)),
          ),
        ]),
      ),
    );
  }

  TextStyle get _body =>
      GoogleFonts.inter(fontSize: 14, color: Dash.textMid, height: 1.5);

  Widget _photo(String asset, double ratio, {String? label}) => AspectRatio(
        aspectRatio: ratio,
        child: Image.asset(asset,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            semanticLabel: label,
            excludeFromSemantics: label == null),
      );

  Widget _rounded(Widget child) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: ClipRRect(borderRadius: BorderRadius.circular(16), child: child),
      );

  Widget _intro() => Container(
        width: double.infinity,
        color: Dash.panel,
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.title,
              style: GoogleFonts.poppins(
                  fontSize: 23,
                  height: 1.25,
                  fontWeight: FontWeight.w800,
                  color: Colors.white)),
          const SizedBox(height: 4),
          Text(widget.tagline,
              style: GoogleFonts.poppins(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.gold)),
          const SizedBox(height: 10),
          Text(widget.about, style: _body.copyWith(color: Colors.white70)),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Scrollable.ensureVisible(
                  _servicesKey.currentContext!,
                  duration: const Duration(milliseconds: 400),
                  curve: Curves.easeInOut),
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.gold,
                  foregroundColor: AppTheme.navyDark,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: const StadiumBorder()),
              child: Text(widget.action,
                  style: GoogleFonts.poppins(
                      fontSize: 15, fontWeight: FontWeight.w700)),
            ),
          ),
        ]),
      );

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 26, 16, 12),
        child: Text(text,
            style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Dash.text)),
      );

  Widget _service(Map<String, dynamic> s) {
    final name = s['name'] as String;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      decoration: BoxDecoration(
          color: Dash.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Dash.border)),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () => _book(s),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              _iconBox(s['added'] == true
                  ? Text(s['icon'] as String,
                      style: const TextStyle(fontSize: 24))
                  : Icon(widget.iconOf(name), size: 25, color: Dash.on(widget.color))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          style: GoogleFonts.poppins(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: Dash.accent)),
                      const SizedBox(height: 3),
                      Text(s['desc'] as String,
                          style: _body.copyWith(fontSize: 13)),
                    ]),
              ),
              const SizedBox(width: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                    color: widget.color,
                    borderRadius: BorderRadius.circular(100)),
                child: Text('Book',
                    style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.white)),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _iconBox(Widget child) => Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: widget.color.withValues(alpha: .09),
            borderRadius: BorderRadius.circular(12)),
        child: child,
      );

  Widget _step(int i) {
    final (icon, title, desc) = widget.steps[i];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _iconBox(Icon(icon, size: 24, color: Dash.on(widget.color))),
        const SizedBox(width: 14),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${i + 1}. $title',
                style: GoogleFonts.poppins(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: Dash.accent)),
            Text(desc, style: _body.copyWith(fontSize: 13)),
          ]),
        ),
      ]),
    );
  }

  Widget _reason(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.check_circle_rounded,
              size: 20, color: AppTheme.green),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: _body)),
        ]),
      );
}
