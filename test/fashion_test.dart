import 'dart:typed_data';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tehcs_app/screens/fashion/fashion_basket_screen.dart';
import 'package:tehcs_app/screens/fashion/fashion_home_screen.dart';
import 'package:tehcs_app/screens/fashion/fashion_manage.dart';
import 'package:tehcs_app/screens/fashion/fashion_orders_screen.dart';
import 'package:tehcs_app/screens/fashion/fashion_product_screen.dart';
import 'package:tehcs_app/screens/fashion/fashion_seller_screen.dart';
import 'package:tehcs_app/services/fashion_service.dart';
import 'package:tehcs_app/services/region_service.dart';
import 'package:tehcs_app/widgets/tell_customer.dart';

const _dress = FashionProduct(
  name: 'Ankara dress',
  description: 'Bright cotton dress.',
  category: "Women's Fashion",
  priceGhs: 250,
  priceGbp: 30,
  images: ['https://example.com/a.jpg', 'https://example.com/b.jpg'],
  variants: [
    FashionVariant(size: 'M', colour: 'Red', qty: 3),
    FashionVariant(size: 'L', colour: 'Red', qty: 0),
    FashionVariant(size: 'L', colour: 'Blue', qty: 1),
  ],
);
const _wig = FashionProduct(
  name: 'Curly wig',
  category: 'Wigs and Hair Extensions',
  vendorId: 'ama',
  vendorName: 'Ama Styles',
  priceGhs: 400,
  variants: [FashionVariant(qty: 5)],
);
const _suit = FashionProduct(
  name: 'Made to measure suit with a very long name for a small phone',
  category: 'Tailoring and Custom Wear',
  variants: [FashionVariant()],
);

const _details = (
  name: 'Efua',
  phone: '0241234567',
  delivery: true,
  address: '1 High Street',
  payment: 'MTN MoMo',
  note: ''
);

/// Gives up after a few seconds when a loading circle never stops.
Future<void> settle(WidgetTester t) async {
  await t.pumpAndSettle(const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate, const Duration(seconds: 8));
}

