import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/region_service.dart';
import '../../services/stay_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/dash_theme.dart';
import '../fashion/fashion_widgets.dart' show fashionChat;
import 'my_stays_screen.dart';
import 'stay_calendar.dart';
import 'stay_earnings_screen.dart';
import 'stay_form.dart';
import 'stay_screen.dart';
import 'stay_widgets.dart';

const stayOwnerKinds = [
  'I own the property',
  'Serviced apartment company',
  'Accommodation business',
  'I manage it for the owner',
];

/// Register as an owner, then add and look after your places.
class StayOwnerScreen extends StatefulWidget {
  final StayService? service;
  const StayOwnerScreen({super.key, this.service});

  @override
  State<StayOwnerScreen> createState() => _StayOwnerScreenState();
}

class _StayOwnerScreenState extends State<StayOwnerScreen> {
  late final _service = widget.service ?? StayService.instance;
  late final _me = _service.me();
  late final _settings = _service.settings();
  late final _mine = _service.mine();
  late final _guests = _service.forMyPlaces();
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _based = TextEditingController();
  final _about = TextEditingController();
  String? _kind;
  bool _mayLet = false, _sending = false;

  @override
  void dispose() {
    for (final c in [_name, _phone, _based, _about]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _sending = true);
    await stayDo(
        context,
        () => _service.register(
            name: _name.text.trim(),
            kind: _kind!,
            phone: _phone.text.trim(),
            based: _based.text.trim(),
            about: _about.text.trim()),
        done: 'Your request was sent');
    if (mounted) setState(() => _sending = false);
  }

