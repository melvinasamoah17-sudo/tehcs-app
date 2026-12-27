import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tehcs_app/services/session_control.dart';

void main() {
  final left = DateTime(2026, 1, 1, 12);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SessionTimeout.simulateAppClosed();
  });

  test('expires after the app was closed for 5 minutes', () async {
    await SessionTimeout.markLeft(now: left);
    SessionTimeout.simulateAppClosed();
    expect(
        await SessionTimeout.returnedTooLate(
            now: left.add(const Duration(minutes: 5))),
        isTrue);
  });

  test('stays signed in when reopened sooner', () async {
    await SessionTimeout.markLeft(now: left);
    SessionTimeout.simulateAppClosed();
    expect(
        await SessionTimeout.returnedTooLate(
            now: left.add(const Duration(minutes: 4, seconds: 59))),
        isFalse);
  });

  test('states reported on the way back in do not restart the clock',
      () async {
    await SessionTimeout.markLeft(now: left);
    final back = left.add(const Duration(minutes: 6));
    await SessionTimeout.markLeft(now: back);
    expect(await SessionTimeout.returnedTooLate(now: back), isTrue);
  });

  test('returning clears the saved time', () async {
    await SessionTimeout.markLeft(now: left);
    await SessionTimeout.returnedTooLate(now: left);
    SessionTimeout.simulateAppClosed();
    expect(
        await SessionTimeout.returnedTooLate(
            now: left.add(const Duration(days: 1))),
        isFalse);
  });

  test('first ever launch is not expired', () async {
    expect(await SessionTimeout.returnedTooLate(), isFalse);
  });
}
