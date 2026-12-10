import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../services/admin_notify.dart';
import '../../theme/dash_theme.dart';
import '../../widgets/admin_insights.dart';
import '../../widgets/dashboard_widgets.dart';
import 'staff_profile_screen.dart';
import 'staff_rota_screen.dart';

/// Live state lives on `staff/{uid}`:
///   clockedIn, clockInTime, onBreak, breakStart, breakMinutes,
///   clockInLat/clockInLng.
/// Each finished shift is written to `attendance` on clock-out:
///   uid, name, category, day (yyyy-MM-dd), clockIn, clockOut,
///   minutes (worked, breaks excluded), breakMinutes, in/out location.
class StaffAttendancePanel extends StatefulWidget {
  final String? category;
  final ValueChanged<int> onOpen; // jump to a portal page (1 jobs, 2 chats)
  const StaffAttendancePanel(
      {super.key, required this.category, required this.onOpen});

  @override
  State<StaffAttendancePanel> createState() => _StaffAttendancePanelState();
}

const _heroColors = [Color(0xFF1B2B5E), Color(0xFF4B2FA8)];
const _violet = Color(0xFF6D4AFF);

DateTime? _ts(dynamic v) => (v as Timestamp?)?.toDate();

/// Shift day (yyyy-MM-dd); older records only have clockIn.
String? _day(Map s) =>
    s['day'] as String? ??
    (_ts(s['clockIn']) == null
        ? null
        : DateFormat('yyyy-MM-dd').format(_ts(s['clockIn'])!));

/// Worked minutes; older records call it duration.
int _mins(Map s) => ((s['minutes'] ?? s['duration']) as num? ?? 0).toInt();

String _hm(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  if (h == 0) return '${m}m';
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}

class _StaffAttendancePanelState extends State<StaffAttendancePanel> {
  final _uid = FirebaseAuth.instance.currentUser!.uid;
  late final _staffRef =
      FirebaseFirestore.instance.collection('staff').doc(_uid);
  late final _staffStream = _staffRef.snapshots();
  late final _shiftStream = FirebaseFirestore.instance
      .collection('attendance')
      .where('uid', isEqualTo: _uid)
      .snapshots();

