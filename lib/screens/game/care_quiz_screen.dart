import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../theme/app_theme.dart';
import 'game_common.dart';

/// Home Care Quiz: 10 random questions on home safety, cleaning and health.
/// 15 seconds each; 100 points per right answer plus 5 per second left.
class CareQuizScreen extends StatefulWidget {
  const CareQuizScreen({super.key});

  @override
  State<CareQuizScreen> createState() => _CareQuizScreenState();
}

class _Q {
  final String q;
  final List<String> options;
  final int answer; // index into options
  final String tip;
  const _Q(this.q, this.options, this.answer, this.tip);
}

const _bank = [
  _Q('How long should you wash your hands with soap?',
      ['5 seconds', '10 seconds', 'At least 20 seconds', 'Just a quick rinse'], 2,
      'Scrubbing for 20 seconds removes far more germs.'),
  _Q('A pan of cooking oil catches fire. What should you do?',
      ['Pour water on it', 'Turn off the heat and cover it', 'Carry it outside', 'Fan the flames'], 1,
      'Never use water on an oil fire — cover it and turn off the heat.'),
  _Q('What is a normal resting heart rate for an adult?',
      ['30–50 bpm', '60–100 bpm', '120–150 bpm', '160–200 bpm'], 1,
      'Between 60 and 100 beats per minute is normal at rest.'),
  _Q('What is normal body temperature?',
      ['About 32°C', 'About 35°C', 'About 37°C', 'About 40°C'], 2,
      'Around 37°C; 38°C or more is usually a fever.'),
  _Q('How often should you test a smoke alarm?',
      ['Once a month', 'Once a year', 'Every 5 years', 'Never'], 0,
      'Press the test button monthly so you know it works.'),
  _Q('Which two cleaning products must NEVER be mixed?',
      ['Soap and water', 'Bleach and ammonia', 'Vinegar and water', 'Baking soda and water'], 1,
      'Bleach and ammonia make a toxic gas.'),
  _Q('The recovery position is for someone who is…',
      ['Awake and talking', 'Unconscious but breathing', 'Not breathing', 'Just tired'], 1,
      'It keeps the airway clear. If they are not breathing, start CPR.'),
  _Q('A “use by” date on food is about…',
      ['Taste', 'Colour', 'Safety', 'Price'], 2,
      '“Best before” is about quality; “use by” is about safety.'),
  _Q('What temperature should a fridge be?',
      ['5°C or below', '10°C', '15°C', 'Room temperature'], 0,
      'Keeping it at 5°C or colder slows bacteria growth.'),
  _Q('How fast should chest compressions be during adult CPR?',
      ['20–40 per minute', '50–70 per minute', '100–120 per minute', '200 per minute'], 2,
      'Push hard and fast: 100–120 compressions a minute.'),
  _Q('What does a carbon monoxide alarm warn you about?',
      ['Smoke', 'A poisonous gas you cannot see or smell', 'High humidity', 'A gas leak smell'], 1,
      'Carbon monoxide is invisible and odourless — alarms save lives.'),
  _Q('Where is the best place to keep medicines?',
      ['On a sunny windowsill', 'In the bathroom', 'Cool, dry and out of children’s reach', 'In the car'], 2,
      'Heat and damp can spoil medicines; keep them locked away from children.'),
  _Q('How much sleep do most adults need each night?',
      ['3–4 hours', '5–6 hours', '7–9 hours', '11–12 hours'], 2,
      'Most adults do best with 7 to 9 hours.'),
  _Q('Which household item helps remove limescale?',
      ['White vinegar', 'Cooking oil', 'Sugar', 'Salt water'], 0,
      'Vinegar’s acid dissolves limescale on taps and kettles.'),
  _Q('Which cloth gives streak-free windows?',
      ['Paper towel', 'Microfibre cloth', 'Old wool jumper', 'Sponge scourer'], 1,
      'Microfibre traps dirt and leaves no lint.'),
  _Q('After cutting raw meat, how should you clean the chopping board?',
      ['Wipe with a dry cloth', 'Rinse in cold water', 'Hot soapy water', 'Leave it to dry'], 2,
      'Hot soapy water stops raw-meat germs spreading.'),
  _Q('How often should someone confined to bed be repositioned?',
      ['Every 2 hours or so', 'Once a day', 'Once a week', 'Never'], 0,
      'Regular turning helps prevent pressure sores.'),
  _Q('What is the national emergency number in Ghana?',
      ['999', '112', '911', '000'], 1,
      'Dial 112 in Ghana for emergencies.'),
  _Q('What is the emergency number in the UK?',
      ['999', '111', '101', '119'], 0,
      'Call 999 in an emergency; 111 is for urgent non-emergency advice.'),
  _Q('Roughly how many glasses of fluid a day are recommended for adults?',
      ['1–2', '6–8', '15–20', '25 or more'], 1,
      'About 6 to 8 glasses a day; more in hot weather.'),
];

class _CareQuizScreenState extends State<CareQuizScreen> {
  static const _game = careQuizGame;
  static const _count = 10;
  static const _perQ = 15;

  late List<_Q> _qs;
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
    _qs = ([..._bank]..shuffle(Random())).take(_count).toList();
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

  Widget _intro() => Column(children: [
        const Spacer(),
        Container(
          width: 110,
          height: 110,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(colors: _game.colors),
          ),
          child: const Icon(Icons.quiz_rounded, size: 56, color: Colors.white),
        ),
        const SizedBox(height: 20),
        Text('Home Care Quiz',
            style: GoogleFonts.poppins(
                fontSize: 26, fontWeight: FontWeight.w800, color: Colors.white)),
        const SizedBox(height: 8),
        Text(
            '$_count questions on home safety, cleaning and health.\n'
            '$_perQ seconds each — answer fast for bonus points!',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
                fontSize: 14, color: Colors.white70, height: 1.4)),
        const SizedBox(height: 14),
        if (_best > 0)
          Text('Your best: $_best',
              style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w700, color: AppTheme.gold)),
        const Spacer(),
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

  Widget _option(_Q q, int o) {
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
