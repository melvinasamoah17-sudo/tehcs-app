import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../theme/app_theme.dart';
import 'care_quiz_screen.dart';
import 'dust_buster_screen.dart';
import 'game_common.dart';
import 'tidy_match_screen.dart';

Widget gameScreenFor(GameInfo g) => switch (g.id) {
      'dust' => const DustBusterScreen(),
      'quiz' => const CareQuizScreen(),
      _ => const TidyMatchScreen(),
    };

Future<void> openGame(BuildContext context, GameInfo g) => Navigator.push(
    context, MaterialPageRoute(builder: (_) => gameScreenFor(g)));

/// All customer games with each one's best score on this phone.
class GamesHubScreen extends StatefulWidget {
  const GamesHubScreen({super.key});

  @override
  State<GamesHubScreen> createState() => _GamesHubScreenState();
}

class _GamesHubScreenState extends State<GamesHubScreen> {
  final Map<String, int> _best = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    for (final g in allGames) {
      _best[g.id] = await g.localBest();
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.navyDark,
      appBar: AppBar(
        backgroundColor: AppTheme.navyDark,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text('Play & relax',
            style: GoogleFonts.poppins(
                fontWeight: FontWeight.w800, color: Colors.white)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Text('Take a break and climb the leaderboards.',
              style: GoogleFonts.inter(fontSize: 14, color: Colors.white60)),
          const SizedBox(height: 16),
          for (final g in allGames)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: GestureDetector(
                onTap: () async {
                  await openGame(context, g);
                  _load(); // refresh best scores
                },
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: g.colors),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Row(children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .18),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(g.icon, color: Colors.white, size: 30),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(g.title,
                                style: GoogleFonts.poppins(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white)),
                            Text(g.tagline,
                                style: GoogleFonts.inter(
                                    fontSize: 12.5, color: Colors.white70)),
                            const SizedBox(height: 6),
                            Text(
                                (_best[g.id] ?? 0) > 0
                                    ? 'Your best: ${_best[g.id]}'
                                    : 'Not played yet',
                                style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.gold)),
                          ]),
                    ),
                    Column(children: [
                      IconButton(
                        tooltip: 'Leaderboard',
                        onPressed: () => g.showLeaderboard(context),
                        icon: const Icon(Icons.emoji_events_rounded,
                            color: Colors.white),
                      ),
                      const Icon(Icons.play_circle_fill_rounded,
                          color: Colors.white, size: 30),
                    ]),
                  ]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