  Timer? _tick;
  bool _busy = false;
  String _where = '';
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  String get _firstName {
    final n = FirebaseAuth.instance.currentUser?.displayName?.trim() ?? '';
    return n.isEmpty ? 'there' : n.split(' ').first;
  }

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  /// Best-effort GPS fix; clocking in must still work without it.
  Future<Position?> _position() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) {
        p = await Geolocator.requestPermission();
      }
      if (p == LocationPermission.denied ||
          p == LocationPermission.deniedForever) {
        return null;
      }
      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _clockIn(Map<String, dynamic> staff) async {
    setState(() {
      _busy = true;
      _where = 'Checking your location…';
    });
    final pos = await _position();
    final now = DateTime.now();
    try {
      await _staffRef.set({
        'clockedIn': true,
        'clockInTime': Timestamp.fromDate(now),
        'onBreak': false,
        'breakStart': null,
        'breakMinutes': 0,
        'clockInLat': pos?.latitude,
        'clockInLng': pos?.longitude,
      }, SetOptions(merge: true));
      HapticFeedback.mediumImpact();
      final who = (staff['name'] ??
              FirebaseAuth.instance.currentUser?.displayName ??
              'A staff member')
          .toString();
      final cat = widget.category ?? '';
      notifyAdmin(
        type: 'clock_in',
        title: 'Staff clocked in',
        body: '$who started work at ${DateFormat('HH:mm').format(now)}'
            '${cat.isNotEmpty ? ' ($cat)' : ''}.',
        extra: {'staffName': who, 'category': cat},
      );
      _where = pos == null
          ? 'Location not shared'
          : 'Location shared with your manager';
    } catch (e) {
      _where = '';
      _snack('Could not clock in. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _clockOut(Map<String, dynamic> staff) async {
    final start = _ts(staff['clockInTime']);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: Dash.card,
        title: Text('Clock out?',
            style: GoogleFonts.poppins(
                fontWeight: FontWeight.w800, color: Dash.text)),
        content: Text(
            start == null
                ? 'End your shift now?'
                : 'You started at ${DateFormat('HH:mm').format(start)}. End your shift now?',
            style: GoogleFonts.inter(color: Dash.textMid)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Not yet')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Clock out')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    final pos = await _position();
    final now = DateTime.now();
    var breaks = ((staff['breakMinutes'] as num?) ?? 0).toInt();
    final breakStart = _ts(staff['breakStart']);
    if (staff['onBreak'] == true && breakStart != null) {
      breaks += now.difference(breakStart).inMinutes;
    }
    final total = start == null ? 0 : now.difference(start).inMinutes;
    try {
      final db = FirebaseFirestore.instance;
      await db.collection('attendance').add({
        'uid': _uid,
        'name': (staff['name'] ??
                FirebaseAuth.instance.currentUser?.displayName ??
                '')
            .toString(),
        'category': widget.category ?? '',
        'day': DateFormat('yyyy-MM-dd').format(start ?? now),
        'date': DateFormat('dd/MM/yyyy').format(start ?? now),
        'clockIn': start == null ? null : Timestamp.fromDate(start),
        'clockOut': Timestamp.fromDate(now),
        'minutes': (total - breaks).clamp(0, 24 * 60),
        'duration': (total - breaks).clamp(0, 24 * 60),
        'breakMinutes': breaks,
        'inLat': staff['clockInLat'],
        'inLng': staff['clockInLng'],
        'outLat': pos?.latitude,
        'outLng': pos?.longitude,
      });
      await _staffRef.set({
        'clockedIn': false,
        'onBreak': false,
        'breakStart': null,
        'clockOutTime': Timestamp.fromDate(now),
        'lastSession': (total - breaks).clamp(0, 24 * 60),
      }, SetOptions(merge: true));
      HapticFeedback.mediumImpact();
      _where = '';
      _snack('Clocked out. You worked ${_hm((total - breaks).clamp(0, 1440))}.');
    } catch (e) {
      _snack('Could not clock out. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _toggleBreak(Map<String, dynamic> staff) async {
    final now = DateTime.now();
    try {
      if (staff['onBreak'] == true) {
        final started = _ts(staff['breakStart']) ?? now;
        await _staffRef.set({
          'onBreak': false,
          'breakStart': null,
          'lastBreakEnd': Timestamp.fromDate(now),
          'breakMinutes': ((staff['breakMinutes'] as num?) ?? 0).toInt() +
              now.difference(started).inMinutes,
        }, SetOptions(merge: true));
      } else {
        await _staffRef.set({
          'onBreak': true,
          'breakStart': Timestamp.fromDate(now),
          'lastBreakStart': Timestamp.fromDate(now),
        }, SetOptions(merge: true));
      }
      HapticFeedback.selectionClick();
    } catch (_) {
      _snack('Could not update your break.');
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
  }

  void _push(String title, Widget page) => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(
                title: Text(title,
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w700))),
            body: page,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _staffStream,
      builder: (_, sSnap) {
        final staff = sSnap.data?.data() ?? const <String, dynamic>{};
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _shiftStream,
          builder: (_, aSnap) {
            final shifts = (aSnap.data?.docs ?? []).map((d) => d.data()).toList()
              ..sort((a, b) => (_ts(b['clockIn']) ?? DateTime(0))
                  .compareTo(_ts(a['clockIn']) ?? DateTime(0)));
            return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _hero(staff, shifts),
                  const SizedBox(height: 14),
                  _overview(shifts),
                  const SizedBox(height: 14),
                  _today(staff, shifts),
                  const SizedBox(height: 18),
                  const DashTitle(kicker: 'Shortcuts', title: 'My apps'),
                  const SizedBox(height: 12),
                  _apps(),
                ]);
          },
        );
      },
    );
  }

  // ── Hero: greeting + punch button ──
  Widget _hero(Map<String, dynamic> staff, List<Map<String, dynamic>> shifts) {
    final on = staff['clockedIn'] == true;
    final onBreak = on && staff['onBreak'] == true;
    final start = _ts(staff['clockInTime']);
    final now = DateTime.now();
    final elapsed = on && start != null ? now.difference(start) : Duration.zero;
    var breakMins = ((staff['breakMinutes'] as num?) ?? 0).toInt();
    final bStart = _ts(staff['breakStart']);
    if (onBreak && bStart != null) breakMins += now.difference(bStart).inMinutes;

    final todayKey = DateFormat('yyyy-MM-dd').format(now);
    final todayDone = shifts
        .where((s) => _day(s) == todayKey)
        .fold<int>(0, (a, s) => a + _mins(s));
    final workedToday =
        todayDone + (on ? (elapsed.inMinutes - breakMins).clamp(0, 1440) : 0);
    final lastOut = shifts.isNotEmpty && _day(shifts.first) == todayKey
        ? _ts(shifts.first['clockOut'])
        : null;

    String two(int n) => n.toString().padLeft(2, '0');
    final clock =
        '${two(elapsed.inHours)}:${two(elapsed.inMinutes % 60)}:${two(elapsed.inSeconds % 60)}';

    final ringColor = onBreak
        ? const Color(0xFFF5B533)
        : on
            ? const Color(0xFF34D399)
            : Colors.white;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: _heroColors),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
              color: _heroColors.last.withValues(alpha: .35),
              blurRadius: 22,
              offset: const Offset(0, 10))
        ],
      ),
      child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$_greeting, $_firstName',
                  style: GoogleFonts.poppins(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      height: 1.15)),
              const SizedBox(height: 4),
              Text("Let's make today count!",
                  style: GoogleFonts.inter(fontSize: 13, color: Colors.white70)),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(DateFormat('EEE d MMM').format(now),
                style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white)),
          ),
        ]),
        const SizedBox(height: 22),

        // Punch button
        GestureDetector(
          onTap: _busy
              ? null
              : () => on ? _clockOut(staff) : _clockIn(staff),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: 150,
            height: 150,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: .08),
              border: Border.all(
                  color: ringColor.withValues(alpha: .55), width: 2),
              boxShadow: [
                BoxShadow(
                    color: ringColor.withValues(alpha: on ? .35 : .15),
                    blurRadius: 30,
                    spreadRadius: 2),
              ],
            ),
            padding: const EdgeInsets.all(14),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: on
                      ? [const Color(0xFFFF7A85), const Color(0xFFE2394A)]
                      : [const Color(0xFF8E74FF), _violet],
                ),
              ),
              child: _busy
                  ? const Center(
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2.5))
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                          Icon(
                              on
                                  ? Icons.logout_rounded
                                  : Icons.fingerprint_rounded,
                              color: Colors.white,
                              size: 38),
                          const SizedBox(height: 4),
                          Text(on ? 'Clock out' : 'Clock in',
                              style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white)),
                        ]),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
            onBreak
                ? 'On break · $clock'
                : on
                    ? 'On duty · $clock'
                    : 'You are off duty',
            style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: ringColor == Colors.white ? Colors.white : ringColor)),
        const SizedBox(height: 4),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.location_on_rounded,
              size: 14, color: Colors.white60),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
                _where.isNotEmpty
                    ? _where
                    : on && staff['clockInLat'] != null
                        ? 'Location shared with your manager'
                        : 'Your location is recorded when you clock in',
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(fontSize: 12, color: Colors.white60)),
          ),
        ]),
        if (on) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => _toggleBreak(staff),
            icon: Icon(
                onBreak ? Icons.play_arrow_rounded : Icons.free_breakfast_rounded,
                size: 18),
            label: Text(onBreak ? 'End break' : 'Start break',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: BorderSide(color: Colors.white.withValues(alpha: .35)),
              shape: const StadiumBorder(),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .08),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(children: [
            _heroStat(Icons.login_rounded,
                on && start != null ? DateFormat('HH:mm').format(start) : '--:--',
                'Check in'),
            _heroStat(Icons.logout_rounded,
                !on && lastOut != null ? DateFormat('HH:mm').format(lastOut) : '--:--',
                'Check out'),
            _heroStat(Icons.timelapse_rounded, _hm(workedToday), 'Worked today'),
          ]),
        ),
      ]),
    );
  }

  Widget _heroStat(IconData icon, String value, String label) => Expanded(
        child: Column(children: [
          Icon(icon, size: 18, color: Colors.white70),
          const SizedBox(height: 4),
          Text(value,
              style: GoogleFonts.poppins(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Colors.white)),
          Text(label,
              style: GoogleFonts.inter(fontSize: 11, color: Colors.white60)),
        ]),
      );

  // ── Month overview ──
  Widget _overview(List<Map<String, dynamic>> shifts) {
    final inMonth = shifts.where((s) {
      final d = _ts(s['clockIn']);
      return d != null && d.year == _month.year && d.month == _month.month;
    }).toList();
    final days = inMonth.map(_day).toSet().length;
    final mins =
        inMonth.fold<int>(0, (a, s) => a + _mins(s));
    final now = DateTime.now();
    final isCurrent = _month.year == now.year && _month.month == now.month;

    return DashCard(
      child: Column(children: [
        Row(children: [
          Text('Overview',
              style: GoogleFonts.poppins(
                  fontSize: 19, fontWeight: FontWeight.w800, color: Dash.text)),
          const Spacer(),
          Container(
            decoration: BoxDecoration(
                color: Dash.field, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.chevron_left_rounded, color: Dash.textMid),
                onPressed: () => setState(() =>
                    _month = DateTime(_month.year, _month.month - 1)),
              ),
              Text(DateFormat('MMM yyyy').format(_month),
                  style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Dash.text)),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.chevron_right_rounded,
                    color: isCurrent ? Dash.border : Dash.textMid),
                onPressed: isCurrent
                    ? null
                    : () => setState(() =>
                        _month = DateTime(_month.year, _month.month + 1)),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        IntrinsicHeight(
          child: Row(children: [
            _ovStat('Days worked', '$days', const Color(0xFF5DB043)),
            VerticalDivider(color: Dash.border, width: 1),
            _ovStat('Hours', _hm(mins), _violet),
            VerticalDivider(color: Dash.border, width: 1),
            _ovStat('Avg / day', days == 0 ? '0h' : _hm(mins ~/ days),
                const Color(0xFFF5B533)),
          ]),
        ),
      ]),
    );
  }

  Widget _ovStat(String label, String value, Color color) => Expanded(
        child: Column(children: [
          Text(label,
              style: GoogleFonts.inter(fontSize: 12, color: Dash.textMute)),
          const SizedBox(height: 4),
          Text(value,
              style: GoogleFonts.poppins(
                  fontSize: 22, fontWeight: FontWeight.w800, color: color)),
        ]),
      );

  // ── Today's timeline ──
  Widget _today(Map<String, dynamic> staff, List<Map<String, dynamic>> shifts) {
    final on = staff['clockedIn'] == true;
    final now = DateTime.now();
    final todayKey = DateFormat('yyyy-MM-dd').format(now);
    final last = shifts.where((s) => _day(s) == todayKey).firstOrNull;

    final clockIn = on ? _ts(staff['clockInTime']) : _ts(last?['clockIn']);
    final clockOut = on ? null : _ts(last?['clockOut']);
    final bStart = on ? _ts(staff['lastBreakStart']) : null;
    final bEnd = on ? _ts(staff['lastBreakEnd']) : null;
    final onBreak = on && staff['onBreak'] == true;
    final breakShown =
        bStart != null && clockIn != null && bStart.isAfter(clockIn);

    String t(DateTime? d) => d == null ? '--:--' : DateFormat('HH:mm').format(d);

    final steps = [
      (
        Icons.login_rounded,
        'Check in',
        clockIn != null ? 'Started at ${t(clockIn)}' : 'Not clocked in yet',
        clockIn != null,
        false
      ),
      (
        Icons.free_breakfast_rounded,
        'Break',
        onBreak
            ? 'On going since ${t(_ts(staff['breakStart']))}'
            : breakShown
                ? 'Took a break at ${t(bStart)}'
                : 'No break yet',
        breakShown,
        onBreak
      ),
      (
        Icons.replay_rounded,
        'After break',
        breakShown && !onBreak && bEnd != null && bEnd.isAfter(bStart)
            ? 'Back at ${t(bEnd)}'
            : 'Waiting',
        breakShown && !onBreak && bEnd != null && bEnd.isAfter(bStart),
        false
      ),
      (
        Icons.logout_rounded,
        'Check out',
        clockOut != null ? 'Finished at ${t(clockOut)}' : 'It is now ${t(now)}',
        clockOut != null,
        false
      ),
    ];

    return DashCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        DashTitle(
            kicker: 'Today',
            title: DateFormat('EEEE d MMMM').format(now)),
        const SizedBox(height: 12),
        for (var i = 0; i < steps.length; i++)
          Builder(builder: (_) {
            final (icon, title, sub, done, live) = steps[i];
            final color = live
                ? _violet
                : done
                    ? const Color(0xFF5DB043)
                    : Dash.textMute;
            return IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(
                  width: 26,
                  child: Column(children: [
                    Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: done || live ? color : Colors.transparent,
                        border: Border.all(color: color, width: 2),
                      ),
                      child: done
                          ? const Icon(Icons.check, size: 11, color: Colors.white)
                          : null,
                    ),
                    if (i < steps.length - 1)
                      Expanded(
                        child: Container(width: 2, color: Dash.border),
                      ),
                  ]),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      gradient: live
                          ? const LinearGradient(
                              colors: [Color(0xFF8E74FF), _violet])
                          : null,
                      color: live ? null : Dash.field,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(children: [
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title,
                                  style: GoogleFonts.poppins(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: live ? Colors.white : Dash.text)),
                              Text(sub,
                                  style: GoogleFonts.inter(
                                      fontSize: 12,
                                      color: live
                                          ? Colors.white70
                                          : Dash.textMute)),
                            ]),
                      ),
                      Icon(icon,
                          size: 20, color: live ? Colors.white : Dash.textMid),
                    ]),
                  ),
                ),
              ]),
            );
          }),
      ]),
    );
  }

  // ── App grid ──
  Widget _apps() {
    final apps = [
      (
        'My Jobs',
        Icons.work_rounded,
        const [Color(0xFF00C6FB), Color(0xFF005BEA)],
        () => widget.onOpen(1)
      ),
      (
        'Messages',
        Icons.chat_bubble_rounded,
        const [Color(0xFF43E97B), Color(0xFF0FA968)],
        () => widget.onOpen(2)
      ),
      (
        'My Rota',
        Icons.calendar_month_rounded,
        const [Color(0xFF9B7BFF), Color(0xFF6D4AFF)],
        () => _push('My Rota', const StaffRotaScreen())
      ),
      (
        'Timesheet',
        Icons.alarm_rounded,
        const [Color(0xFFFF8A80), Color(0xFFF2545B)],
        () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => const TimesheetScreen()))
      ),
      (
        'Reviews',
        Icons.star_rounded,
        const [Color(0xFFFFD66B), Color(0xFFF5A623)],
        () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) =>
                    ReviewsScreen(category: widget.category ?? '')))
      ),
      (
        'My Profile',
        Icons.person_rounded,
        const [Color(0xFF4FD1C5), Color(0xFF0E8C7F)],
        () => _push('My Profile', const StaffProfileScreen())
      ),
    ];
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 14,
      crossAxisSpacing: 12,
      childAspectRatio: .9,
      children: [
        for (final (label, icon, colors, onTap) in apps)
          GestureDetector(
            onTap: onTap,
            child: Column(children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: colors),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                        color: colors.last.withValues(alpha: .35),
                        blurRadius: 12,
                        offset: const Offset(0, 6))
                  ],
                ),
                child: Icon(icon, color: Colors.white, size: 30),
              ),
              const SizedBox(height: 8),
              Text(label,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Dash.text)),
            ]),
          ),
      ],
    );
  }
}

