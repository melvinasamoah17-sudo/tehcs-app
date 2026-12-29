import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tehcs_app/screens/booking_screen.dart';
import 'package:tehcs_app/screens/delivery/delivery_home_screen.dart';
import 'package:tehcs_app/screens/fashion/fashion_home_screen.dart';
import 'package:tehcs_app/theme/app_theme.dart';
import 'package:tehcs_app/theme/dash_theme.dart';
import 'package:tehcs_app/widgets/dashboard_widgets.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ThemeController.customerSession.value = false;
    ThemeController.customerDark.value = false;
    ThemeController.staffSession.value = false;
    ThemeController.darkPreferred.value = false;
  });

  double contrast(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
  }

  test('customers and staff keep separate choices', () async {
    ThemeController.customerSession.value = true;
    await ThemeController.toggle();
    expect(ThemeController.isDark, isTrue);
    expect(ThemeController.darkPreferred.value, isFalse);
    // Signed out: the sign-in screens are always day.
    ThemeController.customerSession.value = false;
    expect(ThemeController.isDark, isFalse);
    ThemeController.staffSession.value = true;
    expect(ThemeController.isDark, isFalse);
    // Remembered when the app opens again.
    ThemeController.customerDark.value = false;
    await ThemeController.load();
    expect(ThemeController.customerDark.value, isTrue);
  });

  test('text is readable day and night', () {
    ThemeController.customerSession.value = true;
    for (final night in [false, true]) {
      ThemeController.customerDark.value = night;
      for (final back in [Dash.page, Dash.plain, Dash.card, Dash.light]) {
        for (final (name, c) in [
          ('text', Dash.text),
          ('textMid', Dash.textMid),
          ('accent', Dash.accent),
          ('blue', Dash.blue),
          if (night) ('red', Dash.red),
          if (night) ('gold', Dash.gold),
          ('green', Dash.green),
        ]) {
          expect(contrast(c, back), greaterThan(4.4),
              reason: '$name night=$night');
        }
      }
      expect(contrast(Colors.white, Dash.fill), greaterThan(4.5));
      expect(contrast(Colors.white, Dash.panel), greaterThan(4.5));
    }
  });

  testWidgets('the switch turns every screen dark and back', (tester) async {
    ThemeController.customerSession.value = true;
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Widget page = const Scaffold(body: NightModeSwitch());
    late StateSetter set;
    await tester.pumpWidget(StatefulBuilder(builder: (_, s) {
      set = s;
      return ListenableBuilder(
        listenable: ThemeController.changes,
        builder: (_, __) => MaterialApp(
            theme: AppTheme.theme,
            darkTheme: AppTheme.dark,
            themeMode:
                ThemeController.isDark ? ThemeMode.dark : ThemeMode.light,
            home: page),
      );
    }));
    await tester.tap(find.text('Night mode'));
    await tester.pumpAndSettle();
    expect(ThemeController.isDark, isTrue);

    Color? back() =>
        tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor;
    for (final (p, dark) in const <(Widget, bool)>[
      (DeliveryHomeScreen(), true),
      (
        BookingScreen(
            service: 'Food & Restaurant Pickup',
            icon: '🍔',
            category: 'Delivery'),
        true
      ),
      (FashionHomeScreen(), false),
    ]) {
      set(() => page = p);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(back()!.computeLuminance() < .1, dark, reason: '$p');
      expect(tester.takeException(), isNull);
    }
    set(() => page = const Scaffold(body: NightModeSwitch()));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(ThemeController.isDark, isFalse);
  });
}
