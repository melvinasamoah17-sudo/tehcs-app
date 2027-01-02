import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/market_service.dart';
import '../../services/push_service.dart';
import '../../theme/dash_theme.dart';
import '../../widgets/place_field.dart';
import '../map/map_picker_screen.dart';
import 'market_orders_screen.dart';
import 'market_widgets.dart';

/// The basket, where and when it goes, and what it costs in all.
class MarketBasketScreen extends StatefulWidget {
  final MarketService service;
  final MarketBasket basket;
  final PickPlace pick;
  final Future<void> Function() askForAlerts;
  const MarketBasketScreen(
      {super.key,
      required this.service,
      required this.basket,
      this.pick = MapPickerScreen.open,
      this.askForAlerts = PushService.init});

  @override
  State<MarketBasketScreen> createState() => _MarketBasketScreenState();
}

class _MarketBasketScreenState extends State<MarketBasketScreen> {
  late final _settings = widget.service.settings();
  late final _products = widget.service.products();
  late final _areas = widget.service.areas();
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _detail = TextEditingController();
  final _note = TextEditingController();
  PickedPlace? _place;
  String? _area, _slot, _payment, _message;
  DateTime? _day;
  bool _express = false, _ask = true, _sending = false;

  @override
  void initState() {
    super.initState();
    widget.service.profile().then((p) {
      if (!mounted) return;
      if (_name.text.isEmpty) _name.text = p.name;
      if (_phone.text.isEmpty) _phone.text = p.phone;
    });
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _detail, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_sending,
        child: Scaffold(
          backgroundColor: Dash.plain,
          appBar: marketBar('Your basket'),
          body: StreamBuilder(
              stream: _settings,
              builder: (_, s) => StreamBuilder(
                  stream: _products,
                  builder: (_, p) => StreamBuilder(
                      stream: _areas,
                      builder: (_, a) {
                        if (p.hasError || a.hasError) {
                          return const FashionMessage(Icons.cloud_off_rounded,
                              'The basket could not be loaded. Check your internet and open this page again.');
                        }
                        if (s.data == null || p.data == null || a.data == null) {
                          return Center(
                              child:
                                  CircularProgressIndicator(color: marketInk));
                        }
                        return ListenableBuilder(
                            listenable: widget.basket,
                            builder: (_, __) =>
                                _page(s.data!, p.data!, a.data!));
                      }))),
        ),
      );

