import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/region_service.dart';
import '../../services/stay_booking.dart';
import '../../services/stay_service.dart';
import '../../theme/dash_theme.dart';
import '../fashion/fashion_widgets.dart' show FashionStepper;
import 'my_stays_screen.dart';
import 'stay_calendar.dart';
import 'stay_owner_screen.dart';
import 'stay_screen.dart';
import 'stay_widgets.dart';

void openStays(BuildContext context, {bool preview = false}) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => StaysHomeScreen(preview: preview)));

void openMyStays(BuildContext context, StaySettings settings) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => MyStaysScreen(settings: settings)));

void openStayOwner(BuildContext context) => Navigator.push(context,
    MaterialPageRoute(builder: (_) => const StayOwnerScreen()));

/// Places to stay, by city.
class StaysHomeScreen extends StatefulWidget {
  final StayService? service;

  /// Lets the admin look before customers can.
  final bool preview;
  const StaysHomeScreen({super.key, this.service, this.preview = false});

  @override
  State<StaysHomeScreen> createState() => _StaysHomeScreenState();
}

class _StaysHomeScreenState extends State<StaysHomeScreen> {
  late final _service = widget.service ?? StayService.instance;
  late final _settings = _service.settings();
  List<StayCity>? _cities;

  /// A city's id, or "country:" and a name for the whole country.
  String? _where;
  List<StayProperty>? _found;
  String? _error;
  int _guests = 2;
  String? _length;
  StayDates? _dates;

