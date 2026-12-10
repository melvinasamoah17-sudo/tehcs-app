import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../theme/app_theme.dart';

/// Tidy Match: flip cards to find the 8 matching pairs of home-care items.
/// Fewer moves and a faster time give a higher score (max 1000).
/// Each player's best score goes to `game_scores/{uid}` for the leaderboard.
class TidyMatchScreen extends StatefulWidget {
  const TidyMatchScreen({super.key});

  @override
  State<TidyMatchScreen> createState() => _TidyMatchScreenState();
}

class _Tile {
  final IconData icon;
  final Color color;
  bool up = false;
  bool matched = false;
  _Tile(this.icon, this.color);
}

class _TidyMatchScreenState extends State<TidyMatchScreen> {
  static const _items = [
    (Icons.cleaning_services_rounded, Color(0xFF3D80E8)),
    (Icons.favorite_rounded, Color(0xFFE2394A)),
    (Icons.home_rounded, Color(0xFF1B2B5E)),
    (Icons.construction_rounded, Color(0xFFF5A623)),
    (Icons.local_florist_rounded, Color(0xFF5DB043)),
    (Icons.soap_rounded, Color(0xFF8B5CF6)),
    (Icons.medical_services_rounded, Color(0xFF0EA5A4)),
    (Icons.local_laundry_service_rounded, Color(0xFFEC4899)),
  ];
  static const _bestKey = 'tidy_match_best';

  late List<_Tile> _tiles;
  final List<int> _open = [];
  int _moves = 0;
  int _pairs = 0;
  int _seconds = 0;
  int _best = 0;
  bool _busy = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _newGame();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _best = p.getInt(_bestKey) ?? 0);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _newGame() {
    _timer?.cancel();
    _timer = null;
    _tiles = [
      for (final (icon, color) in _items) ...[
        _Tile(icon, color),
        _Tile(icon, color),
      ]
    ]..shuffle(Random());
    _open.clear();
    _moves = 0;
    _pairs = 0;
    _seconds = 0;
    _busy = false;
  }

  int get _score =>
      (1000 - max(0, _moves - _items.length) * 15 - _seconds * 3)
          .clamp(100, 1000);

  void _tap(int i) {
    final t = _tiles[i];
    if (_busy || t.up || t.matched) return;
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _seconds++);
    });
    HapticFeedback.selectionClick();
    setState(() {
      t.up = true;
      _open.add(i);
    });
    if (_open.length < 2) return;

    _moves++;
    final a = _tiles[_open[0]], b = _tiles[_open[1]];
    if (a.icon == b.icon) {
      HapticFeedback.mediumImpact();
      setState(() {
        a.matched = b.matched = true;
        _open.clear();
        _pairs++;
      });
      if (_pairs == _items.length) _finish();
    } else {
      _busy = true;
      Future.delayed(const Duration(milliseconds: 750), () {
        if (!mounted) return;
        setState(() {
          a.up = b.up = false;
          _open.clear();
          _busy = false;
        });
      });
    }
  }

  Future<void> _finish() async {
    _timer?.cancel();
    final score = _score;
    final newBest = score > _best;
    if (newBest) {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_bestKey, score);
      setState(() => _best = score);
    }
    _submitScore(score);
    if (!mounted) return;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => _WinDialog(
        score: score,
        moves: _moves,
        seconds: _seconds,
        newBest: newBest,
        onAgain: () {
          Navigator.pop(context);
          setState(_newGame);
        },
        onBoard: () {
          Navigator.pop(context);
          _showLeaderboard();
        },
      ),
    );
  }

  /// Keeps only each player's best score on the shared leaderboard.
  Future<void> _submitScore(int score) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final ref =
        FirebaseFirestore.instance.collection('game_scores').doc(user.uid);
    try {
      final snap = await ref.get();
      final prev = (snap.data()?['best'] as num?)?.toInt() ?? 0;
      final games = (snap.data()?['games'] as num?)?.toInt() ?? 0;
      final first = (user.displayName ?? '').trim().split(' ').first;
      await ref.set({
        'uid': user.uid,
        'name': first.isEmpty ? 'Player' : first,
        'best': max(prev, score),
        'games': games + 1,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Score upload failed: $e');
    }
  }

  void _showLeaderboard() => showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (_) => const _Leaderboard(),
      );

  String get _clock =>
      '${_seconds ~/ 60}:${(_seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.navyDark,
      appBar: AppBar(
        backgroundColor: AppTheme.navyDark,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text('Tidy Match',
            style: GoogleFonts.poppins(
                fontWeight: FontWeight.w800, color: Colors.white)),
        actions: [
          IconButton(
            tooltip: 'Leaderboard',
            icon: const Icon(Icons.emoji_events_rounded, color: AppTheme.gold),
            onPressed: _showLeaderboard,
          ),
          IconButton(
            tooltip: 'New game',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => setState(_newGame),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(children: [
            Text('Find all 8 matching pairs. Fewer moves, higher score!',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(fontSize: 13, color: Colors.white60)),
            const SizedBox(height: 14),
            Row(children: [
              _Stat(label: 'MOVES', value: '$_moves'),
              const SizedBox(width: 10),
              _Stat(label: 'TIME', value: _clock),
              const SizedBox(width: 10),
              _Stat(label: 'PAIRS', value: '$_pairs/${_items.length}'),
              const SizedBox(width: 10),
              _Stat(label: 'BEST', value: _best == 0 ? '—' : '$_best', gold: true),
            ]),
            const SizedBox(height: 18),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _tiles.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 4,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10),
                    itemBuilder: (_, i) =>
                        _Card(tile: _tiles[i], onTap: () => _tap(i)),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label, value;
  final bool gold;
  const _Stat({required this.label, required this.value, this.gold = false});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .07),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(children: [
            Text(value,
                style: GoogleFonts.poppins(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: gold ? AppTheme.gold : Colors.white)),
            Text(label,
                style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1,
                    color: Colors.white54)),
          ]),
        ),
      );
}