  Widget _heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 10),
      child: Text(text, style: stayTitle(17)));

  Widget _error(FormFieldState<Object?> f) => f.hasError
      ? Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(f.errorText!,
              style: GoogleFonts.inter(fontSize: 13, color: Dash.red)))
      : const SizedBox.shrink();

  /// Chips of which one has to be chosen.
  Widget _choose(String missing, List<String> options, String? value,
          ValueChanged<String> onChanged) =>
      FormField<String>(
        validator: (_) => options.contains(value) ? null : missing,
        builder: (f) =>
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, children: [
            for (final o in options)
              ChoiceChip(
                  label: Text(o),
                  selected: value == o,
                  onSelected: (_) {
                    onChanged(o);
                    f.didChange(o);
                  }),
          ]),
          _error(f),
        ]),
      );

  Widget _text(TextEditingController c, String label,
          {String? hint, int lines = 1, int max = 100, String? missing}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
            controller: c,
            minLines: 1,
            maxLines: lines,
            keyboardType: c == _phone ? TextInputType.phone : null,
            decoration: InputDecoration(labelText: label, hintText: hint),
            validator: (v) {
              final t = (v ?? '').trim();
              if (t.isEmpty) return missing;
              return t.length > max ? 'Please make this shorter.' : null;
            }),
      );

  Future<void> _pickDay(MarketSettings s) async {
    final today = marketToday(widget.service.now());
    bool ok(DateTime d) =>
        s.kindOf(DateTime.utc(d.year, d.month, d.day), widget.service.now()) !=
        null;
    DateTime local(DateTime d) => DateTime(d.year, d.month, d.day);
    final days = [
      for (var i = 1; i <= s.prebookDays; i++) today.add(Duration(days: i))
    ].where(ok).toList();
    if (days.isEmpty) return;
    final start = _day != null && ok(_day!) ? _day! : days.first;
    final d = await showDatePicker(
        context: context,
        initialDate: local(start),
        firstDate: local(days.first),
        lastDate: local(days.last),
        selectableDayPredicate: ok,
        helpText: 'Which day should we bring it?');
    if (d != null && mounted) {
      setState(() => _day = DateTime.utc(d.year, d.month, d.day));
    }
  }

  Future<void> _send(List<MarketLine> lines, MarketArea? area, bool express,
      double total) async {
    if (_sending) return;
    if (!_form.currentState!.validate()) {
      setState(() => _message = 'Please check the parts marked in red.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _message = null;
    });
    try {
      await widget.service.order(
          lines,
          MarketCheckout(
              name: _name.text.trim(),
              phone: _phone.text.trim(),
              place: _place!,
              detail: _detail.text.trim(),
              area: area!,
              day: express ? marketToday(widget.service.now()) : _day!,
              slot: express ? '' : _slot!,
              express: express,
              payment: _payment!,
              note: _note.text.trim(),
              ask: _ask),
          total);
      widget.basket.clear();
      // Now there is something to be told about.
      try {
        await widget.askForAlerts();
      } catch (_) {} // the order itself is safe
      if (!mounted) return;
      Navigator.pushReplacement(
          context,
          MaterialPageRoute(
              builder: (_) => MarketOrdersScreen(
                  service: widget.service, justSent: true)));
      return;
    } on MarketException catch (e) {
      _message = e.message;
    } catch (_) {
      _message = 'Your order could not be sent. Please try again.';
    }
    if (mounted) setState(() => _sending = false);
  }

  Widget _page(
      MarketSettings s, List<MarketProduct> products, List<MarketArea> areas) {
    final lines = widget.basket.lines(products);
    if (lines.isEmpty) {
      return const FashionMessage(
          Icons.shopping_basket_outlined, 'Your basket is empty.');
    }
    final gone = lines.any((l) => !l.product.available);
    final area = areas.where((a) => a.id == _area).firstOrNull;
    final now = widget.service.now();
    final canExpress = s.expressNow(now);
    final express = _express && canExpress;
    final sum = marketItems(lines), fee = s.shoppingFee(sum);
    final extra = express ? s.expressFee : 0.0;
    final total =
        ((sum + fee + (area?.fee ?? 0) + extra) * 100).roundToDouble() / 100;
    final kind = _day == null ? null : s.kindOf(_day!, now);

    return Form(
      key: _form,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final l in lines) _line(l),
          _heading('Where should we bring it?'),
          DropdownButtonFormField<String>(
              initialValue: area?.id,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Area'),
              items: [
                for (final a in areas)
                  DropdownMenuItem(
                      value: a.id,
                      child: Text('${a.name}, ${marketMoney(a.fee)}',
                          overflow: TextOverflow.ellipsis))
              ],
              onChanged: (v) => setState(() => _area = v),
              validator: (v) => v == null ? 'Please choose your area.' : null),
          const SizedBox(height: 4),
          Text('Your area is not here? We do not deliver there yet.',
              style: staySmall),
          const SizedBox(height: 12),
          PlaceField(
              title: 'Where should we bring it?',
              missing: 'Please pin the place on the map.',
              detail: _detail,
              value: _place,
              pick: widget.pick,
              onChanged: (p) => setState(() => _place = p)),
          const SizedBox(height: 12),
          _text(_name, 'Name of who receives it',
              missing: 'Please enter a name.'),
          _text(_phone, 'Their phone number',
              hint: '024 123 4567',
              max: 30,
              missing: 'Please enter a phone number.'),
          _heading('When?'),
          if (canExpress)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Wrap(spacing: 8, children: [
                ChoiceChip(
                    label: const Text('Choose a day'),
                    selected: !express,
                    onSelected: (_) => setState(() => _express = false)),
                ChoiceChip(
                    label: Text('Express today, + ${marketMoney(s.expressFee)}'),
                    selected: express,
                    onSelected: (_) => setState(() => _express = true)),
              ]),
            ),
          if (express)
            Text(
                'We bring it about ${s.expressHours} hours after you have paid.',
                style: stayBody)
          else ...[
            FormField<DateTime>(
              validator: (_) => kind == null ? 'Please choose a day.' : null,
              builder: (f) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                            foregroundColor: marketInk,
                            minimumSize: const Size(48, 48)),
                        onPressed: () => _pickDay(s),
                        icon: const Icon(Icons.calendar_month_outlined),
                        label: Text(kind == null
                            ? 'Choose the day'
                            : '${marketDay(_day!)}${kind == 'prebooked' ? ' (pre-booked)' : ''}')),
                    _error(f),
                  ]),
            ),
            const SizedBox(height: 10),
            if (s.slots.isEmpty)
              Text('There are no delivery times yet. Please look again soon.',
                  style: stayBody)
            else
              _choose('Please choose a time.', s.slots, _slot,
                  (v) => setState(() => _slot = v)),
          ],
          _heading('If something is missing or costs more'),
          Wrap(spacing: 8, children: [
            ChoiceChip(
                label: const Text('Ask me first'),
                selected: _ask,
                onSelected: (_) => setState(() => _ask = true)),
            ChoiceChip(
                label: const Text('Leave it out'),
                selected: !_ask,
                onSelected: (_) => setState(() => _ask = false)),
          ]),
          const SizedBox(height: 4),
          Text(
              _ask
                  ? 'We never buy something else or pay more without your yes. If you don’t answer in time, we leave the item out and give that money back.'
                  : 'We leave the item out and give that money back.',
              style: staySmall),
          const SizedBox(height: 12),
          _text(_note, 'Note (optional)',
              hint: 'For example: ripe plantain, please', lines: 4, max: 1000),
          _heading('How would you like to pay?'),
          _choose('Please choose how to pay.', marketPayments, _payment,
              (v) => setState(() => _payment = v)),
          _heading('What it costs'),
          MarketSum('Items (estimate)', sum),
          MarketSum('Shopping fee', fee),
          if (area != null) MarketSum('Delivery to ${area.name}', area.fee),
          if (express) MarketSum('Express', extra),
          MarketSum(area == null ? 'Total without delivery' : 'Total', total,
              strong: true),
          const SizedBox(height: 8),
          Text(
              'You pay after TEHCS confirms your order, and we shop once the money is here. Did it cost less? You get the difference back. Would it cost more? We ask you first.',
              style: staySmall),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Semantics(
                  liveRegion: true,
                  child: Text(_message!,
                      style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Dash.red))),
            ),
          const SizedBox(height: 18),
          FilledButton(
              style: marketButton(),
              onPressed: gone || _sending || lines.length > marketMaxItems
                  ? null
                  : () => _send(lines, area, express, total),
              child: Text(_sending ? 'Sending your order…' : 'Send order')),
        ]),
      ),
    );
  }

  Widget _line(MarketLine l) {
    final p = l.product;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.name, style: stayTitle(15)),
            Text('${marketMoney(p.price)} for ${p.unit}', style: staySmall),
            Text(
                p.available
                    ? marketMoney(p.price * l.qty)
                    : 'Not at the market now. Please remove it.',
                style: staySmall.copyWith(
                    fontWeight: FontWeight.w600,
                    color: p.available ? Dash.text : Dash.red)),
          ]),
        ),
        const SizedBox(width: 8),
        FashionStepper(
            name: p.name,
            quantity: l.qty,
            max: marketMaxOfOne,
            onChanged: (q) => widget.basket.set(p.id, q)),
      ]),
    );
  }
}
