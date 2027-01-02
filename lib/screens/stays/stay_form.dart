import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/stay_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/dash_theme.dart';
import '../../widgets/place_field.dart';
import '../fashion/fashion_widgets.dart' show FashionStepper;
import '../map/map_picker_screen.dart';
import 'stay_widgets.dart';

/// Add or edit one place.
class StayForm extends StatefulWidget {
  final StayService service;
  final StayOwner owner;
  final StaySettings settings;
  final StayProperty? property;
  final PickPlace pick;

  /// Opens the camera or the gallery, for at most this many photos.
  final Future<List<Uint8List>> Function(ImageSource source, int room)?
      pickPhotos;
  const StayForm(
      {super.key,
      required this.service,
      required this.owner,
      required this.settings,
      this.property,
      this.pick = MapPickerScreen.open,
      this.pickPhotos});

  @override
  State<StayForm> createState() => _StayFormState();
}

class _StayFormState extends State<StayForm> {
  final _form = GlobalKey<FormState>();
  late final _old = widget.property;
  late final _title = TextEditingController(text: _old?.title);
  late final _description = TextEditingController(text: _old?.description);
  late final _rules = TextEditingController(text: _old?.houseRules);
  late final _area = TextEditingController(text: _old?.area);
  final _detail = TextEditingController();
  late final _prices = {
    'nightly': TextEditingController(text: _number(_old?.nightly)),
    'weekly': TextEditingController(text: _number(_old?.weekly)),
    'monthly': TextEditingController(text: _number(_old?.monthly)),
  };
  late String? _type = stayTypes.contains(_old?.type) ? _old!.type : null;
  late final _lengths = {...(_old?.lengths ?? const ['short'])};
  late final _facilities = {...?_old?.facilities};
  late final _counts = {
    'Guests': _old?.guests ?? 2,
    'Bedrooms': _old?.bedrooms ?? 1,
    'Beds': _old?.beds ?? 1,
    'Bathrooms': _old?.bathrooms ?? 1,
    'Fewest nights': _old?.minNights ?? 1,
  };
  late String _checkIn = _hour(_old?.checkIn, '14:00');
  late String _checkOut = _hour(_old?.checkOut, '11:00');
  late final _kept = [...?_old?.images];
  final _removed = <String>[];
  final _new = <Uint8List>[];

  List<StayCity>? _cities;
  StayCity? _city;
  StayAddress? _oldAt;
  PickedPlace? _place;
  bool _saving = false;
  String? _error, _loadError;

  static final _hours = [
    for (var h = 0; h < 24; h++) '${'$h'.padLeft(2, '0')}:00'
  ];
  static String _hour(String? v, String or) => _hours.contains(v) ? v! : or;

  static String _number(double? n) => n == null
      ? ''
      : n == n.roundToDouble()
          ? '${n.round()}'
          : '$n';