  void _edit(StayOwner me, StaySettings settings, [StayProperty? p]) =>
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => StayForm(
                  service: _service,
                  owner: me,
                  settings: settings,
                  property: p)));

  @override
  Widget build(BuildContext context) => StreamBuilder(
      stream: _settings,
      builder: (context, set) => StreamBuilder(
            stream: _me,
            builder: (context, s) {
              final me = s.data, settings = set.data;
              final approved = me?.status == 'approved';
              return Scaffold(
                backgroundColor: approved ? Dash.page : Dash.plain,
                appBar: stayBar(approved ? 'My places' : 'List your property'),
                floatingActionButton: approved && settings != null
                    ? FloatingActionButton.extended(
                        backgroundColor: kStayColor,
                        foregroundColor: Colors.white,
                        onPressed: () => _edit(me!, settings),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Add a place'))
                    : null,
                body: s.hasError
                    ? const FashionMessage(Icons.cloud_off_rounded,
                        'This page could not be loaded. Check your internet and open it again.')
                    : settings == null ||
                            s.connectionState == ConnectionState.waiting
                        ? Center(
                            child: CircularProgressIndicator(color: stayInk))
                        : switch (me?.status) {
                            null => settings.ownersOpen
                                ? _register(settings)
                                : const FashionMessage(
                                    Icons.home_work_outlined,
                                    'You can’t list a property yet. Please look again soon.'),
                            'approved' => _list(me!, settings),
                            'suspended' => FashionMessage(
                                Icons.pause_circle_outline,
                                'Your account as an owner is paused, so customers cannot see your places. Please contact TEHCS to talk about it.',
                                action: 'Message TEHCS',
                                onAction: () => fashionChat(context)),
                            _ => const FashionMessage(
                                Icons.hourglass_top_rounded,
                                'Thank you! TEHCS is checking your request and will contact you to see your ID and proof that you may let the property. Once approved, you add your places here.'),
                          },
              );
            },
          ));

  Widget _list(StayOwner me, StaySettings settings) => StreamBuilder(
        stream: _mine,
        builder: (context, s) {
          if (s.hasError) {
            return const FashionMessage(Icons.cloud_off_rounded,
                'Your places could not be loaded. Check your internet and open this page again.');
          }
          final list = s.data;
          if (list == null) {
            return Center(child: CircularProgressIndicator(color: stayInk));
          }
          return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                Text(settings.commission, style: stayBody),
                const SizedBox(height: 12),
                StreamBuilder(
                  stream: _guests,
                  builder: (context, g) {
                    final waiting = (g.data ?? const [])
                        .where((b) =>
                            b.status == 'requested' &&
                            !b.tooLate &&
                            b.ownerSays.isEmpty)
                        .length;
                    return FilledButton.icon(
                        style: stayButton(),
                        onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) =>
                                    StayRequestsScreen(service: _service))),
                        icon: const Icon(Icons.luggage_outlined),
                        label: Text(waiting == 0
                            ? 'Guests at my places'
                            : waiting == 1
                                ? '1 guest waits for your answer'
                                : '$waiting guests wait for your answer'));
                  },
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                        foregroundColor: stayInk,
                        minimumSize: const Size(48, 48)),
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) =>
                                StayEarningsScreen(service: _service))),
                    icon: const Icon(Icons.payments_outlined),
                    label: const Text('My earnings')),
                const SizedBox(height: 16),
                if (list.isEmpty)
                  const FashionMessage(Icons.add_home_outlined,
                      'You have no places yet. Tap “Add a place” to start.'),
                for (final p in list)
                  StayCard(
                    property: p,
                    settings: settings,
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => StayScreen(
                                property: p,
                                settings: settings,
                                own: true,
                                service: _service))),
                    below: _below(me, settings, p),
                  ),
              ]);
        },
      );

  Widget _below(StayOwner me, StaySettings settings, StayProperty p) {
    final (state, color) = switch (p.status) {
      'approved' when !p.active => ('Hidden by you', Dash.textMid),
      'approved' when !settings.open => (
          'Approved. Customers see it when TEHCS Stays opens',
          stayInk
        ),
      'approved' => ('Customers can see it', stayInk),
      'rejected' => ('Not approved. Change it and it is checked again', null),
      'suspended' => ('Paused by TEHCS. Please message us', null),
      _ => ('TEHCS is checking it', Dash.textMid),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(state,
            style: staySmall.copyWith(
                fontWeight: FontWeight.w700, color: color ?? AppTheme.red)),
        if (p.reason.isNotEmpty) Text(p.reason, style: staySmall),
        Wrap(spacing: 4, children: [
          if (p.status != 'suspended') ...[
            TextButton(
                onPressed: () => _edit(me, settings, p),
                child: const Text('Edit')),
            if (p.status == 'approved')
              TextButton(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => StayOwnerCalendar(
                              property: p, service: _service))),
                  child: const Text('Calendar')),
            if (p.status == 'approved')
              TextButton(
                  onPressed: () => stayDo(
                      context, () => _service.setActive(p, !p.active),
                      done: p.active
                          ? 'Hidden from customers'
                          : 'No longer hidden'),
                  child: Text(p.active ? 'Hide' : 'Show again')),
          ],
          TextButton(
              onPressed: () => _delete(p),
              child: const Text('Delete',
                  style: TextStyle(color: AppTheme.red))),
        ]),
      ]),
    );
  }

  Future<void> _delete(StayProperty p) async {
    final sure = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Delete this place?'),
              content: Text(
                  '“${p.title}” and its photos will be gone for good.${p.status == 'approved' ? ' To take it away for a while, hide it instead.' : ''}'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel')),
                TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Delete',
                        style: TextStyle(color: AppTheme.red))),
              ],
            ));
    if (sure == true && mounted) {
      await stayDo(context, () => _service.delete(p), done: 'Deleted');
    }
  }

  Widget _register(StaySettings settings) {
    Widget gap(Widget child) =>
        Padding(padding: const EdgeInsets.only(bottom: 14), child: child);
    return Form(
      key: _form,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Let your property with TEHCS Stays', style: stayTitle(20)),
          const SizedBox(height: 8),
          Text(
              'We check every owner and every place before customers see it. Guests pay TEHCS, and TEHCS pays you after the stay. ${settings.commission}',
              style: stayBody),
          const SizedBox(height: 20),
          gap(TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                  labelText: 'Your name or business name',
                  helperText: 'Guests see this name.'),
              validator: (v) {
                final t = (v ?? '').trim();
                if (t.isEmpty) return 'Please enter a name.';
                if (t.length > 60) return 'Please use a shorter name.';
                // Guests must not mistake an owner for TEHCS itself.
                return RegExp('tehcs|twitch ?empire', caseSensitive: false)
                        .hasMatch(t)
                    ? 'Please choose a name without TEHCS or Twitch Empire.'
                    : null;
              })),
          gap(DropdownButtonFormField<String>(
              initialValue: _kind,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Who are you?'),
              items: [
                for (final k in stayOwnerKinds)
                  DropdownMenuItem(value: k, child: Text(k))
              ],
              onChanged: (v) => _kind = v,
              validator: (v) => v == null ? 'Please choose one.' : null)),
          gap(TextFormField(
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
              })),
          gap(TextFormField(
              controller: _based,
              textCapitalization: TextCapitalization.words,
              maxLength: 100,
              decoration: const InputDecoration(
                  labelText: 'Which city and country?', counterText: ''),
              validator: (v) => (v ?? '').trim().isEmpty
                  ? 'Please enter your city and country.'
                  : null)),
          gap(TextFormField(
              controller: _about,
              minLines: 3,
              maxLines: 6,
              maxLength: 1000,
              decoration: const InputDecoration(
                  labelText: 'What do you want to let?'),
              validator: (v) => (v ?? '').trim().isEmpty
                  ? 'Please tell us about your property.'
                  : null)),
          FormField<bool>(
              validator: (_) => _mayLet ? null : 'Please tick this to go on.',
              builder: (field) => CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _mayLet,
                  activeColor: kStayColor,
                  onChanged: (v) => setState(() => _mayLet = v ?? false),
                  title: Text('I own it, or the owner lets me rent it out',
                      style:
                          GoogleFonts.inter(fontSize: 14.5, color: Dash.text)),
                  subtitle: field.hasError && !_mayLet
                      ? Text(field.errorText!,
                          style: const TextStyle(color: AppTheme.red))
                      : null)),
          const SizedBox(height: 12),
          FilledButton(
              style: stayButton(),
              onPressed: _sending ? null : _send,
              child: Text(_sending ? 'Sending…' : 'Send request')),
        ]),
      ),
    );
  }
}
