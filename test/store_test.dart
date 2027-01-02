import 'dart:convert';
import 'dart:typed_data';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tehcs_app/screens/store/store_admin.dart';
import 'package:tehcs_app/screens/store/store_cart_screen.dart';
import 'package:tehcs_app/screens/store/store_screen.dart';
import 'package:tehcs_app/services/exchange_rate.dart';
import 'package:tehcs_app/services/fashion_service.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:tehcs_app/services/payment_service.dart';
import 'package:tehcs_app/services/push_service.dart';
import 'package:tehcs_app/services/region_service.dart';
import 'package:tehcs_app/services/store_service.dart';

const _photo = 'https://firebasestorage.googleapis.com/v0/b/'
    'twitch-empire-store.firebasestorage.app/o/product-photos%2Fold.jpg'
    '?alt=media&token=t';

Map<String, dynamic> _doc(String id, StoreProduct p) => {
      'name': 'projects/x/databases/(default)/documents/products/$id',
      'fields': p.toFields()
    };

/// Pretend store: remembers every request, keeps products in memory.
class FakeStore {
  final requests = <http.Request>[];
  var ownerAccount = true;
  final docs = <String, StoreProduct>{
    'rice': const StoreProduct(
        name: 'Brown rice',
        category: 'Rice',
        unit: '5 kg bag',
        priceGhs: 400,
        wasGhs: 500,
        imageUrl: _photo),
    'milk': const StoreProduct(
        name: 'Oat milk',
        category: 'Drinks & milk',
        priceGhs: 45.5,
        priceGbp: 2.5,
        stock: 3),
    'tea': const StoreProduct(
        name: 'A very long tea name that needs more than two lines on a phone',
        category: 'Drinks & milk',
        priceGhs: 60,
        stock: 0),
  };

  late final service =
      StoreService(client: MockClient(_answer), appUid: () => uid);
  String? uid = 'admin';

  http.Response _ok(Object body) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

