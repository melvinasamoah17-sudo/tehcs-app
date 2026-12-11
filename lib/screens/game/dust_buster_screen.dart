import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../theme/app_theme.dart';
import 'game_common.dart';

/// Dust Buster: 30 seconds to tap as much dust as possible on a 3×4 grid.
/// Dust +10, golden sparkle +30, tapping a flower −20. It speeds up as
/// time runs out, and hits in a row build a combo bonus.
class DustBusterScreen extends StatefulWidget {
  const DustBusterScreen({super.key});

  @override
  State<DustBusterScreen> createState() => _DustBusterScreenState();
}

enum _Kind { dust, sparkle, flower }

class _Spot {
  final _Kind kind;
  final DateTime until;
  bool hit = false;
  _Spot(this.kind, this.until);
}

class _DustBusterScreenState extends State<DustBusterScreen> {
  static const _game = dustBusterGame;
  static const _cells = 12;
  static const _length = 30;

  final _rand = Random();
  final Map<int, _Spot> _spots = {};
  Timer? _loop;
  int _left = _length;
  int _score = 0;
  int _combo = 0;
  int _hits = 0;
  int _misses = 0;
  int _best = 0;
  bool _running = false;
  int _ticks = 0;
  String? _flash; // "+10", "-20" floating feedback
  int _flashCell = -1;

  @override
  void initState() {
    super.initState();
    _game.localBest().then((b) {
      if (mounted) setState(() => _best = b);
    });
  }

  @override
  void dispose() {
    _loop?.cancel();
    super.dispose();
  }

  void _reset() {
    _loop?.cancel();
    setState(() {
      _spots.clear();
      _left = _length;
      _score = _combo = _hits = _misses = _ticks = 0;
      _running = false;
      _flash = null;
    });
  }

  void _start() {
    _reset();
    setState(() => _running = true);
    // 100 ms game loop: expire spots, spawn new ones, count down.
    _loop = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted) return;
      final now = DateTime.now();
      _ticks++;
      setState(() {
        _spots.removeWhere((_, s) => now.isAfter(s.until));
        // Faster spawns and shorter lifetimes as the clock runs down.
        final progress = 1 - _left / _length;
        final spawnEvery = (7 - progress * 4).round().clamp(3, 7);
        if (_ticks % spawnEvery == 0) _spawn(now, progress);
        if (_ticks % 10 == 0) {
          _left--;
          if (_left <= 0) _end();
        }
      });
    });
  }

  void _spawn(DateTime now, double progress) {
    final free = [
      for (var i = 0; i < _cells; i++)
        if (!_spots.containsKey(i)) i
    ];
    if (free.isEmpty) return;
    final cell = free[_rand.nextInt(free.length)];
    final r = _rand.nextDouble();
    final kind = r < .12
        ? _Kind.sparkle
        : r < .32
            ? _Kind.flower
            : _Kind.dust;
    final life = (1300 - progress * 600).round() +
        (kind == _Kind.flower ? 400 : 0) -
        (kind == _Kind.sparkle ? 300 : 0);
    _spots[cell] = _Spot(kind, now.add(Duration(milliseconds: life)));
  }

  void _tap(int cell) {
    if (!_running) return;
    final s = _spots[cell];
    if (s == null || s.hit) {
      _combo = 0;
      return;
    }
    s.hit = true;
    int pts;
    if (s.kind == _Kind.flower) {
      HapticFeedback.heavyImpact();
      pts = -20;
      _combo = 0;
      _misses++;
    } else {
      HapticFeedback.selectionClick();
      _combo++;
      _hits++;
      pts = (s.kind == _Kind.sparkle ? 30 : 10) + (_combo >= 5 ? 5 : 0);
    }
    setState(() {
      _score = max(0, _score + pts);
      _flash = pts > 0 ? '+$pts' : '$pts';
      _flashCell = cell;
      // Let the "hit" pop show briefly, then clear the cell.
      Future.delayed(const Duration(milliseconds: 180), () {
        if (mounted && _spots[cell] == s) setState(() => _spots.remove(cell));
      });
    });
  }

  Future<void> _end() async {
    _loop?.cancel();
    _running = false;
    _spots.clear();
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
        detail: '$_hits dust cleared · $_misses flowers tapped',
        newBest: newBest,
        onAgain: _start,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      game: _game,
      onRestart: _reset,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(children: [
          Text('Tap the dust 🌫️ and golden sparkles ✨. Leave the flowers 🌷!',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(fontSize: 13, color: Colors.white60)),
          const SizedBox(height: 14),
          Row(children: [
            GameStat(label: 'SCORE', value: '$_score'),
            const SizedBox(width: 10),
            GameStat(label: 'TIME', value: '${_left}s'),
            const SizedBox(width: 10),
            GameStat(label: 'COMBO', value: _combo >= 5 ? '🔥$_combo' : '$_combo'),
            const SizedBox(width: 10),
            GameStat(
                label: 'BEST', value: _best == 0 ? '—' : '$_best', gold: true),
          ]),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: _left / _length,
              minHeight: 5,
              color: _left <= 5 ? AppTheme.red : const Color(0xFF34D399),
              backgroundColor: Colors.white12,
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Stack(children: [
              GridView.builder(
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _cells,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12),
                itemBuilder: (_, i) => _cell(i),
              ),
              if (!_running)
                Positioned.fill(
                  child: Center(
                    child: ElevatedButton.icon(
                      onPressed: _start,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text('Start',
                          style: GoogleFonts.poppins(
                              fontSize: 18, fontWeight: FontWeight.w800)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.gold,
                        foregroundColor: AppTheme.navyDark,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 36, vertical: 16),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _cell(int i) {
    final s = _spots[i];
    final emoji = switch (s?.kind) {
      _Kind.dust => '🌫️',
      _Kind.sparkle => '✨',
      _Kind.flower => '🌷',
      null => '',
    };
    return GestureDetector(
      onTapDown: (_) => _tap(i),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .06),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Colors.white.withValues(alpha: .08)),
        ),
        child: Stack(alignment: Alignment.center, children: [
          AnimatedScale(
            scale: s == null
                ? 0
                : s.hit
                    ? 1.4
                    : 1,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOutBack,
            child: AnimatedOpacity(
              opacity: s?.hit == true ? 0 : 1,
              duration: const Duration(milliseconds: 180),
              child: Text(emoji, style: const TextStyle(fontSize: 46)),
            ),
          ),
          if (_flash != null && _flashCell == i)
            TweenAnimationBuilder<double>(
              key: ValueKey('$_score-$i'),
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 600),
              builder: (_, v, __) => Opacity(
                opacity: 1 - v,
                child: Transform.translate(
                  offset: Offset(0, -30 * v),
                  child: Text(_flash!,
                      style: GoogleFonts.poppins(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: _flash!.startsWith('-')
                              ? AppTheme.red
                              : AppTheme.gold)),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
