import 'package:flutter/material.dart';

import '../../services/market_service.dart';
import '../../theme/dash_theme.dart';
import 'market_basket_screen.dart';
import 'market_orders_screen.dart';
import 'market_widgets.dart';

void openMarket(BuildContext context, {bool preview = false}) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => MarketHomeScreen(preview: preview)));

void openMarketOrders(BuildContext context) => Navigator.push(
    context, MaterialPageRoute(builder: (_) => const MarketOrdersScreen()));

/// What the shopping team can buy, with a basket.
class MarketHomeScreen extends StatefulWidget {
  final MarketService? service;
  final MarketBasket? basket;

  /// Lets the admin look before customers can.
  final bool preview;
  const MarketHomeScreen(
      {super.key, this.service, this.basket, this.preview = false});

  @override
  State<MarketHomeScreen> createState() => _MarketHomeScreenState();
}

class _MarketHomeScreenState extends State<MarketHomeScreen> {
  late final _service = widget.service ?? MarketService.instance;
  late final _basket = widget.basket ?? MarketBasket.instance;
  late final _settings = _service.settings();
  // Customers may only read products while the market is open.
  Stream<List<MarketProduct>>? _products;
  final _search = TextEditingController();
  String? _category;

  @override
  void initState() {
    super.initState();
    _basket.load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: _settings,
        builder: (context, set) {
          final s = set.data;
          final open = s != null && (s.open || widget.preview);
          if (open) _products ??= _service.products();
          return Scaffold(
            backgroundColor: Dash.page,
            appBar: marketBar('Twitch African Market', actions: [
              IconButton(
                  tooltip: 'My market orders',
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              MarketOrdersScreen(service: _service))),
                  icon: const Icon(Icons.receipt_long_outlined)),
            ]),
            body: s == null
                ? Center(child: CircularProgressIndicator(color: marketInk))
                : !open
                    ? const FashionMessage(Icons.storefront_outlined,
                        'The market is closed at the moment. Please look again soon.')
                    : StreamBuilder(
                        stream: _products,
                        builder: (context, p) => p.hasError
                            ? const FashionMessage(Icons.cloud_off_rounded,
                                'The market could not be loaded. Check your internet and open this page again.')
                            : p.data == null
                                ? Center(
                                    child: CircularProgressIndicator(
                                        color: marketInk))
                                : ListenableBuilder(
                                    listenable: _basket,
                                    builder: (context, _) =>
                                        _page(s, p.data!))),
          );
        },
      );

  Widget _page(MarketSettings s, List<MarketProduct> all) {
    final words = _search.text.trim().toLowerCase();
    final shown = [
      for (final p in all)
        if ((_category == null || p.category == _category) &&
            '${p.name} ${p.description} ${marketCategories[p.category]?.$1}'
                .toLowerCase()
                .contains(words))
          p
    ];
    final lines = _basket.lines(all);
    final count = lines.fold(0, (a, l) => a + l.qty);
    return Column(children: [
      Expanded(
        child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              Text('We shop at the market in Accra and bring it to your door.',
                  style: stayTitle(18)),
              const SizedBox(height: 4),
              Text(
                  'Market prices move every day, so the prices here are estimates.',
                  style: stayBody),
              const SizedBox(height: 14),
              TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                      hintText: 'Search, for example gari',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: words.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              onPressed: () => setState(_search.clear),
                              icon: const Icon(Icons.close_rounded)))),
              const SizedBox(height: 10),
              Wrap(spacing: 8, children: [
                for (final MapEntry(key: k, value: (name, _))
                    in marketCategories.entries)
                  if (all.any((p) => p.category == k))
                    ChoiceChip(
                        avatar: Icon(marketIcon(k), size: 18),
                        showCheckmark: false,
                        label: Text(name),
                        selected: _category == k,
                        onSelected: (on) =>
                            setState(() => _category = on ? k : null)),
              ]),
              if (shown.isEmpty)
                FashionMessage(
                    Icons.shopping_basket_outlined,
                    all.isEmpty
                        ? 'There are no products yet. Please look again soon.'
                        : 'Nothing found. Try another word.'),
              for (final k in marketCategories.keys)
                if (shown.where((p) => p.category == k).toList()
                    case final list when list.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(marketCategories[k]!.$1, style: stayTitle(17)),
                  for (final p in list) _row(p),
                ],
            ]),
      ),
      if (count > 0)
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                  style: marketButton(),
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => MarketBasketScreen(
                              service: _service, basket: _basket))),
                  child: Text(
                      'Basket: ${count == 1 ? '1 item' : '$count items'}, about ${marketMoney(marketItems(lines))}',
                      textAlign: TextAlign.center)),
            ),
          ),
        ),
    ]);
  }

  Widget _row(MarketProduct p) {
    final n = _basket.of(p.id);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
          color: Dash.card,
          border: Border.all(color: Dash.border),
          borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: FashionPhoto(p.image,
                icon: marketIcon(p.category), width: 60, height: 60)),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.name, style: stayTitle(15)),
            if (p.description.isNotEmpty) Text(p.description, style: staySmall),
            Text('${marketMoney(p.price)} for ${p.unit}',
                style: staySmall.copyWith(
                    fontWeight: FontWeight.w600, color: Dash.text)),
            if (!p.available)
              Text('Not at the market now', style: staySmall)
            else
              Align(
                alignment: Alignment.centerRight,
                child: n == 0
                    ? TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: marketInk),
                        onPressed: () => _basket.set(p.id, 1),
                        icon: const Icon(Icons.add_rounded, size: 20),
                        label: Text('Add', semanticsLabel: 'Add ${p.name}'))
                    : FashionStepper(
                        name: p.name,
                        quantity: n,
                        max: marketMaxOfOne,
                        onChanged: (q) => _basket.set(p.id, q)),
              ),
          ]),
        ),
      ]),
    );
  }
}
