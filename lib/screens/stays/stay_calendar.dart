import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/stay_booking.dart';
import '../../services/stay_service.dart';
import '../../theme/dash_theme.dart';
import 'stay_widgets.dart';

/// How one day looks in [StayCalendar].
enum StayDayLook { free, chosen, between, taken, closed }

/// One month at a time, with arrows. What a day means is up to [look].
class StayCalendar extends StatefulWidget {
  final StayDayLook Function(DateTime day) look;
  final ValueChanged<DateTime> onDay;
  final DateTime? start;
  const StayCalendar(
      {super.key, required this.look, required this.onDay, this.start});

  @override
  State<StayCalendar> createState() => _StayCalendarState();
}

class _StayCalendarState extends State<StayCalendar> {
  late final _today = stayToday();
  late DateTime _month = DateTime.utc(
      (widget.start ?? _today).year, (widget.start ?? _today).month);

  void _move(int by) =>
      setState(() => _month = DateTime.utc(_month.year, _month.month + by));

  @override
  Widget build(BuildContext context) {
    final days = DateTime.utc(_month.year, _month.month + 1, 0).day;
    final before = _month.weekday - 1;
    final ahead =
        (_month.year - _today.year) * 12 + _month.month - _today.month;
    final small = GoogleFonts.inter(
        fontSize: 12, fontWeight: FontWeight.w600, color: Dash.textMid);
    return Column(children: [
      Row(children: [
        IconButton(
            tooltip: 'Month before',
            onPressed: ahead <= 0 ? null : () => _move(-1),
            icon: const Icon(Icons.chevron_left_rounded)),
        Expanded(
            child: Text('${stayMonths[_month.month - 1]} ${_month.year}',
                textAlign: TextAlign.center, style: stayTitle(15.5))),
        IconButton(
            tooltip: 'Next month',
            onPressed: ahead >= 12 ? null : () => _move(1),
            icon: const Icon(Icons.chevron_right_rounded)),
      ]),
      ExcludeSemantics(
        child: Row(children: [
          for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
            Expanded(
                child: Text(d, textAlign: TextAlign.center, style: small)),
        ]),
      ),
      const SizedBox(height: 4),
      for (var row = 0; row * 7 < before + days; row++)
        Row(children: [
          for (var col = 0; col < 7; col++)
            Expanded(child: _day(row * 7 + col - before + 1, days)),
        ]),
    ]);
  }

  Widget _day(int n, int days) {
    if (n < 1 || n > days) return const SizedBox(height: 46);
    final day = DateTime.utc(_month.year, _month.month, n);
    final past = day.isBefore(_today);
    final look = past ? StayDayLook.taken : widget.look(day);
    final off = look == StayDayLook.taken;
    final (Color? back, Color ink) = switch (look) {
      StayDayLook.chosen => (kStayColor, Colors.white),
      StayDayLook.between => (kStayColor.withValues(alpha: .22), Dash.text),
      StayDayLook.closed => (const Color(0xFFB45309), Colors.white),
      StayDayLook.taken => (null, Dash.textMute),
      StayDayLook.free => (null, Dash.text),
    };
    return Semantics(
      button: !past,
      selected: look == StayDayLook.chosen || look == StayDayLook.between,
      label:
          '${stayDate(day)}${past ? ', over' : off ? ', taken' : look == StayDayLook.closed ? ', closed' : ''}',
      excludeSemantics: true,
      // Tapping a taken day still counts: a guest may leave on that day.
      onTap: past ? null : () => widget.onDay(day),
      child: InkWell(
        key: ValueKey(stayIso(day)),
        borderRadius: BorderRadius.circular(10),
        onTap: past ? null : () => widget.onDay(day),
        child: Container(
          height: 42,
          margin: const EdgeInsets.all(2),
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: back, borderRadius: BorderRadius.circular(10)),
          child: Text('$n',
              textScaler: MediaQuery.textScalerOf(context)
                  .clamp(maxScaleFactor: 1.3),
              style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: ink,
                  decoration: off ? TextDecoration.lineThrough : null)),
        ),
      ),
    );
  }
}

/// Choose the day you arrive, then the day you leave.
class StayDatesPicker extends StatefulWidget {
  final Set<String> taken;
  final StayDates? initial;

  /// Null while only the first day is chosen.
  final ValueChanged<StayDates?> onChanged;
  const StayDatesPicker(
      {super.key,
      this.taken = const {},
      this.initial,
      required this.onChanged});

