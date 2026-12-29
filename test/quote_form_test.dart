import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:tehcs_app/screens/construction/quote_sheet.dart';
import 'package:tehcs_app/screens/services_screen.dart';
import 'package:tehcs_app/services/quote_service.dart';
import 'package:tehcs_app/widgets/bottom_nav.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> open(WidgetTester tester,
      Future<QuoteResult> Function(QuoteRequest) send) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                builder: (_) => QuoteForm(send: send)),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('asks for a description instead of doing nothing',
      (tester) async {
    var calls = 0;
    await open(tester, (_) async {
      calls++;
      return QuoteResult.sent;
    });
    await tester.tap(find.text('Send quote request'));
    await tester.pump();
    expect(find.text('Tell us what work you need done.'), findsOneWidget);
    expect(calls, 0);
  });

  testWidgets('sends the details and closes', (tester) async {
    QuoteRequest? sent;
    await open(tester, (q) async {
      sent = q;
      return QuoteResult.sent;
    });
    await tester.enterText(find.byType(TextField).at(0), ' New roof ');
    await tester.enterText(find.byType(TextField).at(1), 'Accra');
    await tester.tap(find.text('Send quote request'));
    await tester.pumpAndSettle();
    expect(sent?.description, 'New roof');
    expect(sent?.address, 'Accra');
    expect(find.byType(QuoteForm), findsNothing);
  });

  testWidgets('shows why sending failed and keeps what was typed',
      (tester) async {
    await open(tester,
        (_) async => throw const QuoteException('Please call us.'));
    await tester.enterText(find.byType(TextField).at(0), 'New roof');
    await tester.tap(find.text('Send quote request'));
    await tester.pumpAndSettle();
    expect(find.text('Please call us.'), findsOneWidget);
    expect(find.text('New roof'), findsOneWidget);
  });

  testWidgets('navigation bar fits a small phone with large text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    int? tapped;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            bottomNavigationBar:
                BottomNav(currentIndex: 0, onTap: (i) => tapped = i))));
    await tester.tap(find.text('Account'));
    expect(tapped, 4);
    expect(tester.takeException(), isNull);
  });

  test('category counts come from the real service lists', () {
    expect(ServicesScreen.countFor('Cleaning'), 11);
    expect(ServicesScreen.countFor('Non-Medical'), greaterThan(20));
  });
}
