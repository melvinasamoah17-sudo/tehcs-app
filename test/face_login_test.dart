import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tehcs_app/services/face_login.dart';
import 'package:tehcs_app/widgets/face_scan.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('nothing is saved at first', () async {
    expect(await FaceLogin.load(), isNull);
  });

  test('saves and clears a password login', () async {
    expect(
        await FaceLogin.save(const SavedLogin.password('ama@x.com', 'p"w')),
        isTrue);
    final saved = await FaceLogin.load();
    expect(saved?.email, 'ama@x.com');
    expect(saved?.password, 'p"w');
    await FaceLogin.clear();
    expect(await FaceLogin.load(), isNull);
  });

  test('a Google login replaces a password login', () async {
    await FaceLogin.save(const SavedLogin.password('ama@x.com', 'pw'));
    await FaceLogin.save(const SavedLogin.google('kofi@x.com'));
    final saved = await FaceLogin.load();
    expect(saved?.email, 'kofi@x.com');
    expect(saved?.isGoogle, isTrue);
  });

  test('a login left over from an earlier install is ignored', () async {
    await FaceLogin.save(const SavedLogin.password('ama@x.com', 'pw'));
    (await SharedPreferences.getInstance()).clear();
    expect(await FaceLogin.load(), isNull);
  });

  test('masks the email', () {
    expect(const SavedLogin.google('melody@x.com').maskedEmail, 'me•••@x.com');
    expect(const SavedLogin.google('ab@x.com').maskedEmail, 'a•••@x.com');
  });

  testWidgets('scan card can be cancelled only while scanning',
      (tester) async {
    final phase = ValueNotifier(FaceScanPhase.scanning);
    var cancelled = 0;
    await tester.pumpWidget(MaterialApp(
        home: FaceScanDialog(phase: phase, onCancel: () => cancelled++)));
    await tester.tap(find.text('Cancel'));
    expect(cancelled, 1);
    phase.value = FaceScanPhase.processing;
    await tester.pump();
    expect(find.text('Signing in'), findsOneWidget);
    await tester.tap(find.text('Cancel'), warnIfMissed: false);
    expect(cancelled, 1);
  });
}
