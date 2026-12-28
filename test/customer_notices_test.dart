import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tehcs_app/screens/announcements_admin.dart';
import 'package:tehcs_app/services/app_lock.dart';
import 'package:tehcs_app/services/customer_notices.dart';
import 'package:tehcs_app/widgets/customer_notification_bell.dart';

void main() {
  final joined = DateTime(2026, 1, 1, 9);
  late StreamController<List<CustomerNotice>> news;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    news = StreamController.broadcast();
  });

  CustomerNotice notice(String id, DateTime at) =>
      CustomerNotice(id: id, title: 'Title $id', body: 'Body $id', at: at);

  CustomerNotices login(DateTime at) => CustomerNotices(
      uid: 'u',
      firstName: 'Ama',
      accountCreated: joined,
      signedInAt: at,
      announcements: () => news.stream);

  test('first login says welcome, every later login says welcome back',
      () async {
    final first = login(joined);
    await first.start();
    expect(first.all.single.title, 'Welcome to TEHCS, Ama!');
    first.markAllRead();
    await pumpEventQueue();

    // Reopening the app without logging in again adds nothing.
    final reopened = login(joined);
    await reopened.start();
    expect(reopened.all, hasLength(1));
    expect(reopened.unread, 0);

    final second = login(joined.add(const Duration(hours: 2)));
    await second.start();
    expect(second.all, hasLength(2));
    expect(second.all.first.title, 'Welcome back, Ama!');
    expect(second.all.first.body, 'Good luck!');
    expect(second.unread, 1);
  });

  test('an old customer on a new phone is welcomed back', () async {
    final n = login(DateTime(2026, 6, 1));
    await n.start();
    expect(n.all.single.title, startsWith('Welcome back'));
  });

  test('announcements count as new once, and not from before joining',
      () async {
    final n = login(joined);
    await n.start();
    n.markAllRead();
    news.add([
      notice('new', joined.add(const Duration(days: 2))),
      notice('old', joined.subtract(const Duration(days: 2))),
    ]);
    await pumpEventQueue();
    expect(n.all, hasLength(3));
    expect(n.unread, 1);
    expect(n.takeNextBanner()?.id, 'new');
    expect(n.takeNextBanner(), isNull);
    expect(n.unread, 1); // a banner alone does not mark it read
    n.markAllRead();
    expect(n.unread, 0);
  });

  test('a loading problem keeps the welcome and can be retried', () async {
    final n = login(joined);
    await n.start();
    news.addError('denied');
    await pumpEventQueue();
    expect(n.failed, isTrue);
    expect(n.all, hasLength(1));
    n.listen();
    news.add([notice('a', joined.add(const Duration(days: 1)))]);
    await pumpEventQueue();
    expect(n.failed, isFalse);
    expect(n.all, hasLength(2));
  });

  for (final (width, scale) in [(411.0, 1.0), (320.0, 1.6)]) {
    Future<void> pump(WidgetTester tester, Widget home) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!),
        home: home,
      ));
    }

    testWidgets('banner drops down and the bell opens the list ($width)',
        (tester) async {
      final n = login(joined);
      await n.start();
      await pump(
          tester,
          Scaffold(
              appBar: AppBar(actions: [CustomerNotificationBell(notices: n)])));
      expect(find.text('Welcome to TEHCS, Ama!'), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Welcome to TEHCS, Ama!'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Welcome to TEHCS, Ama!'), findsNothing);

      // An announcement that arrives while the app is open.
      news.add([notice('a', joined.add(const Duration(days: 1)))]);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Title a'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pump(const Duration(seconds: 1));

      await tester.tap(find.byTooltip('2 new notifications'));
      await tester.pumpAndSettle();
      expect(find.text('Notifications'), findsOneWidget);
      expect(find.text('Title a'), findsOneWidget);
      expect(find.text('Welcome to TEHCS, Ama!'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Notifications'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpWidget(const SizedBox());
      n.dispose();
    });

    testWidgets('the admin confirms before sending or deleting ($width)',
        (tester) async {
      final sent = <String>[], deleted = <String>[];
      await pump(
          tester,
          Scaffold(
              body: AnnouncementsAdmin(
            send: (t, b) async => sent.add('$t|$b'),
            delete: (id) async => deleted.add(id),
            announcements: () => Stream.value([notice('x', joined)]),
          )));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send announcement'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a title.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(0), 'Holiday');
      await tester.enterText(
          find.byType(TextFormField).at(1), 'We are closed.');
      await tester.ensureVisible(find.text('Send announcement'));
      await tester.tap(find.text('Send announcement'));
      await tester.pumpAndSettle();
      expect(sent, isEmpty);
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      expect(sent, ['Holiday|We are closed.']);
      expect(find.text('Announcement sent.'), findsOneWidget);

      final bin = find.byTooltip('Delete Title x');
      await tester.scrollUntilVisible(bin, 100,
          scrollable: find.byType(Scrollable).first);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(bin);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(deleted, ['x']);
    });
  }

  testWidgets('no banner while the app is locked', (tester) async {
    AppLock.supportedForTesting = true;
    AppLock.lock();
    addTearDown(() {
      AppLock.unlock();
      AppLock.supportedForTesting = false;
    });
    final n = login(joined);
    await n.start();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: CustomerNotificationBell(notices: n))));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Good luck! We are happy to have you with us.'),
        findsNothing);
    AppLock.unlock();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Good luck! We are happy to have you with us.'),
        findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    n.dispose();
  });
}