  /// The nights that are gone, by place. Only looked up once dates are chosen.
  Map<String, Set<String>>? _taken;
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final mine = ++_asked;
    setState(() {
      _error = null;
      _found = null;
    });
    try {
      final cities = _cities ?? await _service.cities();
      if (!mounted || mine != _asked) return;
      final here = RegionService.current.name;
      _cities = cities;
      _where ??= cities.isEmpty
          ? null
          : 'country:${cities.any((c) => c.country == here) ? here : cities.first.country}';
      final where = _where;
      final found = where == null
          ? <StayProperty>[]
          : where.startsWith('country:')
              ? await _service.find(country: where.substring(8))
              : await _service.find(cityId: where);
      // A city the admin closed takes its places with it.
      final open = {for (final c in cities) c.id};
      final list = [...found.where((p) => open.contains(p.cityId))];
      final taken = _dates == null
          ? null
          : await _service.taken([for (final p in list) p.id]);
      if (mounted && mine == _asked) {
        setState(() {
          _found = list;
          _taken = taken;
        });
      }
    } catch (e) {
      if (mounted && mine == _asked) {
        setState(() => _error = e is StayException
            ? e.message
            : 'The places could not be loaded. Please try again.');
      }
    }
  }

  List<DropdownMenuItem<String>> get _places {
    final items = <DropdownMenuItem<String>>[];
    String? country;
    for (final c in _cities!) {
      if (c.country != country) {
        country = c.country;
        items.add(DropdownMenuItem(
            value: 'country:$country', child: Text('Anywhere in $country')));
      }
      items.add(DropdownMenuItem(
          value: c.id,
          child: Text('${c.name}, ${c.country}',
              overflow: TextOverflow.ellipsis)));
    }
    return items;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Dash.page,
        appBar: stayBar('TEHCS Stays'),
        body: StreamBuilder(
          stream: _settings,
          builder: (context, s) {
            final settings = s.data;
            if (settings == null) {
              return Center(child: CircularProgressIndicator(color: stayInk));
            }
            if (!settings.open && !widget.preview) {
              return const FashionMessage(Icons.home_work_outlined,
                  'TEHCS Stays is not open yet. Please look again soon.');
            }
            return RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                  padding: const EdgeInsets.only(bottom: 32),
                  children: [
                    if (!settings.open)
                      Container(
                        color: const Color(0xFFFFF3D6),
                        padding: const EdgeInsets.all(12),
                        child: Text(
                            'Only you can see this page. Switch TEHCS Stays on at tehcs.com/manage when you are ready.',
                            style: GoogleFonts.inter(
                                fontSize: 13.5,
                                height: 1.4,
                                color: const Color(0xFF4A3500))),
                      ),
                    _hero(),
                    _search(settings),
                    ..._results(settings),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                              foregroundColor: stayInk,
                              padding: const EdgeInsets.all(14)),
                          onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => MyStaysScreen(
                                      service: _service,
                                      settings: settings))),
                          icon: const Icon(Icons.luggage_outlined),
                          label: const Text('My stays')),
                    ),
                    if (settings.ownersOpen) _let(),
                  ]),
            );
          },
        ),
      );

  Widget _hero() => Container(
        color: kStayColor,
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 54),
        child: Text('Find your next comfortable stay.',
            style: GoogleFonts.poppins(
                fontSize: 25,
                height: 1.25,
                fontWeight: FontWeight.w700,
                color: Colors.white)),
      );

  Widget _search(StaySettings settings) => Transform.translate(
        offset: const Offset(0, -34),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: Dash.card,
              border: Border.all(color: Dash.border),
              borderRadius: BorderRadius.circular(16)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_cities?.isNotEmpty ?? false)
              DropdownButtonFormField<String>(
                initialValue: _where,
                isExpanded: true,
                decoration: const InputDecoration(
                    labelText: 'Where to?',
                    prefixIcon: Icon(Icons.location_on_outlined)),
                items: _places,
                onChanged: (v) {
                  _where = v;
                  _load();
                },
              ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                        foregroundColor: stayInk,
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.all(14)),
                    onPressed: () async {
                      final d = await pickStayDates(context, _dates);
                      if (d == null || !mounted) return;
                      _dates = d;
                      _load();
                    },
                    icon: const Icon(Icons.calendar_month_outlined),
                    label: Text(_dates == null ? 'Any dates' : '$_dates')),
              ),
              if (_dates != null)
                IconButton(
                    tooltip: 'Any dates',
                    onPressed: () {
                      _dates = null;
                      _load();
                    },
                    icon: const Icon(Icons.close_rounded)),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                  child: Text('Guests', style: stayTitle(15))),
              FashionStepper(
                  name: 'guest',
                  quantity: _guests,
                  min: 1,
                  max: 30,
                  onChanged: (n) => setState(() => _guests = n)),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              for (final (id, name) in [
                (null, 'Any length'),
                for (final e in stayLengths.entries)
                  if (e.key != 'monthly' || settings.monthly)
                    (e.key, e.value.name)
              ])
                ChoiceChip(
                    label: Text(name),
                    selected: _length == id,
                    onSelected: (_) => setState(() => _length = id)),
            ]),
          ]),
        ),
      );

  List<Widget> _results(StaySettings settings) {
    if (_error != null) {
      return [
        FashionMessage(Icons.cloud_off_rounded, _error!,
            action: 'Try again', onAction: _load)
      ];
    }
    if (_found == null) {
      return [
        Padding(
            padding: const EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator(color: stayInk)))
      ];
    }
    final list = [
      for (final p in _found!)
        if (p.guests >= _guests &&
            (_length == null
                ? p.offered(settings).isNotEmpty
                : p.offered(settings).contains(_length)) &&
            (_dates == null ||
                (_dates!.free(_taken?[p.id] ?? const {}) &&
                    stayTotal(p, settings, _dates!.nights) != null)))
          p
    ];
    if (list.isEmpty) {
      return [
        FashionMessage(
            Icons.search_off_rounded,
            _found!.isEmpty
                ? 'There are no places here yet. Try another city.'
                : 'No place here fits. Try other dates, fewer guests or another length of stay.')
      ];
    }
    return [
      for (final p in list)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: StayCard(
              property: p,
              settings: settings,
              total: _dates == null
                  ? null
                  : (
                      nights: _dates!.nights,
                      price: stayTotal(p, settings, _dates!.nights)!
                    ),
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) =>
                          StayScreen(
                              property: p,
                              settings: settings,
                              service: _service,
                              dates: _dates,
                              guests: _guests)))),
        )
    ];
  }

  Widget _let() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
                foregroundColor: stayInk, padding: const EdgeInsets.all(14)),
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => StayOwnerScreen(service: _service))),
            icon: const Icon(Icons.add_home_outlined),
            label: const Text('List your own property')),
      );
}
