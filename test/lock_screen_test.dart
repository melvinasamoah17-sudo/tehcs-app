import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tehcs_app/screens/auth/lock_screen.dart';
import 'package:tehcs_app/services/app_lock.dart';
import 'package:tehcs_app/services/call_service.dart';

void main() {
  setUp(() => AppLock.supportedForTesting = true);
  tearDown(() {
    AppLock.unlock();
    CallService.inCall = false;
  });

  Widget screen(Future<bool> Function() check, {VoidCallback? onSignOut}) =>
      MaterialApp(
          home: LockScreen(
              authenticate: check, onSignOut: () async => onSignOut?.call()));

  testWidgets('a passed check unlocks', (tester) async {
    AppLock.lock();
    await tester.pumpWidget(screen(() async => true));
    await tester.pump();
    expect(AppLock.locked.value, isTrue);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
    expect(AppLock.locked.value, isFalse);
  });

  testWidgets('a failed check stays locked and can be retried',
      (tester) async {
    var tries = 0;
    AppLock.lock();
    await tester.pumpWidget(screen(() async {
      tries++;
      return false;
    }));
    await tester.pumpAndSettle();
    expect(AppLock.locked.value, isTrue);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(tries, 2);
    expect(AppLock.locked.value, isTrue);
  });

  testWidgets('password option signs out', (tester) async {
    var signedOut = false;
    await tester.pumpWidget(
        screen(() async => false, onSignOut: () => signedOut = true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in with password instead'));
    await tester.pump();
    expect(signedOut, isTrue);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(screen(() async => false));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the gate keeps the screen beneath and steps aside for calls',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      builder: (_, child) =>
          AppLockGate(onSignOut: () async {}, child: child!),
      home: const Scaffold(body: TextField()),
    ));
    await tester.enterText(find.byType(TextField), 'draft');
    AppLock.lock();
    await tester.pump();
    expect(find.byType(LockScreen), findsOneWidget);
    CallService.inCall = true;
    await tester.pump();
    expect(find.byType(LockScreen), findsNothing);
    CallService.inCall = false;
    await tester.pump();
    expect(find.byType(LockScreen), findsOneWidget);
    AppLock.unlock();
    await tester.pump();
    expect(find.byType(LockScreen), findsNothing);
    expect(find.text('draft'), findsOneWidget);
  });

  test('phones without a screen lock are never locked', () {
    AppLock.supportedForTesting = false;
    AppLock.lock();
    expect(AppLock.locked.value, isFalse);
  });
}