  /// Accepts "1,200.50" as well as "1200.50".
  static double? _parse(String s) =>
      double.tryParse(s.replaceAll(',', '').trim());

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loadError != null) setState(() => _loadError = null);
    try {
      final cities = await widget.service.cities();
      final at = _old == null ? null : await widget.service.address(_old!.id);
      if (!mounted) return;
      setState(() {
        _city = cities.where((c) => c.id == _old?.cityId).firstOrNull;
        _oldAt = at;
        _place = at?.place;
        _detail.text = at?.detail ?? '';
        _cities = cities;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loadError = e is StayException
            ? e.message
            : 'This page could not be loaded. Please try again.');
      }
    }
  }

  @override
  void dispose() {
    for (final c in [
      _title, _description, _rules, _area, _detail, ..._prices.values //
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  static Future<List<Uint8List>> _fromPhone(ImageSource source, int room) async {
    final picker = ImagePicker();
    final files = source == ImageSource.camera || room == 1
        ? [
            await picker.pickImage(
                source: source, imageQuality: 80, maxWidth: 1600)
          ]
        : await picker.pickMultiImage(
            imageQuality: 80, maxWidth: 1600, limit: room);
    return [
      for (final f in files.take(room))
        if (f != null) await f.readAsBytes()
    ];
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final photos = await (widget.pickPhotos ?? _fromPhone)(
          source, stayMaxPhotos - _kept.length - _new.length);
      if (mounted) setState(() => _new.addAll(photos));
    } catch (_) {
      if (mounted) setState(() => _error = 'The photo could not be opened.');
    }
  }

  /// Which prices the chosen lengths of stay need.
  Set<String> get _needed =>
      {for (final l in _lengths) stayLengths[l]?.price ?? ''};

  Future<void> _save() async {
    if (_saving) return;
    final problem = !_form.currentState!.validate()
        ? 'Please check the boxes marked in red.'
        : _kept.isEmpty && _new.isEmpty
            ? 'Please add at least one photo.'
            : _lengths.isEmpty
                ? 'Please choose at least one length of stay.'
                : null;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    double? price(String k) =>
        _needed.contains(k) ? _parse(_prices[k]!.text) : null;
    final city = _city!;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final checked = await widget.service.save(
          StayProperty(
            title: _title.text.trim(),
            type: _type!,
            description: _description.text.trim(),
            houseRules: _rules.text.trim(),
            cityId: city.id,
            city: city.name,
            region: city.region,
            country: city.country,
            currency: city.currency,
            area: _area.text.trim(),
            lengths: [
              for (final l in stayLengths.keys)
                if (_lengths.contains(l)) l
            ],
            facilities: [
              for (final f in stayFacilities)
                if (_facilities.contains(f)) f
            ],
            images: _kept,
            nightly: price('nightly'),
            weekly: price('weekly'),
            monthly: price('monthly'),
            minNights: _counts['Fewest nights']!,
            guests: _counts['Guests']!,
            bedrooms: _counts['Bedrooms']!,
            beds: _counts['Beds']!,
            bathrooms: _counts['Bathrooms']!,
            checkIn: _checkIn,
            checkOut: _checkOut,
          ),
          widget.owner,
          (detail: _detail.text.trim(), place: _place!),
          old: _old,
          oldAt: _oldAt,
          newPhotos: _new,
          removed: _removed);
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(
          content: Text(checked
              ? 'Saved. TEHCS checks it before customers see it.'
              : 'Saved')));
      Navigator.pop(context, true);
      return;
    } on StayException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'The place could not be saved. Please try again.';
    }
    if (mounted) setState(() => _saving = false);
  }

  Widget _gap(Widget child) =>
      Padding(padding: const EdgeInsets.only(bottom: 14), child: child);

  Widget _heading(String t, [String? hint]) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t, style: stayTitle()),
          if (hint != null) Text(hint, style: staySmall),
        ]),
      );

  Widget _words(TextEditingController c, String label, int max,
          {int lines = 1, bool required = false, String? hint}) =>
      _gap(TextFormField(
          controller: c,
          minLines: lines,
          maxLines: lines == 1 ? 1 : 10,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: label, helperText: hint),
          validator: (v) {
            final t = (v ?? '').trim();
            if (required && t.isEmpty) return 'Please fill this in.';
            return t.length > max ? 'This is too long.' : null;
          }));

  Widget _price(String k, String label) => _gap(TextFormField(
      key: ValueKey(k),
      controller: _prices[k],
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
          labelText: label,
          prefixText: _city == null
              ? null
              : stayMoney(0, _city!.currency).replaceAll('0', '')),
      validator: (v) {
        final n = _parse(v ?? '');
        return n == null || !n.isFinite || n <= 0 || n > 10000000
            ? 'Please enter the price.'
            : null;
      }));

  Widget _time(String label, String value, ValueChanged<String> set) =>
      DropdownButtonFormField<String>(
          initialValue: value,
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: [
            for (final h in _hours) DropdownMenuItem(value: h, child: Text(h))
          ],
          onChanged: (v) => set(v!));

  Widget _thumb(Widget image, VoidCallback remove) => Stack(children: [
        ClipRRect(borderRadius: BorderRadius.circular(12), child: image),
        Positioned(
          right: 2,
          top: 2,
          child: IconButton.filled(
              tooltip: 'Remove photo',
              style: IconButton.styleFrom(
                  backgroundColor: Colors.black.withValues(alpha: .7),
                  foregroundColor: Colors.white),
              visualDensity: VisualDensity.compact,
              iconSize: 16,
              onPressed: _saving ? null : () => setState(remove),
              icon: const Icon(Icons.close_rounded)),
        ),
      ]);

  List<Widget> _photos() {
    final full = _kept.length + _new.length >= stayMaxPhotos;
    return [
      _heading('Photos',
          'Up to $stayMaxPhotos of your own photos. The first one shows in the list.'),
      if (_kept.isNotEmpty || _new.isNotEmpty)
        _gap(Wrap(spacing: 10, runSpacing: 10, children: [
          for (final u in _kept)
            _thumb(
                FashionPhoto(u,
                    icon: Icons.home_work_outlined, width: 120, height: 90),
                () {
              _kept.remove(u);
              _removed.add(u);
            }),
          for (final b in _new)
            _thumb(Image.memory(b, width: 120, height: 90, fit: BoxFit.cover),
                () => _new.remove(b)),
        ])),
      if (!full)
        _gap(Wrap(spacing: 8, children: [
          TextButton.icon(
              onPressed: _saving ? null : () => _pick(ImageSource.gallery),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Choose photos')),
          TextButton.icon(
              onPressed: _saving ? null : () => _pick(ImageSource.camera),
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Take photo')),
        ])),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final cities = _cities;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: Dash.bg,
        appBar: stayBar(_old == null ? 'Add a place' : 'Edit your place'),
        body: _loadError != null
            ? FashionMessage(Icons.cloud_off_rounded, _loadError!,
                action: 'Try again', onAction: _load)
            : cities == null
                ? Center(child: CircularProgressIndicator(color: stayInk))
                : Form(
                    key: _form,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: _fields(cities)),
                    ),
                  ),
      ),
    );
  }

  List<Widget> _fields(List<StayCity> cities) => [
        if (_old?.status == 'approved')
          _gap(Text(
              'You can change prices at any time. If you change the words, photos, rooms or address, TEHCS checks the place again before customers see it.',
              style: stayBody)),
        ..._photos(),
        _words(_title, 'Name of the place', 100,
            required: true, hint: 'For example: Bright 2-bedroom flat'),
        _gap(DropdownButtonFormField<String>(
            initialValue: _type,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'What is it?'),
            items: [
              for (final t in stayTypes)
                DropdownMenuItem(value: t, child: Text(t))
            ],
            onChanged: (v) => _type = v,
            validator: (v) => v == null ? 'Please choose one.' : null)),
        _words(_description, 'Describe it', 3000, lines: 4, required: true),
        _heading('Where is it?'),
        _gap(DropdownButtonFormField<StayCity>(
            initialValue: _city,
            isExpanded: true,
            decoration: const InputDecoration(
                labelText: 'City',
                helperText: 'Is your city missing? Please message TEHCS.'),
            items: [
              for (final c in cities)
                DropdownMenuItem(
                    value: c, child: Text('${c.name}, ${c.country}'))
            ],
            onChanged: (v) => setState(() => _city = v),
            validator: (v) => v == null ? 'Please choose the city.' : null)),
        _words(_area, 'Neighbourhood', 80,
            required: true, hint: 'Customers see this. For example: East Legon'),
        _gap(PlaceField(
            title: 'Where is the property?',
            missing: 'Please pin the property on the map.',
            detail: _detail,
            value: _place,
            pick: widget.pick,
            onChanged: (p) => setState(() => _place = p))),
        _gap(Text(
            'Only TEHCS sees the exact address. Guests get it once their stay is confirmed.',
            style: staySmall)),
        _heading('Rooms and guests'),
        for (final k in _counts.keys)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(children: [
              Expanded(
                  child: Text(k,
                      style:
                          GoogleFonts.inter(fontSize: 15, color: Dash.text))),
              FashionStepper(
                  name: k.toLowerCase(),
                  quantity: _counts[k]!,
                  min: k == 'Bedrooms' ? 0 : 1,
                  max: 50,
                  onChanged: (n) => setState(() => _counts[k] = n)),
            ]),
          ),
        _heading('Length of stay and prices',
            'Choose every kind of stay you accept.'),
        for (final e in stayLengths.entries)
          if (e.key != 'monthly' ||
              widget.settings.monthly ||
              _lengths.contains('monthly'))
            CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: kStayColor,
                value: _lengths.contains(e.key),
                onChanged: (v) => setState(() =>
                    v! ? _lengths.add(e.key) : _lengths.remove(e.key)),
                title: Text(e.value.name,
                    style: GoogleFonts.inter(fontSize: 15, color: Dash.text)),
                subtitle: Text(e.value.hint, style: staySmall)),
        const SizedBox(height: 10),
        if (_needed.contains('nightly')) _price('nightly', 'Price a night'),
        if (_needed.contains('weekly')) _price('weekly', 'Price a week'),
        if (_needed.contains('monthly')) _price('monthly', 'Price a month'),
        _heading('What it has'),
        Wrap(spacing: 8, runSpacing: 2, children: [
          for (final f in stayFacilities)
            FilterChip(
                label: Text(f),
                selected: _facilities.contains(f),
                onSelected: (v) => setState(
                    () => v ? _facilities.add(f) : _facilities.remove(f))),
        ]),
        _heading('Arriving and leaving'),
        _gap(Row(children: [
          Expanded(
              child: _time('Check in from', _checkIn, (v) => _checkIn = v)),
          const SizedBox(width: 12),
          Expanded(
              child: _time('Check out by', _checkOut, (v) => _checkOut = v)),
        ])),
        _words(_rules, 'House rules (optional)', 1500,
            lines: 2, hint: 'For example: no smoking, no parties'),
        _gap(Text('If a guest cancels: ${widget.settings.cancellation}',
            style: staySmall)),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(
              liveRegion: true,
              child: Text(_error!,
                  style: GoogleFonts.inter(
                      fontWeight: FontWeight.w600, color: AppTheme.red)),
            ),
          ),
        FilledButton(
            style: stayButton(),
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save')),
      ];
}
