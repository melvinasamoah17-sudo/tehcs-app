import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tehcs_app/screens/services_screen.dart';

void main() {
  for (final (width, scale) in [(411.0, 1.0), (320.0, 1.0), (360.0, 1.6)]) {
    testWidgets('search box stays clear of the category names ($width x$scale)',
        (tester) async {
      tester.view.physicalSize = Size(width, 850);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 24);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const ServicesScreen(),
      ));
      await tester.pump(const Duration(seconds: 2));

      void expectClear() {
        final search = tester.getRect(find.byType(TextField).first);
        final tabs = tester.getRect(find.byType(TabBar));
        expect(search.bottom, lessThan(tabs.top));
      }

      expect(find.text('Store'), findsOneWidget);
      expectClear();
      expect(tester.getRect(find.text('SERVICES')).bottom,
          lessThan(tester.getRect(find.byType(TextField).first).top));

      // Part-way through scrolling, too.
      await tester.drag(find.byType(TabBarView), const Offset(0, -60));
      await tester.pump(const Duration(seconds: 1));
      if (find.byType(TextField).first.evaluate().isNotEmpty) expectClear();
    });
  }
}
