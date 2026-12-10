import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../theme/dash_theme.dart';
import 'dashboard_widgets.dart';

// ══════════════════════════════════════════
// LOGINS
// ══════════════════════════════════════════

const _roleColors = {
  'customer': Color(0xFF3D80E8),
  'staff': Color(0xFF5DB043),
  'admin': Color(0xFF8B5CF6),
};

DateTime _at(Map d) => (d['at'] as Timestamp?)?.toDate() ?? DateTime.now();

String _who(Map d) {
  final name = (d['name'] ?? '').toString().trim();
  if (name.isNotEmpty) return name;
  final email = (d['email'] ?? '').toString();
  if (email.isNotEmpty) return email;
  final phone = (d['phone'] ?? '').toString();
  return phone.isNotEmpty ? phone : 'Unknown user';
}

String _method(Map d) => switch (d['method']) {
      'google.com' => 'Google',
      'apple.com' => 'Apple',
      'phone' => 'Phone',
      _ => 'Email',
    };

IconData _platformIcon(Map d) => switch (d['platform']) {
      'ios' => Icons.phone_iphone_rounded,
      'android' => Icons.android_rounded,
      _ => Icons.devices_rounded,
    };

/// Admin overview card: logins per day/period, who logs in, recent logins.
class LoginActivityCard extends StatefulWidget {
  final int days; // 7, 30 or 90 (from the period selector)
  const LoginActivityCard({super.key, required this.days});

  @override
  State<LoginActivityCard> createState() => _LoginActivityCardState();
}

class _LoginActivityCardState extends State<LoginActivityCard> {
  // Two periods back (for the trend), max 90 days each.
  late final _stream = FirebaseFirestore.instance
      .collection('logins')
      .where('at',
          isGreaterThan: Timestamp.fromDate(
              DateTime.now().subtract(const Duration(days: 181))))
      .snapshots();

  (int, int) get _buckets => switch (widget.days) {
        7 => (7, 1),
        30 => (10, 3),
        _ => (13, 7),
      };

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _stream,
      builder: (_, snap) {
        if (snap.hasError) {
          return DashCard(
            child: Text('Could not load logins: ${snap.error}',
                style: GoogleFonts.inter(fontSize: 12, color: Dash.textMute)),
          );
        }
        final all = (snap.data?.docs ?? []).map((d) => d.data()).toList();
        final now = DateTime.now();
        final start = now.subtract(Duration(days: widget.days));
        final prevStart = start.subtract(Duration(days: widget.days));
        final cur = all.where((d) => _at(d).isAfter(start)).toList();
        final prev = all
            .where((d) => _at(d).isAfter(prevStart) && !_at(d).isAfter(start))
            .length;

        final (n, per) = _buckets;
        final bucketStart = DateTime(now.year, now.month, now.day)
            .subtract(Duration(days: n * per - 1));
        final series = List<double>.filled(n, 0);
        final people = List.generate(n, (_) => <Object?>{});
        for (final d in cur) {
          final i = _at(d).difference(bucketStart).inDays ~/ per;
          if (i >= 0 && i < n) {
            series[i]++;
            people[i].add(d['uid']);
          }
        }
        final peopleSeries = [for (final p in people) p.length.toDouble()];
        final labels = [
          for (var i = 0; i < n; i++)
            per == 1
                ? DateFormat('E').format(bucketStart.add(Duration(days: i)))
                : DateFormat('d/M')
                    .format(bucketStart.add(Duration(days: i * per))),
        ];
        int byRole(String r) => cur.where((d) => d['role'] == r).length;
        final unique = cur.map((d) => d['uid']).toSet().length;
        final prevUnique = all
            .where((d) => _at(d).isAfter(prevStart) && !_at(d).isAfter(start))
            .map((d) => d['uid'])
            .toSet()
            .length;
        final recent = [...all]..sort((a, b) => _at(b).compareTo(_at(a)));

        return Column(children: [
          Row(children: [
            Expanded(
              child: SparkCard(
                value: '${cur.length}',
                label: 'Logins',
                points: series,
                color: const Color(0xFF0EA5A4),
                trend: cur.length - prev,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SparkCard(
                value: '$unique',
                label: 'People signed in',
                points: peopleSeries,
                color: const Color(0xFFEC4899),
                trend: unique - prevUnique,
              ),
            ),
          ]),
          const SizedBox(height: 12),
          DashCard(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DashTitle(
                    kicker: 'Sign-ins',
                    title: per == 1 ? 'Logins per day' : 'Logins over time',
                    trailing: TextButton(
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const LoginHistoryScreen())),
                      child: Text('All logins',
                          style: GoogleFonts.inter(
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF3D80E8))),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (!snap.hasData)
                    const SizedBox(
                        height: 170,
                        child: Center(
                            child: CircularProgressIndicator(strokeWidth: 2)))
                  else
                    BarChart(
                        values: series,
                        labels: labels,
                        color: const Color(0xFF0EA5A4)),
                  const SizedBox(height: 14),
                  Row(children: [
                    for (final r in ['customer', 'staff', 'admin'])
                      Expanded(
                        child: _RoleCount(
                            role: r, count: byRole(r), total: cur.length),
                      ),
                  ]),
                  if (recent.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Divider(height: 1, color: Dash.border),
                    const SizedBox(height: 6),
                    for (final d in recent.take(5)) _LoginRow(data: d),
                  ],
                ]),
          ),
        ]);
      },
    );
  }
}