  Future<http.Response> _answer(http.Request r) async {
    requests.add(r);
    final path = r.url.path;
    if (path.endsWith('signInWithPassword')) {
      return jsonDecode(r.body)['password'] == 'right'
          ? _ok({'idToken': 'tok', 'refreshToken': 'ref', 'expiresIn': '3600'})
          : http.Response(
              '{"error":{"message":"INVALID_LOGIN_CREDENTIALS"}}', 400);
    }
    if (path.endsWith('/orders')) {
      return ownerAccount ? _ok({}) : http.Response('{}', 403);
    }
    if (r.url.host.startsWith('firebasestorage')) {
      return _ok({'downloadTokens': 'newtoken'});
    }
    if (path.endsWith(':commit')) return _ok({});
    if (r.method == 'DELETE') {
      docs.remove(path.split('/').last);
      return _ok({});
    }
    // Two pages, to prove that both are read.
    final all = [for (final e in docs.entries) _doc(e.key, e.value)];
    return r.url.queryParameters['pageToken'] == null
        ? _ok({'documents': all.take(1).toList(), 'nextPageToken': 'p2'})
        : _ok({'documents': all.skip(1).toList()});
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RegionService.notifier.value = AppRegion.ghana;
  });

  group('store service', () {
    test('reads every page and the prices', () async {
      final list = await FakeStore().service.load();
      expect(list.map((p) => p.id), ['tea', 'rice', 'milk']);
      final rice = list[1], milk = list[2], tea = list[0];
      expect(rice.offPercent(AppRegion.ghana), 20);
      expect(rice.canBuy(AppRegion.uk), isFalse);
      expect(milk.priceIn(AppRegion.ghana), 45.5);
      expect(milk.maxQuantity, 3);
      expect(tea.canBuy(AppRegion.ghana), isFalse);
    });

    test('pounds follow the rate, unless the owner set a price', () async {
      addTearDown(() => ExchangeRate.ghsPerGbp.value = null);
      const rice = StoreProduct(name: 'R', priceGhs: 50, wasGhs: 100);
      expect(rice.priceIn(AppRegion.uk), isNull);
      await ExchangeRate.load(
          client: MockClient(
              (_) async => http.Response('{"rates":{"GHS":15.28897}}', 200)));
      expect(rice.priceIn(AppRegion.uk), 3.27);
      expect(rice.offPercent(AppRegion.uk), 50);
      expect(rice.priceIn(AppRegion.ghana), 50);
      expect(
          const StoreProduct(name: 'T', priceGhs: 50, priceGbp: 2)
              .priceIn(AppRegion.uk),
          2);
    });

    test('a strange rate is not used', () async {
      await ExchangeRate.load(
          client: MockClient(
              (_) async => http.Response('{"rates":{"GHS":0.1}}', 200)));
      expect(ExchangeRate.ghsPerGbp.value, isNull);
    });

    test('the country follows the phone, a choice by hand stays', () async {
      Future<void> at(AppRegion? r) =>
          RegionService.follow(locate: () async => r);
      await at(AppRegion.uk);
      expect(RegionService.current.code, 'GB');
      await RegionService.set(AppRegion.ghana);
      await at(AppRegion.uk);
      await at(null);
      expect(RegionService.current.code, 'GH');
      await RegionService.set(AppRegion.uk);
      await at(AppRegion.ghana);
      expect(RegionService.current.code, 'GH');
    });

    test('customers and wrong passwords cannot manage the store', () async {
      final fake = FakeStore();
      await expectLater(fake.service.signIn('a@b.c', 'wrong'),
          throwsA(isA<StoreException>()));
      fake.ownerAccount = false;
      await expectLater(fake.service.signIn('a@b.c', 'right'),
          throwsA(isA<StoreException>()));
      expect(fake.service.isOwner, isFalse);
      await expectLater(
          fake.service.delete(const StoreProduct(id: 'rice', name: '')),
          throwsA(isA<StoreException>()));
      expect(fake.docs, contains('rice'));
    });

    test('the store session ends when the app account changes', () async {
      final fake = FakeStore();
      await fake.service.signIn('a@b.c', 'right');
      expect(fake.service.isOwner, isTrue);
      fake.uid = null;
      expect(fake.service.isOwner, isFalse);
    });

    test('adding sends the photo and the creation time', () async {
      final fake = FakeStore();
      await fake.service.signIn('a@b.c', 'right');
      await fake.service.save(const StoreProduct(name: 'Gari', priceGhs: 20.5),
          newPhoto: Uint8List.fromList([0xFF, 0xD8, 1]));
      final commit = fake.requests.last;
      expect(commit.headers['Authorization'], 'Bearer tok');
      final w = jsonDecode(commit.body)['writes'][0];
      expect(w['currentDocument'], {'exists': false});
      expect(w['update']['fields']['price_ghs'], {'doubleValue': 20.5});
      expect(w['update']['fields']['image_url']['stringValue'],
          allOf(contains('/o/product-photos%2F'), endsWith('token=newtoken')));
      expect(w['updateTransforms'].map((t) => t['fieldPath']),
          ['updatedAt', 'createdAt']);
    });

    test('editing keeps the creation time and removes a replaced photo',
        () async {
      final fake = FakeStore();
      await fake.service.signIn('a@b.c', 'right');
      const p =
          StoreProduct(id: 'rice', name: 'R', priceGhs: 1, imageUrl: _photo);
      await fake.service.save(p);
      final w = jsonDecode(fake.requests.last.body)['writes'][0];
      expect(w['currentDocument'], {'exists': true});
      expect(w['updateTransforms'].map((t) => t['fieldPath']), ['updatedAt']);
      await fake.service.save(p, newPhoto: Uint8List(3));
      expect(fake.requests.last.method, 'DELETE');
      expect(fake.requests.last.url.toString(),
          endsWith('product-photos%2Fold.jpg'));
    });

    test('the WhatsApp order matches the website wording', () {
      const rice = StoreProduct(
          id: 'r', name: 'Brown rice', unit: '5 kg bag', priceGhs: 400);
      final text = storeOrderMessage(
          ref: 'ABC123',
          lines: [(product: rice, quantity: 2)],
          region: AppRegion.ghana,
          payment: 'Cash on delivery',
          name: 'Ama',
          phone: '024',
          address: 'Accra');
      expect(
          text,
          'New order ABC123 for Twitchempire Store\n\n'
          '• Brown rice (5 kg bag) x 2 = GH₵ 800.00\n\n'
          'Total: GH₵ 800.00\nPayment: Cash on delivery\n\n'
          'Name: Ama\nPhone: 024\nAddress: Accra');
      expect(storeWhatsApp(AppRegion.uk, 'a&b').toString(),
          'https://wa.me/447448468070?text=a%26b');
    });
  });

  group('orders that are kept', () {
    late FakeFirebaseFirestore db;
    late FakeStore fake;
    late FashionService orders;
    final calls = <String>[];
    final opened = [];
    setUp(() {
      calls.clear();
      opened.clear();
      db = FakeFirebaseFirestore();
      fake = FakeStore();
      orders = FashionService(
          db: db, store: fake.service, uid: () => 'u1', email: () => 'a@b.c',
          pay: PaymentService(
              db: db,
              uid: () => 'u1',
              open: (u) async => (opened..add(u)).isNotEmpty,
              call: (name, data) async {
                calls.add('$name ${data['kind']}');
                return name == 'checkPayment'
                    ? {'status': 'paid'}
                    : {'url': 'https://checkout/x', 'paymentId': 'p1'};
              }));
      RegionService.notifier.value = AppRegion.uk;
    });
    const milk = StoreProduct(
        id: 'milk', name: 'Oat milk', priceGhs: 45.5, priceGbp: 2.5, stock: 3);
    Future<FashionOrder> place(StoreProduct p, int n) => orders.placeStoreOrder(
        [(product: p, quantity: n)],
        (
          name: 'Ama',
          phone: '07',
          delivery: true,
          address: 'London',
          payment: payOnline,
          note: ''
        ),
        AppRegion.uk);

    test('today’s price and stock count, not what the phone remembers',
        () async {
      await expectLater(place(milk, 4), throwsA(isA<FashionException>()));
      await expectLater(
          place(
              const StoreProduct(id: 'milk', name: 'Oat milk', priceGbp: .01),
              1),
          throwsA(isA<FashionException>()));
      await expectLater(
          place(const StoreProduct(id: 'gone', name: 'X', priceGbp: 1), 1),
          throwsA(isA<FashionException>()));
      expect((await db.collection('fashion_orders').get()).docs, isEmpty);
    });

    test('a store order can be paid at once, or after confirming', () async {
      final placed = await place(milk, 2);
      var o = (await orders.orderNow(placed.id))!;
      expect([o.fromStore, o.what, o.category, o.itemsTotal, o.due],
          [true, 'Store order ${o.ref}', storeShop, 5.0, isA<Money>()]);
      // The same fields as firestore.rules allows.
      final saved =
          (await db.doc('fashion_orders/${o.id}').get()).data()!.keys.toSet();
      expect(
          saved.difference({
            'ref', 'uid', 'customerName', 'customerEmail', 'phone', //
            'vendorId', 'vendorName', 'currency', 'delivery', 'address',
            'payment', 'note', 'items', 'itemsTotal', 'paid', 'status',
            'history', 'createdAt'
          }),
          isEmpty);
      expect(await orders.priceWarnings(o), isEmpty);
      await db
          .doc('fashion_orders/${o.id}')
          .update({'items': [{...o.items.single.toMap(), 'price': .01, 'qty': 9}]});
      expect(await orders.priceWarnings((await orders.orderNow(o.id))!),
          hasLength(3));
      // No stock to move: the store counts its own.
      await orders.setStatus(o, 'confirmed', deliveryFee: 3);
      o = (await orders.orderNow(o.id))!;
      expect('${o.due}', '£8.00');
      await orders.setPaid(o, true);
      final p = (await db.collection('payments').get()).docs.single.data();
      expect([p['category'], p['amount']], [storeShop, 800]);
      await orders.setStatus((await orders.orderNow(o.id))!, 'cancelled');
    });

    for (final on in [true, false]) {
      testWidgets('checkout ${on ? 'offers' : 'hides'} paying online',
          (tester) async {
        tester.view.physicalSize = const Size(360, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await db.doc('payment_settings/main').set({'GBP': on});
        await fake.service.load();
        final cart = StoreCart()..set(milk, 2);
        final links = <Uri>[];
        await tester.pumpWidget(MaterialApp(
            home: StoreCartScreen(
                service: fake.service,
                cart: cart,
                orders: orders,
                openLink: (_, l) async {
                  links.add(l);
                  return true;
                })));
        await tester.pumpAndSettle();
        expect(find.text('Pay by card or online'), on ? findsOneWidget : findsNothing);
        if (!on) return;
        for (final (i, t) in ['Ama', '07700900123', 'London'].indexed) {
          await tester.enterText(find.byType(TextFormField).at(i), t);
        }
        // WhatsApp shows the other ways; one of them must be chosen.
        expect(find.text('Bank transfer'), findsNothing);
        await tester.tap(find.text('Arrange payment on WhatsApp'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Send order on WhatsApp'));
        await tester.pumpAndSettle();
        expect(find.text('Please choose one of these ways to pay.'),
            findsOneWidget);
        await tester.tap(find.text('Bank transfer'));
        await tester.pumpAndSettle();
        expect(find.text('Send order on WhatsApp'), findsOneWidget);
        await tester.tap(find.text('Pay by card or online'));
        await tester.pumpAndSettle();
        expect(find.text('Bank transfer'), findsNothing);
        expect(find.textContaining('You pay for the items now'), findsOneWidget);
        await tester.tap(find.text('Order and pay £5.00'));
        await tester.pumpAndSettle();
        final o = (await db.collection('fashion_orders').get()).docs.single;
        expect([o['payment'], o['vendorName']], [payOnline, storeShop]);
        expect(links, isEmpty);
        expect(cart.count, 0);
        // Straight to the payment page.
        expect(calls, ['startPayment fashion']);
        expect('${opened.single}', 'https://checkout/x');
        expect(find.text('Pay £5.00 now by card'), findsOneWidget);
        // Back from paying.
        for (final s in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed
        ]) {
          tester.binding.handleAppLifecycleStateChanged(s);
        }
        await tester.pumpAndSettle();
        expect(find.text('Payment received'), findsOneWidget);
        expect(
            find.textContaining(
                'delivery person will call you on 07700900123 to agree the delivery price'),
            findsOneWidget);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('an alert shows while the app is open', (tester) async {
    await tester.pumpWidget(MaterialApp(
        scaffoldMessengerKey: PushService.messenger,
        home: const Scaffold()));
    PushService.show(const RemoteNotification(
        title: 'New store order', body: 'Ama • order ABC234'));
    await tester.pump();
    expect(find.text('New store order\nAma • order ABC234'), findsOneWidget);
    PushService.show(null);
    await tester.pumpAndSettle(const Duration(seconds: 7));
  });

  for (final (width, scale) in [(411.0, 1.0), (320.0, 1.0), (360.0, 1.6)]) {
    Future<void> pump(WidgetTester tester, Widget home) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!),
        home: home,
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('a customer can shop and order ($width x$scale)',
        (tester) async {
      final fake = FakeStore(), cart = StoreCart();
      await pump(tester, StoreScreen(service: fake.service, cart: cart));
      expect(find.text('Sold out'), findsOneWidget);
      await tester.tap(find.byTooltip('Add Brown rice to cart'));
      await tester.pumpAndSettle();
      expect(cart.quantityOf('rice'), 1);

      Uri? link;
      await pump(
          tester,
          StoreCartScreen(
              service: fake.service,
              cart: cart,
              openLink: (_, l) async {
                link = l;
                return true;
              }));
      final send = find.text('Send order on WhatsApp');
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(link, isNull);
      expect(find.text('Please choose how to pay.'), findsOneWidget);

      for (final (i, t) in ['Ama', '0241234567', 'Accra'].indexed) {
        await tester.enterText(find.byType(TextFormField).at(i), t);
      }
      await tester.ensureVisible(find.text('MTN MoMo'));
      await tester.tap(find.text('MTN MoMo'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(link!.queryParameters['text'],
          contains('Payment: Mobile Money (MTN MoMo)'));
      expect(cart.count, 1); // kept until the customer says it was sent
      await tester.tap(find.text('Not yet'));
      await tester.pumpAndSettle();
      expect(cart.count, 1);
    });

    testWidgets('the store works as a tab with the page search ( x)',
        (tester) async {
      final fake = FakeStore(), cart = StoreCart();
      await pump(
          tester,
          Scaffold(
              body: StoreScreen(
                  service: fake.service, cart: cart, tabSearch: 'rice')));
      expect(find.text('Brown rice'), findsOneWidget);
      expect(find.text('Oat milk'), findsNothing);
      await tester.tap(find.byTooltip('Add Brown rice to cart'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Cart, 1 items'));
      await tester.pumpAndSettle();
      expect(find.text('Your cart'), findsOneWidget);
    });

    testWidgets('the owner can sign in, add and delete ($width x$scale)',
        (tester) async {
      Future<void> deleteRice() async {
        final button = find.byTooltip('Delete Brown rice');
        await tester.scrollUntilVisible(button, 80,
            scrollable: find.byType(Scrollable).last);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
      }

      final fake = FakeStore();
      await pump(tester,
          Scaffold(body: StoreAdmin(service: fake.service, email: 'a@b.c')));
      await tester.enterText(find.byType(TextField).at(1), 'wrong');
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(
          find.text('Wrong email or password for the store.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(1), 'right');
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(find.text('3 products'), findsOneWidget);

      await deleteRice();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep it'));
      await tester.pumpAndSettle();
      expect(fake.docs, contains('rice'));
      await deleteRice();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(fake.docs, isNot(contains('rice')));
      expect(find.text('Brown rice was deleted.'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, 2000));
      await tester.pumpAndSettle();
      expect(find.text('2 products'), findsOneWidget);

      await tester.tap(find.text('Add a product'));
      await tester.pumpAndSettle();
      final save = find.text('Save product');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Enter the name.'), findsOneWidget);
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Product name'), 'Gari');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Price in Ghana cedis (GH₵)'),
          '1,200.50');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Product added.'), findsOneWidget);
      final commit =
          fake.requests.lastWhere((r) => r.url.path.endsWith(':commit'));
      expect(commit.body, contains('1200.5'));
    });
  }
}