  @override
  State<StayDatesPicker> createState() => _StayDatesPickerState();
}

class _StayDatesPickerState extends State<StayDatesPicker> {
  late DateTime? _from = widget.initial?.from;
  late DateTime? _to = widget.initial?.to;
  String? _problem;

  bool _free(DateTime d) => !widget.taken.contains(stayIso(d));

  void _tap(DateTime day) {
    final from = _from;
    setState(() {
      _problem = null;
      if (from != null && _to == null && day.isAfter(from)) {
        final dates = StayDates(from, day);
        if (dates.nights > stayMaxNights) {
          _problem = 'Please choose at most $stayMaxNights nights.';
        } else if (dates.free(widget.taken)) {
          _to = day;
        } else {
          _problem = 'Some nights in between are taken. Choose other days.';
        }
      } else if (_free(day)) {
        _from = day;
        _to = null;
      } else {
        _problem = 'That night is taken. Choose another day to arrive.';
      }
    });
    widget.onChanged(
        _from != null && _to != null ? StayDates(_from!, _to!) : null);
  }

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          liveRegion: true,
          child: Text(
              _problem ??
                  (_from == null
                      ? 'Tap the day you arrive.'
                      : _to == null
                          ? 'You arrive ${stayDate(_from!)}. Now tap the day you leave.'
                          : '${StayDates(_from!, _to!)}'),
              style: stayBody.copyWith(
                  fontWeight: FontWeight.w600,
                  color: _problem != null ? Colors.red.shade400 : Dash.text)),
        ),
        StayCalendar(
          start: widget.initial?.from,
          onDay: _tap,
          look: (d) => d == _from || d == _to
              ? StayDayLook.chosen
              : _from != null &&
                      _to != null &&
                      d.isAfter(_from!) &&
                      d.isBefore(_to!)
                  ? StayDayLook.between
                  : _free(d)
                      ? StayDayLook.free
                      : StayDayLook.taken,
        ),
      ]);
}

/// The dates in a sheet. Returns null when it is closed without choosing.
Future<StayDates?> pickStayDates(BuildContext context, StayDates? initial) =>
    showModalBottomSheet<StayDates>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Dash.card,
      builder: (ctx) {
        StayDates? dates = initial;
        return StatefulBuilder(
          builder: (ctx, set) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    StayDatesPicker(
                        initial: initial,
                        onChanged: (d) => set(() => dates = d)),
                    const SizedBox(height: 10),
                    FilledButton(
                        style: stayButton(),
                        onPressed: dates == null
                            ? null
                            : () => Navigator.pop(ctx, dates),
                        child: Text(dates == null
                            ? 'Choose both days'
                            : 'Use these dates')),
                  ]),
            ),
          ),
        );
      },
    );

/// The owner closes the nights they need themselves.
class StayOwnerCalendar extends StatefulWidget {
  final StayProperty property;
  final StayService service;
  const StayOwnerCalendar(
      {super.key, required this.property, required this.service});

  @override
  State<StayOwnerCalendar> createState() => _StayOwnerCalendarState();
}

class _StayOwnerCalendarState extends State<StayOwnerCalendar> {
  late final _feed = widget.service.calendar(widget.property.id);

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Dash.plain,
        appBar: stayBar('Free and taken nights'),
        body: StreamBuilder(
          stream: _feed,
          builder: (context, s) {
            final c = s.data;
            if (s.hasError) {
              return const FashionMessage(Icons.cloud_off_rounded,
                  'The calendar could not be loaded. Check your internet and open it again.');
            }
            if (c == null) {
              return Center(child: CircularProgressIndicator(color: stayInk));
            }
            return ListView(padding: const EdgeInsets.all(16), children: [
              Text(widget.property.title, style: stayTitle()),
              const SizedBox(height: 6),
              Text(
                  'Tap a night to close it when you need the place yourself or let it somewhere else. Tap it again to open it. Nights with a line through them are booked by TEHCS guests.',
                  style: stayBody),
              const SizedBox(height: 14),
              StayCalendar(
                look: (d) => c.booked.contains(stayIso(d))
                    ? StayDayLook.taken
                    : c.blocked.contains(stayIso(d))
                        ? StayDayLook.closed
                        : StayDayLook.free,
                onDay: (d) {
                  final night = stayIso(d);
                  if (c.booked.contains(night)) return;
                  stayDo(
                      context,
                      () => widget.service.block(widget.property.id, [night],
                          !c.blocked.contains(night)));
                },
              ),
            ]);
          },
        ),
      );
}