class _RoleCount extends StatelessWidget {
  final String role;
  final int count, total;
  const _RoleCount(
      {required this.role, required this.count, required this.total});

  @override
  Widget build(BuildContext context) {
    final color = _roleColors[role]!;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text('${role[0].toUpperCase()}${role.substring(1)}s',
            style: GoogleFonts.inter(fontSize: 11.5, color: Dash.textMute)),
      ]),
      const SizedBox(height: 2),
      Text('$count',
          style: GoogleFonts.poppins(
              fontSize: 18, fontWeight: FontWeight.w800, color: Dash.text)),
      Text(total == 0 ? '0%' : '${(count * 100 / total).round()}%',
          style: GoogleFonts.inter(fontSize: 11, color: Dash.textMute)),
    ]);
  }
}

class _LoginRow extends StatelessWidget {
  final Map<String, dynamic> data;
  const _LoginRow({required this.data});

  @override
  Widget build(BuildContext context) {
    final role = (data['role'] ?? 'customer').toString();
    final color = _roleColors[role] ?? const Color(0xFF3D80E8);
    final at = _at(data);
    final today = DateUtils.isSameDay(at, DateTime.now());
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: color.withValues(alpha: .15),
          child: Text(_who(data)[0].toUpperCase(),
              style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w800, color: color)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_who(data),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: Dash.text)),
            Row(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                    color: color.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(6)),
                child: Text(role,
                    style: GoogleFonts.inter(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: color)),
              ),
              const SizedBox(width: 6),
              Icon(_platformIcon(data), size: 13, color: Dash.textMute),
              const SizedBox(width: 3),
              Flexible(
                child: Text(_method(data),
                    overflow: TextOverflow.ellipsis,
                    style:
                        GoogleFonts.inter(fontSize: 11.5, color: Dash.textMute)),
              ),
            ]),
          ]),
        ),
        Text(
            today
                ? DateFormat('HH:mm').format(at)
                : DateFormat('d MMM, HH:mm').format(at),
            style: GoogleFonts.inter(fontSize: 11.5, color: Dash.textMid)),
      ]),
    );
  }
}

/// Every login, newest first, filterable by role.
class LoginHistoryScreen extends StatefulWidget {
  const LoginHistoryScreen({super.key});

  @override
  State<LoginHistoryScreen> createState() => _LoginHistoryScreenState();
}

