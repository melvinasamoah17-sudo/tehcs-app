import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../theme/app_theme.dart';

/// One customer game: where its leaderboard lives and its local best score.
class GameInfo {
  final String id; // tidy | dust | quiz
  final String title;
  final String tagline;
  final IconData icon;
  final List<Color> colors;
  const GameInfo(this.id, this.title, this.tagline, this.icon, this.colors);

  /// Tidy Match keeps its original collection; newer games use
  /// leaderboards/{id}/scores. One doc per player holding their best score.
  CollectionReference<Map<String, dynamic>> get scores => id == 'tidy'
      ? FirebaseFirestore.instance.collection('game_scores')
      : FirebaseFirestore.instance
          .collection('leaderboards')
          .doc(id)
          .collection('scores');

  String get _bestKey => id == 'tidy' ? 'tidy_match_best' : 'game_best_$id';

  Future<int> localBest() async =>
      (await SharedPreferences.getInstance()).getInt(_bestKey) ?? 0;

  /// Saves the score locally and on the shared leaderboard.
  /// Returns true when it beats this phone's previous best.
  Future<bool> submit(int score) async {
    final prefs = await SharedPreferences.getInstance();
    final best = prefs.getInt(_bestKey) ?? 0;
    final newBest = score > best;
    if (newBest) await prefs.setInt(_bestKey, score);

    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final ref = scores.doc(user.uid);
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
        debugPrint('Score upload failed ($id): $e');
      }
    }
    return newBest;
  }

  void showLeaderboard(BuildContext context) => showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (_) => LeaderboardSheet(game: this),
      );
}

const tidyMatchGame = GameInfo('tidy', 'Tidy Match', 'Find the matching pairs',
    Icons.extension_rounded, [Color(0xFF2A3F7A), AppTheme.navy]);
const dustBusterGame = GameInfo('dust', 'Dust Buster',
    'Tap the dust, spare the flowers', Icons.cleaning_services_rounded,
    [Color(0xFF34D399), Color(0xFF0E8C7F)]);
const careQuizGame = GameInfo('quiz', 'Home Care Quiz',
    'Test your home & health know-how', Icons.quiz_rounded,
    [Color(0xFF9B7BFF), Color(0xFF6D4AFF)]);

const allGames = [tidyMatchGame, dustBusterGame, careQuizGame];

class LeaderboardSheet extends StatelessWidget {
  final GameInfo game;
  const LeaderboardSheet({super.key, required this.game});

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
            Expanded(
              child: Text('${game.title} · Top players',
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.navy)),
            ),
          ]),
          const SizedBox(height: 10),
          Flexible(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: game.scores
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

/// End-of-game card shared by all games.
class GameOverDialog extends StatelessWidget {
  final GameInfo game;
  final int score;
  final String detail;
  final bool newBest;
  final VoidCallback onAgain;
  const GameOverDialog({
    super.key,
    required this.game,
    required this.score,
    required this.detail,
    required this.newBest,
    required this.onAgain,
  });

  @override
  Widget build(BuildContext context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 18),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(
                newBest
                    ? Icons.emoji_events_rounded
                    : Icons.celebration_rounded,
                size: 56,
                color: AppTheme.gold),
            const SizedBox(height: 8),
            Text(newBest ? 'New best score!' : 'Well played!',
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
            Text(detail,
                textAlign: TextAlign.center,
                style:
                    GoogleFonts.inter(fontSize: 13, color: AppTheme.textMid)),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    game.showLeaderboard(context);
                  },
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
                  onPressed: () {
                    Navigator.pop(context);
                    onAgain();
                  },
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

/// Dark scaffold used by every game screen.
class GameScaffold extends StatelessWidget {
  final GameInfo game;
  final VoidCallback onRestart;
  final Widget child;
  const GameScaffold(
      {super.key,
      required this.game,
      required this.onRestart,
      required this.child});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.navyDark,
        appBar: AppBar(
          backgroundColor: AppTheme.navyDark,
          foregroundColor: Colors.white,
          elevation: 0,
          title: Text(game.title,
              style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w800, color: Colors.white)),
          actions: [
            IconButton(
              tooltip: 'Leaderboard',
              icon:
                  const Icon(Icons.emoji_events_rounded, color: AppTheme.gold),
              onPressed: () => game.showLeaderboard(context),
            ),
            IconButton(
              tooltip: 'New game',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: onRestart,
            ),
          ],
        ),
        body: SafeArea(child: child),
      );
}

class GameStat extends StatelessWidget {
  final String label, value;
  final bool gold;
  const GameStat(
      {super.key, required this.label, required this.value, this.gold = false});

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
