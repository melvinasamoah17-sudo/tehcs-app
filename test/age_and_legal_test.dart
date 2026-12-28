import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:tehcs_app/screens/auth/age_check_screen.dart';
import 'package:tehcs_app/screens/auth/register_screen.dart';
import 'package:tehcs_app/services/age_check.dart';
import 'package:tehcs_app/widgets/legal_links.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('18 counts from the birthday itself', () {
    final dob = DateTime(2008, 6, 15);
    expect(isOldEnough(dob, today: DateTime(2026, 6, 14, 23, 59)), isFalse);
    expect(isOldEnough(dob, today: DateTime(2026, 6, 15)), isTrue);
    // Born 29 February: 18 on 1 March when there is no 29th.
    final leap = DateTime(2008, 2, 29);
    expect(isOldEnough(leap, today: DateTime(2026, 2, 28)), isFalse);
    expect(isOldEnough(leap, today: DateTime(2026, 3, 1)), isTrue);
  });

  test('dates of birth are read strictly', () {
    expect(parseDob('05/03/1990'), DateTime(1990, 3, 5));
    expect(parseDob(formatDob(DateTime(2001, 12, 9))), DateTime(2001, 12, 9));
    for (final bad in ['', '31/02/1990', '1990-03-05', 'abc']) {
      expect(parseDob(bad), isNull, reason: bad);
    }
  });

  Future<void> size(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// Types a date into the open date picker.
  Future<void> enterDate(WidgetTester tester, DateTime d) async {
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.descendant(
            of: find.byType(Dialog), matching: find.byType(TextField)),
        '${d.month}/${d.day}/${d.year}');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  group('new Google, Apple or phone customer', () {
    late List<String> calls;
    Future<void> open(WidgetTester tester, {bool failDiscard = false}) async {
      calls = [];
      await size(tester);
      await tester.pumpWidget(MaterialApp(
        home: AgeCheckScreen(
          accept: (dob) async {
            calls.add('saved $dob');
            return const Scaffold(body: Text('home page'));
          },
          discard: () async {
            calls.add('removed');
            if (failDiscard) throw Exception('offline');
          },
        ),
      ));
    }

    testWidgets('must give a date', (tester) async {
      await open(tester);
      await tester.tap(find.text('Continue'));
      await tester.pump();
      expect(find.text('Please choose your date of birth.'), findsOneWidget);
      expect(calls, isEmpty);
    });

    testWidgets('under 18: account removed, nothing saved', (tester) async {
      await open(tester);
      await tester.tap(find.text('Choose date'));
      await tester.pumpAndSettle();
      await enterDate(tester, DateTime(DateTime.now().year - 10, 1, 5));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(calls, ['removed']);
      expect(find.text(kTooYoungMessage), findsOneWidget);
      expect(find.text('home page'), findsNothing);
    });

    testWidgets('under 18 while offline: still not let in', (tester) async {
      await open(tester, failDiscard: true);
      await tester.tap(find.text('Choose date'));
      await tester.pumpAndSettle();
      await enterDate(tester, DateTime(DateTime.now().year - 10, 1, 5));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Something went wrong'), findsOneWidget);
      expect(find.text(kTooYoungMessage), findsNothing);
      expect(find.text('home page'), findsNothing);
    });

    testWidgets('an adult goes on to the app', (tester) async {
      await open(tester);
      await tester.tap(find.text('Choose date'));
      await tester.pumpAndSettle();
      await enterDate(tester, DateTime(1990, 3, 5));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(calls, ['saved 05/03/1990']);
      expect(find.text('home page'), findsOneWidget);
    });
  });

  testWidgets('both legal names open the right page', (tester) async {
    final opened = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: LegalText(
        prefix: 'I agree to the',
        style: const TextStyle(),
        linkColor: Colors.blue,
        open: (_, url) async => opened.add(url),
      ),
    ));
    final spans = <TextSpan>[];
    tester.widget<RichText>(find.byType(RichText)).text.visitChildren((s) {
      if (s is TextSpan && s.recognizer != null) spans.add(s);
      return true;
    });
    for (final s in spans) {
      (s.recognizer! as TapGestureRecognizer).onTap!();
    }
    expect(spans.map((s) => s.text), ['Terms of Service', 'Privacy Policy']);
    expect(opened, [kTermsUrl, kPrivacyUrl]);
  });

  testWidgets('sign-up asks for age before anything else', (tester) async {
    await size(tester);
    await tester.pumpWidget(const MaterialApp(home: RegisterScreen()));
    await tester.pump(const Duration(seconds: 1));

    Future<void> press(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(f, warnIfMissed: false); // the field ignores taps itself
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
    }

    final google = find.textContaining('Google');
    await press(google);
    expect(find.text('Please choose your date of birth.'), findsOneWidget);

    await press(find.byIcon(Icons.cake_outlined));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(
        find.descendant(
            of: find.byType(Dialog), matching: find.byType(TextField)),
        '1/5/${DateTime.now().year - 10}');
    await tester.tap(find.text('OK'));
    await tester.pump(const Duration(seconds: 1));

    await press(google);
    expect(find.text(kTooYoungMessage), findsOneWidget);
    // The message is on screen, not hidden above.
    expect(tester.getTopLeft(find.text(kTooYoungMessage)).dy, greaterThan(0));
  });
}