class _LoginHistoryScreenState extends State<LoginHistoryScreen> {
  String _role = 'all';
  int _limit = 200;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Dash.bg,
      appBar: AppBar(
        backgroundColor: Dash.bg,
        foregroundColor: Dash.text,
        elevation: 0,
        title: Text('All logins',
            style: GoogleFonts.poppins(
                fontWeight: FontWeight.w800, color: Dash.text)),
      ),
      body: Column(children: [
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            children: [
              for (final r in ['all', 'customer', 'staff', 'admin'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(r == 'all'
                        ? 'Everyone'
                        : '${r[0].toUpperCase()}${r.substring(1)}s'),
                    selected: _role == r,
                    onSelected: (_) => setState(() => _role = r),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('logins')
                .orderBy('at', descending: true)
                .limit(_limit)
                .snapshots(),
            builder: (_, snap) {
              if (snap.hasError) {
                return Center(
                    child: Text('Could not load logins.',
                        style: GoogleFonts.inter(color: Dash.textMute)));
              }
              if (!snap.hasData) {
                return const Center(
                    child: CircularProgressIndicator(strokeWidth: 2));
              }
              final docs = snap.data!.docs
                  .map((d) => d.data())
                  .where((d) => _role == 'all' || d['role'] == _role)
                  .toList();
              if (docs.isEmpty) {
                return Center(
                    child: Text('No logins yet.',
                        style: GoogleFonts.inter(color: Dash.textMute)));
              }
              final rows = <Widget>[];
              String? lastDay;
              for (final d in docs) {
                final day = DateFormat('EEEE d MMMM yyyy').format(_at(d));
                if (day != lastDay) {
                  lastDay = day;
                  rows.add(Padding(
                    padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
                    child: Text(day.toUpperCase(),
                        style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1,
                            color: Dash.textMute)),
                  ));
                }
                rows.add(_LoginRow(data: d));
              }
              if (snap.data!.docs.length >= _limit) {
                rows.add(TextButton(
                  onPressed: () => setState(() => _limit += 200),
                  child: const Text('Load more'),
                ));
              }
              return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  children: rows);
            },
          ),
        ),
      ]),
    );
  }
}

// ══════════════════════════════════════════
// REVIEWS
// ══════════════════════════════════════════

/// null = every review (admin); otherwise only reviews of that service.
bool _reviewInScope(Map d, String? category) =>
    category == null ||
    (category.isNotEmpty && (d['category'] ?? '').toString() == category);

DateTime _reviewed(Map d) =>
    ((d['updatedAt'] ?? d['createdAt']) as Timestamp?)?.toDate() ??
    DateTime.now();

class _Stars extends StatelessWidget {
  final double rating;
  final double size;
  const _Stars(this.rating, {this.size = 16});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 1; i <= 5; i++)
            Icon(
              rating >= i
                  ? Icons.star_rounded
                  : rating >= i - .5
                      ? Icons.star_half_rounded
                      : Icons.star_outline_rounded,
              size: size,
              color: const Color(0xFFF5B533),
            ),
        ],
      );
}

