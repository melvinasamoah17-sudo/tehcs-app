import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../theme/app_theme.dart';
import 'game_common.dart';

/// Tidy Match: flip cards to find the 8 matching pairs of home-care items.
/// Fewer moves and a faster time give a higher score (max 1000).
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
  static const _game = tidyMatchGame;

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
    _game.localBest().then((b) {
      if (mounted) setState(() => _best = b);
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
    final newBest = await _game.submit(score);
    if (newBest) _best = score;
    if (!mounted) return;
    setState(() {});
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => GameOverDialog(
        game: _game,
        score: score,
        detail: '$_moves moves · ${_seconds}s',
        newBest: newBest,
        onAgain: () => setState(_newGame),
      ),
    );
  }

  String get _clock =>
      '${_seconds ~/ 60}:${(_seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      game: _game,
      onRestart: () => setState(_newGame),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(children: [
          Text('Find all 8 matching pairs. Fewer moves, higher score!',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(fontSize: 13, color: Colors.white60)),
          const SizedBox(height: 14),
          Row(children: [
            GameStat(label: 'MOVES', value: '$_moves'),
            const SizedBox(width: 10),
            GameStat(label: 'TIME', value: _clock),
            const SizedBox(width: 10),
            GameStat(label: 'PAIRS', value: '$_pairs/${_items.length}'),
            const SizedBox(width: 10),
            GameStat(
                label: 'BEST', value: _best == 0 ? '—' : '$_best', gold: true),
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
    );
  }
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