/// Every finished shift for the signed-in staff member, by month.
class TimesheetScreen extends StatelessWidget {
  const TimesheetScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    return Scaffold(
      backgroundColor: Dash.bg,
      appBar: AppBar(
        backgroundColor: Dash.bg,
        foregroundColor: Dash.text,
        elevation: 0,
        title: Text('Timesheet',
            style: GoogleFonts.poppins(
                fontWeight: FontWeight.w800, color: Dash.text)),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('attendance')
            .where('uid', isEqualTo: uid)
            .snapshots(),
        builder: (_, snap) {
          if (snap.hasError) {
            return Center(
                child: Text('Could not load your timesheet.',
                    style: GoogleFonts.inter(color: Dash.textMute)));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator(strokeWidth: 2));
          }
          final shifts = snap.data!.docs.map((d) => d.data()).toList()
            ..sort((a, b) => (_ts(b['clockIn']) ?? DateTime(0))
                .compareTo(_ts(a['clockIn']) ?? DateTime(0)));
          if (shifts.isEmpty) {
            return Center(
                child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text('No shifts yet. Clock in from your home screen.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(color: Dash.textMute)),
            ));
          }
          final rows = <Widget>[];
          String? month;
          for (final s in shifts) {
            final start = _ts(s['clockIn']);
            final m = start == null ? 'Earlier' : DateFormat('MMMM yyyy').format(start);
            if (m != month) {
              month = m;
              final total = shifts
                  .where((x) {
                    final d = _ts(x['clockIn']);
                    return d != null && DateFormat('MMMM yyyy').format(d) == m;
                  })
                  .fold<int>(0, (a, x) => a + _mins(x));
              rows.add(Padding(
                padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
                child: Row(children: [
                  Text(m.toUpperCase(),
                      style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                          color: Dash.textMute)),
                  const Spacer(),
                  Text('${_hm(total)} total',
                      style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Dash.textMid)),
                ]),
              ));
            }
            final end = _ts(s['clockOut']);
            final breaks = ((s['breakMinutes'] as num?) ?? 0).toInt();
            rows.add(Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                  color: Dash.card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Dash.border)),
              child: Row(children: [
                Container(
                  width: 46,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(
                      color: _violet.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(12)),
                  child: Column(children: [
                    Text(start == null ? '--' : DateFormat('d').format(start),
                        style: GoogleFonts.poppins(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: _violet)),
                    Text(start == null ? '' : DateFormat('EEE').format(start),
                        style: GoogleFonts.inter(fontSize: 10.5, color: _violet)),
                  ]),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                        '${start == null ? '--:--' : DateFormat('HH:mm').format(start)}'
                        ' – ${end == null ? '--:--' : DateFormat('HH:mm').format(end)}',
                        style: GoogleFonts.poppins(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: Dash.text)),
                    Text(breaks > 0 ? '${_hm(breaks)} break' : 'No break',
                        style: GoogleFonts.inter(
                            fontSize: 12, color: Dash.textMute)),
                  ]),
                ),
                Text(_hm(_mins(s)),
                    style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF5DB043))),
              ]),
            ));
          }
          return ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: rows);
        },
      ),
    );
  }
}