/// Admin overview card: average rating, star breakdown, latest reviews.
class ReviewsSummaryCard extends StatelessWidget {
  final String? category;
  const ReviewsSummaryCard({super.key, this.category});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('reviews').snapshots(),
      builder: (_, snap) {
        final docs = (snap.data?.docs ?? [])
            .map((d) => d.data())
            .where((d) => _reviewInScope(d, category))
            .toList()
          ..sort((a, b) => _reviewed(b).compareTo(_reviewed(a)));
        final count = docs.length;
        final avg = count == 0
            ? 0.0
            : docs.fold<num>(0, (a, d) => a + ((d['rating'] as num?) ?? 0)) /
                count;
        return DashCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            DashTitle(
              kicker: 'Customers say',
              title: 'Reviews',
              trailing: TextButton(
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => ReviewsScreen(category: category))),
                child: Text('View all',
                    style: GoogleFonts.inter(
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF3D80E8))),
              ),
            ),
            const SizedBox(height: 10),
            if (count == 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text('No reviews yet.',
                    style:
                        GoogleFonts.inter(fontSize: 13, color: Dash.textMute)),
              )
            else ...[
              Row(children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(avg.toStringAsFixed(1),
                      style: GoogleFonts.poppins(
                          fontSize: 38,
                          fontWeight: FontWeight.w900,
                          color: Dash.text,
                          height: 1)),
                  const SizedBox(height: 4),
                  _Stars(avg.toDouble()),
                  const SizedBox(height: 2),
                  Text('$count review${count == 1 ? '' : 's'}',
                      style: GoogleFonts.inter(
                          fontSize: 11.5, color: Dash.textMute)),
                ]),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(children: [
                    for (var s = 5; s >= 1; s--)
                      Builder(builder: (_) {
                        final n =
                            docs.where((d) => d['rating'] == s).length;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(children: [
                            SizedBox(
                              width: 14,
                              child: Text('$s',
                                  style: GoogleFonts.inter(
                                      fontSize: 11, color: Dash.textMid)),
                            ),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: LinearProgressIndicator(
                                  value: n / count,
                                  minHeight: 6,
                                  color: const Color(0xFFF5B533),
                                  backgroundColor: Dash.field,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 26,
                              child: Text('$n',
                                  textAlign: TextAlign.right,
                                  style: GoogleFonts.inter(
                                      fontSize: 11, color: Dash.textMute)),
                            ),
                          ]),
                        );
                      }),
                  ]),
                ),
              ]),
              const SizedBox(height: 12),
              Divider(height: 1, color: Dash.border),
              for (final d in docs.take(3)) _ReviewTile(data: d),
            ],
          ]),
        );
      },
    );
  }
}

class _ReviewTile extends StatelessWidget {
  final Map<String, dynamic> data;
  const _ReviewTile({required this.data});

  @override
  Widget build(BuildContext context) {
    final comment = (data['comment'] ?? '').toString();
    final service = (data['service'] ?? '').toString();
    final name = (data['name'] ?? '').toString().trim();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(name.isEmpty ? 'Customer' : name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: Dash.text)),
          ),
          _Stars(((data['rating'] as num?) ?? 0).toDouble(), size: 14),
        ]),
        Text(
            '${service.isEmpty ? 'General review' : service} · '
            '${DateFormat('d MMM yyyy').format(_reviewed(data))}',
            style: GoogleFonts.inter(fontSize: 11.5, color: Dash.textMute)),
        if (comment.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(comment,
              style: GoogleFonts.inter(
                  fontSize: 13, color: Dash.textMid, height: 1.35)),
        ],
      ]),
    );
  }
}

class ReviewsScreen extends StatelessWidget {
  final String? category;
  const ReviewsScreen({super.key, this.category});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Dash.bg,
      appBar: AppBar(
        backgroundColor: Dash.bg,
        foregroundColor: Dash.text,
        elevation: 0,
        title: Text('Reviews',
            style: GoogleFonts.poppins(
                fontWeight: FontWeight.w800, color: Dash.text)),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance.collection('reviews').snapshots(),
        builder: (_, snap) {
          if (!snap.hasData) {
            return const Center(
                child: CircularProgressIndicator(strokeWidth: 2));
          }
          final docs = snap.data!.docs
              .map((d) => d.data())
              .where((d) => _reviewInScope(d, category))
              .toList()
            ..sort((a, b) => _reviewed(b).compareTo(_reviewed(a)));
          if (docs.isEmpty) {
            return Center(
                child: Text('No reviews yet.',
                    style: GoogleFonts.inter(color: Dash.textMute)));
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: docs.length,
            separatorBuilder: (_, __) => Divider(color: Dash.border),
            itemBuilder: (_, i) => _ReviewTile(data: docs[i]),
          );
        },
      ),
    );
  }
}
