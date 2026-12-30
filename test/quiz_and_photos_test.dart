import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tehcs_app/screens/game/care_quiz_screen.dart';
import 'package:tehcs_app/screens/game/quiz_questions.dart';
import 'package:tehcs_app/widgets/service_photos.dart';

void main() {
  test('every question is complete and asked only once', () {
    for (final q in quizBank) {
      expect(q.options.toSet(), hasLength(4), reason: q.q);
      expect(q.answer, inInclusiveRange(0, 3), reason: q.q);
      expect(q.tip, isNotEmpty, reason: q.q);
    }
    expect({for (final q in quizBank) q.q}, hasLength(quizBank.length));
  });

  test('each topic fills a round and keeps the right answer', () {
    final byText = {for (final q in quizBank) q.q: q};
    for (final topic in [null, ...QuizTopic.values]) {
      for (var seed = 0; seed < 20; seed++) {
        final round = pickQuestions(10, topic: topic, random: Random(seed));
        expect({for (final q in round) q.q}, hasLength(10));
        for (final q in round) {
          final original = byText[q.q]!;
          expect(q.options[q.answer], original.options[original.answer]);
          if (topic != null) expect(q.topic, topic);
        }
      }
    }
  });

  test('every service picture exists', () {
    for (final s in servicesWithPhotos) {
      expect(File(servicePhoto(s)!).existsSync(), isTrue, reason: s);
    }
    expect(servicePhoto('Roofing'), isNull);
  });

  testWidgets('choosing First aid starts a first aid round', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: CareQuizScreen()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('First aid'));
    await tester.tap(find.text('First aid'));
    await tester.pumpAndSettle();
    expect(find.textContaining('call 112 in Ghana'), findsOneWidget);
    await tester.tap(find.text('Start quiz'));
    await tester.pump();
    final asked = quizBank.where((q) => find.text(q.q).evaluate().isNotEmpty);
    expect(asked.single.topic, QuizTopic.firstAid);
    await tester.pumpWidget(const SizedBox());
  });
}