void main() {
  late FakeFirebaseFirestore db;
  late FashionService shop;
  late FashionBasket basket;
  late String user;
  late List<String> deleted;
  late Map<String, FashionProduct> byName;

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    RegionService.notifier.value = AppRegion.ghana;
    db = FakeFirebaseFirestore();
    user = 'efua';
    deleted = [];
    var photo = 0;
    shop = FashionService(
        db: db,
        uid: () => user,
        email: () => '$user@example.com',
        upload: (path, _) async {
          expect(path, startsWith('fashion/$user/'));
          return 'https://example.com/new${photo++}.jpg';
        },
        deletePhoto: (u) async => deleted.add(u));
    basket = FashionBasket();
    for (final p in [_dress, _wig, _suit]) {
      await shop.saveProduct(p);
    }
    byName = {for (final p in await shop.load()) p.name: p};
  });

  FashionLine line(String name, String size, String colour, int qty) {
    final p = byName[name]!;
    return (product: p, variant: p.variant(size, colour)!, qty: qty);
  }

  Future<FashionOrder> read(String id) async {
    // The pretend database writes a moment after a transaction ends.
    await Future<void>.delayed(const Duration(milliseconds: 5));
    return (await shop.order(id).first)!;
  }

  Future<int?> stock(String name, String size, String colour) async =>
      (await shop.load())
          .firstWhere((p) => p.name == name)
          .variant(size, colour)!
          .qty;

  test('every category has products saved and read back the same', () {
    expect(fashionCategories, hasLength(6));
    expect(byName['Ankara dress']!.toMap(), _dress.toMap());
    expect(byName.values.last.onRequest || byName.values.first.onRequest,
        isNotNull);
  });

  test('one order per seller, with stock moving only when confirmed', () async {
    final ids = await shop.placeOrders(
        [line('Ankara dress', 'M', 'Red', 2), line('Curly wig', '', '', 1)],
        _details,
        AppRegion.ghana);
    expect(ids, hasLength(2));
    final orders = [for (final id in ids) await read(id)];
    var mine = orders.firstWhere((o) => o.vendorId == '');
    final theirs = orders.firstWhere((o) => o.vendorId == 'ama');
    expect([mine.itemsTotal, theirs.itemsTotal], [500, 400]);
    expect([mine.vendorName, theirs.vendorName], ['TEHCS', 'Ama Styles']);
    expect([mine.status, mine.currency, mine.ref.length], ['placed', 'GHS', 6]);
    expect(await stock('Ankara dress', 'M', 'Red'), 3);

    await shop.setStatus(mine, 'confirmed', deliveryFee: 20, payInfo: 'MoMo 1');
    expect(await stock('Ankara dress', 'M', 'Red'), 1);
    expect(await stock('Ankara dress', 'L', 'Blue'), 1);
    // The old copy can't be confirmed twice.
    await expectLater(
        shop.setStatus(mine, 'confirmed'), throwsA(isA<FashionException>()));
    expect(await stock('Ankara dress', 'M', 'Red'), 1);

    mine = await read(mine.id);
    expect([mine.total, mine.payInfo, mine.next], [520, 'MoMo 1', 'packed']);
    // Steps can't be skipped.
    await expectLater(
        shop.setStatus(mine, 'completed'), throwsA(isA<FashionException>()));

    await shop.setStatus(mine, 'cancelled');
    expect(await stock('Ankara dress', 'M', 'Red'), 3);
    // Cancelling before confirming gives nothing back.
    await shop.setStatus(theirs, 'cancelled');
    expect(await stock('Curly wig', '', ''), 5);
  });

  test('delivery and collection have their own steps', () async {
    for (final (delivery, steps) in [
      (true, ['confirmed', 'packed', 'on_the_way', 'completed']),
      (false, ['confirmed', 'ready', 'completed'])
    ]) {
      final id = (await shop.placeOrders([
        line('Curly wig', '', '', 1)
      ], (
        name: 'Efua',
        phone: '024',
        delivery: delivery,
        address: '1 High Street',
        payment: 'Bank transfer',
        note: ''
      ), AppRegion.ghana))
          .single;
      expect((await read(id)).address, delivery ? '1 High Street' : '');
      for (final s in steps) {
        final o = await read(id);
        expect(o.next, s);
        if (s == steps[1]) {
          // A seller sends nothing before TEHCS has the money.
          await expectLater(
              shop.setStatus(o, s),
              throwsA(isA<FashionException>()
                  .having((e) => e.message, 'message', contains('payment'))));
          await shop.setPaid(o, true);
        }
        await shop.setStatus(o, s);
      }
      final o = await read(id);
      expect([o.next, o.open, o.statusName],
          [null, false, delivery ? 'Delivered' : 'Collected']);
      expect(o.steps.every((s) => o.reached(s) != null), isTrue);
      expect(o.owedToSeller, isTrue);
      await shop.setSellerPaid(o, true);
      expect((await read(id)).owedToSeller, isFalse);
    }
  });

  test('sellers never get cash, TEHCS does', () async {
    const cash = (
      name: 'Efua',
      phone: '024',
      delivery: false,
      address: '',
      payment: 'Cash on collection',
      note: ''
    );
    await expectLater(
        shop.placeOrders([line('Curly wig', '', '', 1)], cash, AppRegion.ghana),
        throwsA(isA<FashionException>()));
    expect(
        await shop.placeOrders(
            [line('Ankara dress', 'M', 'Red', 1)], cash, AppRegion.ghana),
        hasLength(1));
  });

  test('old prices, missing stock and removed products are refused', () async {
    Future<void> refused(FashionLine l, String text,
            [AppRegion? r]) =>
        expectLater(
            shop.placeOrders([l], _details, r ?? AppRegion.ghana),
            throwsA(isA<FashionException>()
                .having((e) => e.message, 'message', contains(text))));
    final dress = line('Ankara dress', 'M', 'Red', 1);
    await refused(line('Ankara dress', 'M', 'Red', 4), 'Only 3');
    await refused(line('Ankara dress', 'L', 'Red', 1), 'sold out');
    await refused(
        line('Curly wig', '', '', 1), 'no longer for sale', AppRegion.uk);
    final ref = db.collection('fashion_products').doc(dress.product.id);
    await ref.update({'priceGhs': 300});
    await refused(dress, 'changed to GH₵ 300.00');
    await ref.update({'active': false});
    await refused(dress, 'no longer for sale');
    expect((await db.collection('fashion_orders').get()).docs, isEmpty);
  });

  test('confirming needs enough stock, and warns about odd prices', () async {
    final ids = [
      for (var i = 0; i < 2; i++)
        ...await shop.placeOrders(
            [line('Ankara dress', 'L', 'Blue', 1)], _details, AppRegion.ghana)
    ];
    expect(await shop.priceWarnings(await read(ids.first)), isEmpty);
    await shop.setStatus(await read(ids.first), 'confirmed');
    await expectLater(
        shop.setStatus(await read(ids.last), 'confirmed'),
        throwsA(isA<FashionException>()
            .having((e) => e.message, 'message', contains('Not enough'))));
    expect((await read(ids.last)).status, 'placed');
    await db
        .collection('fashion_orders')
        .doc(ids.last)
        .update({'itemsTotal': 1});
    expect(await shop.priceWarnings(await read(ids.last)), hasLength(1));
  });

  test('photos are added and removed with the product', () async {
    final p = byName['Ankara dress']!;
    await shop.saveProduct(
        FashionProduct(
            id: p.id,
            name: p.name,
            category: p.category,
            priceGhs: 1,
            images: [p.images.last],
            variants: p.variants),
        newPhotos: [Uint8List(1)],
        removed: [p.images.first]);
    expect(deleted, [p.images.first]);
    final now = (await shop.load()).firstWhere((x) => x.id == p.id);
    expect(now.images, [p.images.last, 'https://example.com/new0.jpg']);
    expect(now.createdAt, isNotNull);
    await shop.deleteProduct(now);
    expect(deleted, [p.images.first, ...now.images]);
  });

  test('sellers are approved, paused and removed', () async {
    user = 'ama';
    await shop.register(shopName: 'Ama Styles', phone: '024', about: 'Wigs');
    var v = (await shop.myShop().first)!;
    expect([v.status, v.email], ['pending', 'ama@example.com']);
    await shop.setSellerStatus(v, 'approved');
    v = (await shop.myShop().first)!;
    expect((await shop.productsToManage(admin: false).first).single.name,
        'Curly wig');
    await shop.setSellerStatus(v, 'suspended');
    expect([for (final p in await shop.load()) p.name],
        isNot(contains('Curly wig')));
    await shop.deleteShop('ama');
    expect(await shop.myShop().first, isNull);
    expect(await shop.productsToManage(admin: true).first, hasLength(2));
  });

  test('the basket is kept, capped at the stock and tidied', () async {
    final l = line('Ankara dress', 'M', 'Red', 1);
    basket.set(l.product, l.variant, 9);
    final wig = line('Curly wig', '', '', 1);
    basket.set(wig.product, wig.variant, 1);
    expect(basket.count, 4);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final again = FashionBasket();
    await again.load();
    expect(again.quantityOf(l.product, l.variant), 3);
    // Adding before the saved basket has loaded must not list it twice.
    final early = FashionBasket()..set(l.product, l.variant, 1);
    await early.load();
    expect(early.lines([l.product]).single.qty, 1);
    expect(again.tidy([l.product]), 1);
    expect(again.lines([l.product]).single.qty, 3);
    again.set(l.product, l.variant, 0);
    expect(again.count, 0);
  });

  test('the WhatsApp order and the message with what was agreed', () async {
    final id = (await shop.placeOrders(
            [line('Ankara dress', 'M', 'Red', 2)], _details, AppRegion.ghana))
        .single;
    final o = await read(id);
    final order = fashionOrderMessage([o]);
    for (final part in [
      'New order ${o.ref} for TEHCS Fashion & Style',
      '• Ankara dress (M, Red) x 2 = GH₵ 500.00',
      'Total: GH₵ 500.00',
      'Deliver to: 1 High Street'
    ]) {
      expect(order, contains(part));
    }
    await shop.setStatus(o, 'confirmed', deliveryFee: 20, agreedPrice: 450);
    final agreed = await read(id);
    expect([agreed.itemsTotal, agreed.total], [500, 470]);
    final text = fashionAgreedMessage(agreed, howToPay: 'MoMo 055 & name');
    expect(text, contains('Total: GH₵ 470.00\nHow to pay: MoMo 055 & name'));
    final sms = textUri('024 123-4567', text);
    expect('$sms', startsWith('sms:0241234567?body=Hello%20Efua'));
    expect('$sms', contains('%26%20name'));
    expect('${whatsAppUri('024 123 4567', 'Hi', uk: false)}',
        'https://wa.me/233241234567?text=Hi');
    expect(whatsAppNumber('07123 456789', uk: true), '447123456789');
    expect(whatsAppNumber('+44 7123 456789', uk: false), '447123456789');
  });

  // ── Screens ──
  /// Direct use of the shop inside a screen test needs real time to pass.
  Future<T> real<T>(WidgetTester t, Future<T> Function() work) async =>
      (await t.runAsync(work)) as T;

  Future<void> open(WidgetTester tester, Widget page,
      {Size size = const Size(390, 2400), double scale = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!),
        home: page));
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await settle(tester);
    await tester.tap(f);
    await settle(tester);
  }

  testWidgets('choose, order and follow an order', (tester) async {
    final links = <Uri>[];
    await open(
        tester,
        FashionHomeScreen(
            service: shop,
            basket: basket,
            openLink: (_, l) async {
              links.add(l);
              return true;
            }),
        size: const Size(390, 4600));
    for (final c in fashionCategories) {
      expect(find.widgetWithText(ChoiceChip, c), findsOneWidget);
    }
    for (final t in [
      'SHOP BY STYLE',
      'FEATURED',
      'NEW ARRIVALS',
      'HOW TO ORDER',
      'COMMON QUESTIONS'
    ]) {
      expect(find.text(t), findsOneWidget);
    }
    expect(find.text('BEST SELLERS'), findsNothing);
    await tap(tester, find.widgetWithText(OutlinedButton, 'L'));
    expect(find.text('Add to cart'), findsOneWidget);
    expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'L'))
            .selected,
        isTrue);
    await tester.pageBack();
    await settle(tester);
    await tap(tester, find.widgetWithText(ChoiceChip, 'Shoes and Accessories'));
    expect(find.textContaining('Nothing here yet'), findsOneWidget);
    await tap(tester, find.widgetWithText(ChoiceChip, 'Home'));
    await tap(tester, find.text('View all'));
    expect(find.text('Curly wig'), findsOneWidget);
    await tap(tester, find.widgetWithText(ChoiceChip, "Women's Fashion"));
    expect(find.text('Curly wig'), findsNothing);
    expect(find.text('GH₵ 250.00'), findsOneWidget);
    expect(find.text('New'), findsOneWidget);
    await tap(tester, find.text('Ankara dress'));

    await tap(tester, find.text('Add to cart'));
    expect(find.text('Please choose a size and a colour.'), findsOneWidget);
    await tap(tester, find.widgetWithText(ChoiceChip, 'M'));
    // Blue only comes in L.
    expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Blue'))
            .onSelected,
        isNull);
    await tap(tester, find.widgetWithText(ChoiceChip, 'Red'));
    expect(find.text('3 in stock'), findsOneWidget);
    await tap(tester, find.byTooltip('One more Ankara dress'));
    await tap(tester, find.text('Add to cart'));
    expect(basket.count, 2);
    await tap(tester, find.text('View cart'));

    expect(find.text('Total for items'), findsOneWidget);
    await tap(tester, find.text('Send order on WhatsApp'));
    expect(find.text('Please enter your name.'), findsOneWidget);
    expect(find.text('Please choose how to pay.'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Your name'), 'Efua');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Phone number'), '0241234567');
    await tap(tester, find.text('Collect'));
    expect(find.text('Delivery address'), findsNothing);
    await tap(tester, find.text('Cash on collection'));
    await tap(tester, find.text('Send order on WhatsApp'));
    expect(find.text('Thank you!'), findsOneWidget);
    expect(links.single.host, 'wa.me');
    expect(links.single.queryParameters['text'],
        contains('Ankara dress (M, Red) x 2 = GH₵ 500.00'));
    expect(basket.count, 0);

    await tap(tester, find.text('See my orders'));
    await tap(tester, find.byType(FashionOrderCard));
    expect(find.text('Ready to collect'), findsOneWidget);
    expect(find.text('GH₵ 500.00'), findsWidgets);
    await tap(tester, find.text('Cancel order'));
    await tap(tester, find.text('Cancel order').last);
    expect(find.text('Cancelled'), findsOneWidget);
    expect((await real(tester, () => shop.myOrders().first)).single.status,
        'cancelled');
  });

  testWidgets('the admin confirms an order and marks it paid', (tester) async {
    final id = (await real(
            tester,
            () => shop.placeOrders([line('Ankara dress', 'M', 'Red', 1)],
                _details, AppRegion.ghana)))
        .single;
    await open(tester, Scaffold(body: FashionManage(service: shop)));
    await tap(tester, find.text('How customers pay TEHCS'));
    await tester.enterText(
        find.widgetWithText(TextField, 'MTN MoMo (Ghana)'), 'MoMo 024 TEHCS');
    await tap(tester, find.text('Save'));
    await tap(tester, find.byType(FashionOrderCard));
    await tap(tester, find.text('Confirm this order'));
    await tap(tester, find.text('Confirm order'));
    expect(find.text('Enter the delivery cost.'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Delivery cost (GH₵)'), '15');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Agreed price for the items (GH₵)'),
        '240');
    await tap(tester, find.text('Confirm order'));
    expect(find.text('Now tell Efua:'), findsOneWidget);
    expect(find.textContaining('How to pay: MoMo 024 TEHCS'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await settle(tester);
    expect(find.text('GH₵ 255.00'), findsOneWidget);
    expect(find.text('MoMo 024 TEHCS'), findsOneWidget);
    await tap(tester, find.text('Mark as paid'));
    await tap(tester, find.text('Mark as “Packed”'));
    final o = await real(tester, () => read(id));
    expect([o.status, o.paid, o.deliveryFee], ['packed', true, 15]);
  });

  testWidgets('a seller cannot touch the payment', (tester) async {
    final id = (await real(
            tester,
            () => shop.placeOrders(
                [line('Curly wig', '', '', 1)], _details, AppRegion.ghana)))
        .single;
    await real(
        tester, () => shop.savePayDetails({'GHS MTN MoMo': 'MoMo 055 TEHCS'}));
    user = 'ama';
    const ama =
        FashionVendor(id: 'ama', shopName: 'Ama Styles', status: 'approved');
    await open(tester, Scaffold(body: FashionManage(service: shop, shop: ama)));
    expect(find.text('How customers pay TEHCS'), findsNothing);
    await tap(tester, find.byType(FashionOrderCard));
    await tap(tester, find.text('Confirm this order'));
    expect(find.text('How to pay TEHCS'), findsNothing);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Delivery cost (GH₵)'), '10');
    await tap(tester, find.text('Confirm order'));
    expect(find.text('Mark as paid'), findsNothing);
    expect(find.textContaining('do not send anything yet'), findsOneWidget);
    final next = find.widgetWithText(FilledButton, 'Mark as “Packed”');
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    await real(tester, () async {
      await shop.setPaid(await read(id), true);
      await read(id);
    });
    await settle(tester);
    expect(tester.widget<FilledButton>(next).onPressed, isNotNull);

    // The customer sees how to pay TEHCS, without anyone typing it again.
    await real(tester, () async => shop.setPaid(await read(id), false));
    await tester.pumpWidget(const SizedBox());
    await open(
        tester,
        FashionOrderScreen(
            order: await real(tester, () => read(id)), service: shop));
    expect(find.text('MoMo 055 TEHCS'), findsOneWidget);
  });

  testWidgets('a product is added, edited, hidden and deleted', (tester) async {
    await open(tester, Scaffold(body: FashionManage(service: shop)));
    await tap(tester, find.text('Products'));
    await tap(tester, find.text('Add a product'));
    await tap(tester, find.text('Save product'));
    expect(find.text('Enter the name.'), findsOneWidget);
    await tester.pageBack();
    await settle(tester);

    await tap(tester, find.byTooltip('Options for Ankara dress'));
    await tap(tester, find.text('Edit'));
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Ghana (GH₵)'), '1,199.50');
    await tap(tester, find.text('Best seller'));
    await tap(tester, find.text('Add another size or colour'));
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Size').last, 'M');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Colour').last, 'red');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Stock').last, '4');
    await tap(tester, find.text('Save product'));
    expect(
        find.text('The same size and colour is listed twice.'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Size').last, 'XL');
    await tap(tester, find.text('Save product'));
    final p = (await real(tester, () => shop.load()))
        .firstWhere((p) => p.name == 'Ankara dress');
    expect([p.priceGhs, p.stock, p.vendorName, p.best],
        [1199.5, 8, 'TEHCS', true]);

    await tap(tester, find.byTooltip('Options for Curly wig'));
    await tap(tester, find.text('Hide from shop'));
    expect(await real(tester, () => shop.load()), hasLength(2));
    await tap(tester, find.byTooltip('Options for Curly wig'));
    await tap(tester, find.text('Delete'));
    await tap(tester, find.text('Delete'));
    expect(await real(tester, () => shop.productsToManage(admin: true).first),
        hasLength(2));
  });

  testWidgets('someone asks to sell and the admin approves', (tester) async {
    user = 'kofi';
    await open(tester, FashionSellerScreen(service: shop));
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Shop name'), 'TEHCS Wear');
    await tap(tester, find.text('Send request'));
    expect(find.textContaining('choose a name without'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Shop name'), 'Kofi Wear');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Phone number'), '024 123 4567');
    await tester.enterText(
        find.widgetWithText(
            TextFormField, 'What do you sell, and where are you based?'),
        'Shirts, Accra');
    await tap(tester, find.text('Send request'));
    expect(find.textContaining('is checking your request'), findsOneWidget);

    await open(tester, Scaffold(body: FashionManage(service: shop)));
    await tap(tester, find.text('Sellers'));
    await tap(tester, find.text('Approve'));
    expect((await real(tester, () => shop.myShop().first))!.status, 'approved');

    await tester.pumpWidget(const SizedBox());
    await open(tester, FashionSellerScreen(service: shop));
    expect(find.text('Kofi Wear'), findsOneWidget);
    expect(find.text('Sellers'), findsNothing);
    await tap(tester, find.text('Products'));
    expect(find.textContaining('No products yet'), findsOneWidget);
  });

  testWidgets('UK customers see pounds, and only what is sold there',
      (tester) async {
    RegionService.notifier.value = AppRegion.uk;
    await open(tester, FashionHomeScreen(service: shop, basket: basket),
        size: const Size(390, 4600));
    await tap(tester, find.text('View all'));
    expect(find.text('£30.00'), findsOneWidget);
    expect(find.text('Curly wig'), findsNothing);
    expect(find.text('Ask for price'), findsOneWidget);
  });

  testWidgets('everything fits a small phone with large text', (tester) async {
    const size = Size(320, 700);
    final id = (await real(
            tester,
            () => shop.placeOrders([line('Ankara dress', 'M', 'Red', 1)],
                _details, AppRegion.ghana)))
        .single;
    final order = await real(tester, () => read(id));
    basket.set(
        byName['Ankara dress']!, byName['Ankara dress']!.variants.first, 2);
    for (final (page, scroll) in [
      (FashionHomeScreen(service: shop, basket: basket), true),
      for (final p in byName.values)
        (FashionProductScreen(product: p, service: shop, basket: basket), true),
      (FashionBasketScreen(service: shop, basket: basket), true),
      (FashionOrdersScreen(service: shop), false),
      (FashionOrderedScreen(service: shop, orderIds: [id]), true),
      (FashionOrderScreen(order: order, service: shop, manage: true), true),
      (
        FashionProductForm(service: shop, product: byName['Ankara dress']),
        true
      ),
      (FashionSellerScreen(service: shop), true),
      (Scaffold(body: FashionManage(service: shop)), false),
      (FashionConfirmDialog(order: order), false),
      (FashionPayDetails(service: shop), true),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await open(tester, page, size: size, scale: 1.6);
      expect(tester.takeException(), isNull, reason: '$page');
      if (!scroll) continue;
      final list = find.byType(Scrollable).first;
      for (var i = 0; i < 6; i++) {
        await tester.drag(list, const Offset(0, -500));
        await settle(tester);
        expect(tester.takeException(), isNull, reason: '$page scrolled');
      }
    }
  });
}
