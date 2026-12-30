import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../theme/app_theme.dart';
import 'game_common.dart';
import 'quiz_questions.dart';

/// Home Care Quiz: 10 random questions on one topic, or on all of them.
/// 15 seconds each; 100 points per right answer plus 5 per second left.
class CareQuizScreen extends StatefulWidget {
  const CareQuizScreen({super.key});

  @override
  State<CareQuizScreen> createState() => _CareQuizScreenState();
}

class _CareQuizScreenState extends State<CareQuizScreen> {
  static const _game = careQuizGame;
  static const _count = 10;
  static const _perQ = 15;

  late List<QuizQuestion> _qs;
  QuizTopic? _topic; // null: a mix of every topic
  int _i = 0;
  int _score = 0;
  int _right = 0;
  int _left = _perQ;
  int? _picked;
  int _best = 0;
  bool _started = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _shuffle();
    _game.localBest().then((b) {
      if (mounted) setState(() => _best = b);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _shuffle() {
    _qs = pickQuestions(_count, topic: _topic);
  }

  void _restart() {
    _timer?.cancel();
    setState(() {
      _shuffle();
      _i = _score = _right = 0;
      _picked = null;
      _started = false;
      _left = _perQ;
    });
  }

  void _start() {
    _restart();
    setState(() => _started = true);
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    _left = _perQ;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _left--);
      if (_left <= 0) _answer(-1); // time up counts as wrong
    });
  }

  void _answer(int choice) {
    if (_picked != null) return;
    _timer?.cancel();
    final q = _qs[_i];
    final ok = choice == q.answer;
    ok ? HapticFeedback.mediumImpact() : HapticFeedback.heavyImpact();
    setState(() {
      _picked = choice;
      if (ok) {
        _right++;
        _score += 100 + max(0, _left) * 5;
      }
    });
  }

  void _next() {
    if (_i + 1 >= _qs.length) {
      _finish();
      return;
    }
    setState(() {
      _i++;
      _picked = null;
    });
    _startTimer();
  }

  Future<void> _finish() async {
    final score = _score;
    final newBest = await _game.submit(score);
    if (newBest) _best = score;
    if (!mounted) return;
    setState(() => _started = false);
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => GameOverDialog(
        game: _game,
        score: score,
        detail: '$_right of ${_qs.length} correct',
        newBest: newBest,
        onAgain: _start,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      game: _game,
      onRestart: _restart,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: _started
            ? SingleChildScrollView(child: _question())
            : _intro(),
      ),
    );
  }

  Widget _topicChip(QuizTopic? t) {
    final on = t == _topic;
    return ChoiceChip(
      label: Text(t?.label ?? 'All topics'),
      selected: on,
      showCheckmark: false,
      onSelected: (_) => setState(() => _topic = t),
      labelStyle: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: on ? AppTheme.navyDark : Colors.white),
      selectedColor: AppTheme.gold,
      backgroundColor: const Color(0xFF26345F),
      side: BorderSide.none,
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    );
  }

  Widget _intro() => Column(children: [
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              child: Column(children: [
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(colors: _game.colors),
                  ),
                  child: const Icon(Icons.quiz_rounded,
                      size: 50, color: Colors.white),
                ),
                const SizedBox(height: 18),
                Text('Home Care Quiz',
                    style: GoogleFonts.poppins(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: Colors.white)),
                const SizedBox(height: 8),
                Text(
                    '$_count questions, $_perQ seconds each.\n'
                    'Answer fast for bonus points!',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                        fontSize: 14, color: Colors.white70, height: 1.4)),
                const SizedBox(height: 22),
                Text('Choose a topic',
                    style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Colors.white)),
                const SizedBox(height: 10),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final t in [null, ...QuizTopic.values]) _topicChip(t),
                  ],
                ),
                if (_topic == QuizTopic.firstAid) ...[
                  const SizedBox(height: 16),
                  Text(
                      'This quiz does not replace first aid training. In an '
                      'emergency, call 112 in Ghana or 999 in the UK.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                          fontSize: 13, color: Colors.white70, height: 1.4)),
                ],
                if (_best > 0) ...[
                  const SizedBox(height: 16),
                  Text('Your best: $_best',
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w700, color: AppTheme.gold)),
                ],
              ]),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _start,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.gold,
              foregroundColor: AppTheme.navyDark,
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            child: Text('Start quiz',
                style: GoogleFonts.poppins(
                    fontSize: 17, fontWeight: FontWeight.w800)),
          ),
        ),
      ]);

  Widget _question() {
    final q = _qs[_i];
    final answered = _picked != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        GameStat(label: 'QUESTION', value: '${_i + 1}/${_qs.length}'),
        const SizedBox(width: 10),
        GameStat(label: 'SCORE', value: '$_score'),
        const SizedBox(width: 10),
        GameStat(label: 'TIME', value: answered ? '—' : '${_left}s'),
      ]),
      const SizedBox(height: 10),
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: answered ? 0 : _left / _perQ,
          minHeight: 5,
          color: _left <= 5 ? AppTheme.red : const Color(0xFF9B7BFF),
          backgroundColor: Colors.white12,
        ),
      ),
      const SizedBox(height: 22),
      Text(q.q,
          style: GoogleFonts.poppins(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              height: 1.3)),
      const SizedBox(height: 18),
      for (var o = 0; o < q.options.length; o++)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _option(q, o),
        ),
      if (answered) ...[
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .08),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(children: [
            const Icon(Icons.lightbulb_rounded, color: AppTheme.gold, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(q.tip,
                  style: GoogleFonts.inter(
                      fontSize: 13, color: Colors.white70, height: 1.35)),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: _next,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.gold,
            foregroundColor: AppTheme.navyDark,
            shape: const StadiumBorder(),
            padding: const EdgeInsets.symmetric(vertical: 15),
          ),
          child: Text(_i + 1 >= _qs.length ? 'See score' : 'Next question',
              style: GoogleFonts.poppins(
                  fontSize: 16, fontWeight: FontWeight.w800)),
        ),
      ],
    ]);
  }

  Widget _option(QuizQuestion q, int o) {
    final answered = _picked != null;
    final isRight = o == q.answer;
    final isPicked = o == _picked;
    final Color bg = !answered
        ? Colors.white.withValues(alpha: .07)
        : isRight
            ? const Color(0xFF16A34A)
            : isPicked
                ? AppTheme.red
                : Colors.white.withValues(alpha: .04);
    return GestureDetector(
      onTap: answered ? null : () => _answer(o),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: .1)),
        ),
        child: Row(children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: .12),
            ),
            child: Text(String.fromCharCode(65 + o),
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w800, color: Colors.white)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(q.options[o],
                style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Colors.white)),
          ),
          if (answered && isRight)
            const Icon(Icons.check_circle_rounded, color: Colors.white),
          if (answered && isPicked && !isRight)
            const Icon(Icons.cancel_rounded, color: Colors.white),
        ]),
      ),
    );
  }
}
