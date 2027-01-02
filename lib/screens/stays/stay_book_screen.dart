import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/region_service.dart';
import '../../services/stay_booking.dart';
import '../../services/stay_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/dash_theme.dart';
import '../fashion/fashion_widgets.dart' show FashionStepper;
import 'my_stays_screen.dart';
import 'stay_calendar.dart';
import 'stay_widgets.dart';

/// Choose the dates and ask for the stay.
class StayBookScreen extends StatefulWidget {
  final StayService service;
  final StayProperty property;
  final StaySettings settings;
  final StayDates? dates;
  final int guests;

  /// Asks to allow alerts once something was requested.
  final Future<void> Function()? askForAlerts;
  const StayBookScreen(
      {super.key,
      required this.service,
      required this.property,
      required this.settings,
      this.dates,
      this.guests = 1,
      this.askForAlerts});

  @override
  State<StayBookScreen> createState() => _StayBookScreenState();
}

class _StayBookScreenState extends State<StayBookScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _note = TextEditingController();
  late StayDates? _dates = widget.dates;
  late int _guests = widget.guests.clamp(1, widget.property.guests);
  Set<String>? _taken;
  bool _sending = false;
  String? _error, _loadError;

  @override
  void initState() {
    super.initState();
    _load();
    widget.service.profile().then((p) {
      if (!mounted) return;
      if (_name.text.isEmpty) _name.text = p.name;
      if (_phone.text.isEmpty) _phone.text = p.phone;
    });
  }

  Future<void> _load() async {
    if (_loadError != null) setState(() => _loadError = null);
    try {
      final id = widget.property.id;
      final taken = (await widget.service.taken([id]))[id]!;
      if (!mounted) return;
      setState(() {
        _taken = taken;
        if (_dates != null && !_dates!.free(taken)) _dates = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loadError = e is StayException
            ? e.message
            : 'The calendar could not be loaded. Please try again.');
      }
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  double? get _total => _dates == null
      ? null
      : stayTotal(widget.property, widget.settings, _dates!.nights);

  Future<void> _send() async {
    if (_sending) return;
    final total = _total;
    final problem = _dates == null
        ? 'Please choose the day you arrive and the day you leave.'
        : total == null
            ? stayWhyNot(widget.property, widget.settings, _dates!.nights)
            : !_form.currentState!.validate()
                ? 'Please check the boxes marked in red.'
                : null;
    setState(() => _error = problem);
    if (problem != null) return;
    FocusScope.of(context).unfocus();
    setState(() => _sending = true);
    final nav = Navigator.of(context);
    try {
      await widget.service.request(widget.property, widget.settings, _dates!,
          guests: _guests,
          name: _name.text.trim(),
          phone: _phone.text.trim(),
          note: _note.text.trim(),
          total: total!);
      widget.askForAlerts?.call().ignore();
      if (!mounted) return;
      nav.pushReplacement(MaterialPageRoute(
          builder: (_) => MyStaysScreen(
              service: widget.service,
              settings: widget.settings,
              justSent: true)));
      return;
    } on StayException catch (e) {
      _error = e.message;
      // The nights may have gone in the meantime.
      _load();
    } catch (_) {
      _error = 'Your request could not be sent. Please try again.';
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.property;
    return Scaffold(
      backgroundColor: Dash.plain,
      appBar: stayBar('Ask for this stay'),
      body: _loadError != null
          ? FashionMessage(Icons.cloud_off_rounded, _loadError!,
              action: 'Try again', onAction: _load)
          : _taken == null
              ? Center(child: CircularProgressIndicator(color: stayInk))
              : Form(
                  key: _form,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(p.title, style: stayTitle(18)),
                          Text(p.where, style: stayBody),
                          const SizedBox(height: 16),
                          StayDatesPicker(
                              // Starts again when other nights are gone.
                              key: ValueKey(_taken),
                              taken: _taken!,
                              initial: _dates,
                              onChanged: (d) => setState(() {
                                    _dates = d;
                                    _error = null;
                                  })),
                          const SizedBox(height: 12),
                          if (_dates != null) _price(),
                          Row(children: [
                            Expanded(
                                child:
                                    Text('Guests', style: stayTitle(15))),
                            FashionStepper(
                                name: 'guest',
                                quantity: _guests,
                                min: 1,
                                max: p.guests,
                                onChanged: (n) =>
                                    setState(() => _guests = n)),
                          ]),
                          const SizedBox(height: 14),
                          TextFormField(
                              controller: _name,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                  labelText: 'Name of the guest'),
                              validator: (v) {
                                final t = (v ?? '').trim();
                                return t.isEmpty || t.length > 100
                                    ? 'Please enter the guest’s name.'
                                    : null;
                              }),
                          const SizedBox(height: 14),
                          TextFormField(
                              controller: _phone,
                              keyboardType: TextInputType.phone,
                              decoration: InputDecoration(
                                  labelText: 'Phone number',
                                  hintText: RegionService.current.phoneHint,
                                  helperText:
                                      'TEHCS calls you. The host does not see it.'),
                              validator: (v) {
                                final digits =
                                    (v ?? '').replaceAll(RegExp(r'\D'), '');
                                return digits.length < 9 ||
                                        (v ?? '').trim().length > 30
                                    ? 'Please enter your phone number.'
                                    : null;
                              }),
                          const SizedBox(height: 14),
                          TextFormField(
                              controller: _note,
                              minLines: 2,
                              maxLines: 5,
                              maxLength: 1000,
                              decoration: const InputDecoration(
                                  labelText: 'Anything else? (optional)',
                                  helperText:
                                      'For example what time you arrive. The host sees this.')),
                          const SizedBox(height: 8),
                          Text(
                              'You pay nothing now. TEHCS checks with the host, then confirms your stay and tells you how to pay. ${widget.settings.cancellation}',
                              style: staySmall),
                          const SizedBox(height: 14),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Semantics(
                                liveRegion: true,
                                child: Text(_error!,
                                    style: GoogleFonts.inter(
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.red)),
                              ),
                            ),
                          FilledButton(
                              style: stayButton(),
                              onPressed: _sending ? null : _send,
                              child: Text(
                                  _sending ? 'Sending…' : 'Send request')),
                        ]),
                  ),
                ),
    );
  }

  Widget _price() {
    final nights = _dates!.nights, total = _total;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: Dash.field, borderRadius: BorderRadius.circular(12)),
      child: total == null
          ? Text(stayWhyNot(widget.property, widget.settings, nights),
              style: stayBody.copyWith(color: AppTheme.red))
          : Row(children: [
              Expanded(
                  child: Text(nights == 1 ? '1 night' : '$nights nights',
                      style: stayBody)),
              Flexible(
                child: Text(stayMoney(total, widget.property.currency),
                    textAlign: TextAlign.end, style: stayTitle(18)),
              ),
            ]),
    );
  }
}