class _Card extends StatelessWidget {
  final _Tile tile;
  final VoidCallback onTap;
  const _Card({required this.tile, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final faceUp = tile.up || tile.matched;
    return GestureDetector(
      onTap: onTap,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: faceUp ? 1 : 0),
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
        builder: (_, v, __) {
          final showFront = v > .5;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, .0015)
              ..rotateY(pi * v),
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()..rotateY(showFront ? pi : 0),
              child: AnimatedOpacity(
                opacity: tile.matched ? .55 : 1,
                duration: const Duration(milliseconds: 300),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: showFront
                        ? null
                        : const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF2A3F7A), AppTheme.navy]),
                    color: showFront ? Colors.white : null,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: tile.matched
                            ? AppTheme.gold
                            : Colors.white.withValues(alpha: .12),
                        width: tile.matched ? 2 : 1),
                  ),
                  child: Center(
                    child: showFront
                        ? Icon(tile.icon, color: tile.color, size: 34)
                        : Text('T',
                            style: GoogleFonts.poppins(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: AppTheme.gold.withValues(alpha: .7))),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _WinDialog extends StatelessWidget {
  final int score, moves, seconds;
  final bool newBest;
  final VoidCallback onAgain, onBoard;
  const _WinDialog({
    required this.score,
    required this.moves,
    required this.seconds,
    required this.newBest,
    required this.onAgain,
    required this.onBoard,
  });

  @override
  Widget build(BuildContext context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 18),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(newBest ? Icons.emoji_events_rounded : Icons.celebration_rounded,
                size: 56, color: AppTheme.gold),
            const SizedBox(height: 8),
            Text(newBest ? 'New best score!' : 'All tidy!',
                style: GoogleFonts.poppins(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.navy)),
            const SizedBox(height: 6),
            Text('$score',
                style: GoogleFonts.poppins(
                    fontSize: 44,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.goldDark)),
            Text('$moves moves · ${seconds}s',
                style: GoogleFonts.inter(fontSize: 13, color: AppTheme.textMid)),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onBoard,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.navy,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: Text('Leaderboard',
                      style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: onAgain,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.navy,
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    elevation: 0,
                  ),
                  child: Text('Play again',
                      style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
                ),
              ),
            ]),
          ]),
        ),
      );
}

class _Leaderboard extends StatelessWidget {
  const _Leaderboard();

  @override
  Widget build(BuildContext context) {
    final me = FirebaseAuth.instance.currentUser?.uid;
    return Container(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .7),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      decoration: const BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
                color: AppTheme.border, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(height: 14),
          Row(children: [
            const Icon(Icons.emoji_events_rounded, color: AppTheme.gold),
            const SizedBox(width: 8),
            Text('Top players',
                style: GoogleFonts.poppins(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.navy)),
          ]),
          const SizedBox(height: 10),
          Flexible(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('game_scores')
                  .orderBy('best', descending: true)
                  .limit(10)
                  .snapshots(),
              builder: (_, snap) {
                if (snap.hasError) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('Leaderboard unavailable right now.',
                        style: GoogleFonts.inter(color: AppTheme.textMid)),
                  );
                }
                if (!snap.hasData) {
                  return const Padding(
                    padding: EdgeInsets.all(30),
                    child: CircularProgressIndicator(
                        color: AppTheme.gold, strokeWidth: 2),
                  );
                }
                final docs = snap.data!.docs;
                if (docs.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('No scores yet. Be the first!',
                        style: GoogleFonts.inter(color: AppTheme.textMid)),
                  );
                }
                return ListView.builder(
                  shrinkWrap: true,
                  itemCount: docs.length,
                  itemBuilder: (_, i) {
                    final d = docs[i].data();
                    final mine = docs[i].id == me;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: mine
                            ? AppTheme.gold.withValues(alpha: .12)
                            : AppTheme.offWhite,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: mine ? AppTheme.gold : AppTheme.border),
                      ),
                      child: Row(children: [
                        SizedBox(
                          width: 30,
                          child: Text(
                            i < 3 ? ['🥇', '🥈', '🥉'][i] : '${i + 1}',
                            style: GoogleFonts.poppins(
                                fontSize: i < 3 ? 20 : 15,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textMid),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            '${d['name'] ?? 'Player'}${mine ? ' (you)' : ''}',
                            style: GoogleFonts.poppins(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.navy),
                          ),
                        ),
                        Text('${d['best'] ?? 0}',
                            style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: AppTheme.goldDark)),
                      ]),
                    );
                  },
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}
