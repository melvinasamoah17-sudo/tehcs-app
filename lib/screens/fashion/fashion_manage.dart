import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/fashion_service.dart';
import '../../services/region_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/dash_theme.dart';
import 'fashion_basket_screen.dart';
import 'fashion_orders_screen.dart';
import 'fashion_widgets.dart';

/// Orders and products. A seller ([shop] given) sees only their own; the
/// admin sees everything, and the sellers too.
class FashionManage extends StatefulWidget {
  final FashionService? service;
  final FashionVendor? shop;
  const FashionManage({super.key, this.service, this.shop});

  @override
  State<FashionManage> createState() => _FashionManageState();
}

class _FashionManageState extends State<FashionManage> {
  late final _service = widget.service ?? FashionService.instance;
  late final bool _admin = widget.shop == null;
  late final _orders = _service.ordersToManage(admin: _admin);
  late final _products = _service.productsToManage(admin: _admin);
  late final _sellers = _service.sellers();
  String _show = 'open';
  String _find = '';

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: _admin ? 3 : 2,
        child: Column(children: [
          TabBar(
            labelColor: Dash.accent,
            unselectedLabelColor: Dash.textMid,
            indicatorColor: Dash.accent,
            labelStyle:
                GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600),
            tabs: [
              const Tab(text: 'Orders'),
              const Tab(text: 'Products'),
              if (_admin) const Tab(text: 'Sellers'),
            ],
          ),
          Expanded(
            child: TabBarView(children: [
              _KeepAlive(_list(_orders, _orderTab)),
              _KeepAlive(_list(_products, _productTab)),
              if (_admin) _KeepAlive(_list(_sellers, _sellerTab)),
            ]),
          ),
        ]),
      );

  Widget _list<T>(Stream<List<T>> stream, Widget Function(List<T>) build) =>
      StreamBuilder(
        stream: stream,
        builder: (_, s) => s.hasError
            ? const FashionMessage(Icons.cloud_off_rounded,
                'This could not be loaded. If it keeps happening, the newest database rules may not be published yet.')
            : s.hasData
                ? build(s.data!)
                : Center(child: CircularProgressIndicator(color: Dash.accent)),
      );

  // ── Orders ──
  Widget _orderTab(List<FashionOrder> all) {
    final shown = switch (_show) {
      'open' => all.where((o) => o.open).toList(),
      'owed' => all.where((o) => o.owedToSeller).toList(),
      _ => all,
    };
    final owed = <String, double>{};
    if (_show == 'owed') {
      for (final o in shown) {
        final key = '${o.vendorName}|${o.currency}';
        owed[key] = (owed[key] ?? 0) + o.total;
      }
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      Wrap(spacing: 8, children: [
        for (final (show, label) in [
          ('open', 'To do'),
          ('all', 'All orders'),
          ('owed', _admin ? 'Owed to sellers' : 'Owed to you'),
        ])
          ChoiceChip(
              label: Text(label),
              selected: _show == show,
              onSelected: (_) => setState(() => _show = show)),
      ]),
      if (_admin)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => FashionPayDetails(service: _service))),
              icon: const Icon(Icons.account_balance_wallet_outlined, size: 19),
              label: const Text('How customers pay TEHCS')),
        ),
      const SizedBox(height: 10),
      if (shown.isEmpty)
        FashionMessage(
            Icons.receipt_long_outlined,
            switch (_show) {
              'open' => 'No orders to do right now.',
              'owed' => _admin
                  ? 'Nothing to pay to sellers right now.'
                  : 'TEHCS owes you nothing right now.',
              _ => 'No orders yet.',
            }),
      for (final e in owed.entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
              '${e.key.split('|').first}: ${fashionMoney(e.value, e.key.split('|').last)}',
              style: _title),
        ),
      for (final o in shown)
        FashionOrderCard(
            order: o, service: _service, manage: true, seller: !_admin),
    ]);
  }

  // ── Products ──
  Future<void> _edit([FashionProduct? p]) async {
    final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => FashionProductForm(
                service: _service, product: p, shop: widget.shop)));
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Product saved')));
    }
  }

  Future<void> _delete(FashionProduct p) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this product?'),
        content: Text(
            '${p.name} and its photos will be gone for good. To take it out of the shop for a while, hide it instead.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep it')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child:
                  const Text('Delete', style: TextStyle(color: AppTheme.red))),
        ],
      ),
    );
    if (yes == true && mounted) {
      await fashionDo(context, () => _service.deleteProduct(p),
          done: 'Product deleted');
    }
  }

  Widget _productTab(List<FashionProduct> all) {
    final q = _find.trim().toLowerCase();
    final shown = [
      for (final p in all)
        if ('${p.name} ${p.category} ${p.vendorName}'.toLowerCase().contains(q))
          p
    ];
    return ListView(padding: const EdgeInsets.all(16), children: [
      FilledButton.icon(
          style: fashionButton(),
          onPressed: _edit,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add a product')),
      const SizedBox(height: 12),
      if (all.length > 5)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
              onChanged: (v) => setState(() => _find = v),
              decoration: const InputDecoration(
                  hintText: 'Find a product',
                  prefixIcon: Icon(Icons.search_rounded))),
        ),
      if (shown.isEmpty)
        FashionMessage(Icons.checkroom_rounded,
            all.isEmpty ? 'No products yet. Add your first one.' : 'No match.'),
      for (final p in shown) _productRow(p),
    ]);
  }

  Widget _productRow(FashionProduct p) => _Card(
        child: Row(children: [
          ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: FashionPhoto(p.images.firstOrNull, width: 54, height: 64)),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name, style: _title),
              Text(
                  [
                    if (p.onRequest) 'Ask for price',
                    if (p.priceGhs != null) fashionMoney(p.priceGhs!, 'GHS'),
                    if (p.priceGbp != null) fashionMoney(p.priceGbp!, 'GBP'),
                    p.madeToOrder
                        ? 'Made to order'
                        : p.soldOut
                            ? 'Sold out'
                            : '${p.stock} in stock',
                  ].join(' · '),
                  style: _small),
              Text(
                  [
                    p.category,
                    if (_admin) p.vendorName,
                    if (!p.active) 'Hidden',
                  ].join(' · '),
                  style: _small),
            ]),
          ),
          PopupMenuButton<String>(
            tooltip: 'Options for ${p.name}',
            iconColor: Dash.accent,
            onSelected: (v) => switch (v) {
              'edit' => _edit(p),
              'delete' => _delete(p),
              _ => fashionDo(context, () => _service.setActive(p, !p.active),
                  done: p.active
                      ? 'Hidden from customers'
                      : 'Customers can see it again'),
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'edit', child: Text('Edit')),
              PopupMenuItem(
                  value: 'hide',
                  child: Text(p.active ? 'Hide from shop' : 'Show in shop')),
              const PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ]),
      );

  // ── Sellers ──
  Widget _sellerTab(List<FashionVendor> all) {
    final list = [
      ...all.where((v) => v.status == 'pending'),
      ...all.where((v) => v.status != 'pending')
    ];
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (list.isEmpty)
        const FashionMessage(Icons.storefront_outlined,
            'Nobody has asked to sell yet. Customers can ask under “Sell with us” in Fashion.'),
      for (final v in list)
        _Card(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v.shopName, style: _title),
            Text(
                switch (v.status) {
                  'approved' => 'Approved seller',
                  'suspended' => 'Paused: their products are hidden',
                  _ => 'Waiting for your approval',
                },
                style: _small.copyWith(
                    fontWeight: FontWeight.w600,
                    color:
                        v.status == 'pending' ? kFashionColor : Dash.textMid)),
            const SizedBox(height: 6),
            SelectableText(
                [v.about, v.phone, v.email]
                    .where((x) => x.isNotEmpty)
                    .join('\n'),
                style: _small),
            Wrap(spacing: 8, children: [
              if (v.status != 'approved')
                TextButton(
                    onPressed: () => _seller(v, 'approved'),
                    child: const Text('Approve')),
              if (v.status != 'suspended')
                TextButton(
                    onPressed: () => _seller(v, 'suspended'),
                    child: Text(v.status == 'pending' ? 'Decline' : 'Pause',
                        style: const TextStyle(color: AppTheme.red))),
            ]),
          ]),
        ),
    ]);
  }

  Future<void> _seller(FashionVendor v, String status) =>
      fashionDo(context, () => _service.setSellerStatus(v, status),
          done: status == 'approved'
              ? '${v.shopName} can sell now'
              : '${v.shopName} cannot sell now');

  TextStyle get _title => GoogleFonts.poppins(
      fontSize: 14.5, fontWeight: FontWeight.w600, color: Dash.text);
  TextStyle get _small =>
      GoogleFonts.inter(fontSize: 13, height: 1.4, color: Dash.textMid);
}

/// The admin types once how customers pay TEHCS. Every order then shows it.
class FashionPayDetails extends StatefulWidget {
  final FashionService service;
  const FashionPayDetails({super.key, required this.service});

  @override
  State<FashionPayDetails> createState() => _FashionPayDetailsState();
}

class _FashionPayDetailsState extends State<FashionPayDetails> {
  static final _ways = [
    for (final r in AppRegion.all)
      for (final p in fashionPayments(r, delivery: true, cash: false))
        (
          key: FashionService.payDetailsKey(currencyOf(r), p),
          label: '$p (${r.name})'
        ),
  ];
  late final _boxes = {for (final w in _ways) w.key: TextEditingController()};
  bool _ready = false, _saving = false;

  @override
  void initState() {
    super.initState();
    widget.service.payDetailsNow().then((d) {
      if (!mounted) return;
      _boxes.forEach((k, c) => c.text = d[k] ?? '');
      setState(() => _ready = true);
    }).catchError((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('This could not be loaded. Please try again.')));
      Navigator.pop(context);
    });
  }

  @override
  void dispose() {
    for (final c in _boxes.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final ok = await fashionDo(
        context,
        () => widget.service.savePayDetails({
              for (final e in _boxes.entries) e.key: e.value.text.trim()
            }..removeWhere((_, v) => v.isEmpty)),
        done: 'Payment details saved');
    if (!mounted) return;
    ok ? Navigator.pop(context) : setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Dash.bg,
        appBar: AppBar(title: const Text('How customers pay TEHCS')),
        body: !_ready
            ? Center(child: CircularProgressIndicator(color: Dash.accent))
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                          'Customers see these once their order is confirmed. All money comes to TEHCS, also for sellers’ products.',
                          style: GoogleFonts.inter(
                              fontSize: 14, height: 1.45, color: Dash.textMid)),
                      const SizedBox(height: 16),
                      for (final w in _ways)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: TextField(
                              controller: _boxes[w.key],
                              minLines: 1,
                              maxLines: 4,
                              maxLength: 500,
                              decoration: InputDecoration(
                                  labelText: w.label,
                                  hintText: w.key.contains('Bank')
                                      ? 'Bank, account name and number'
                                      : 'Number and name',
                                  counterText: '')),
                        ),
                      ElevatedButton(
                          onPressed: _saving ? null : _save,
                          child: Text(_saving ? 'Saving…' : 'Save')),
                    ]),
              ),
      );
}

class _KeepAlive extends StatefulWidget {
  final Widget child;
  const _KeepAlive(this.child);
  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: Dash.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Dash.border)),
        child: child,
      );
}

class _VariantRow {
  final TextEditingController size, colour, qty;
  _VariantRow([FashionVariant? v])
      : size = TextEditingController(text: v?.size),
        colour = TextEditingController(text: v?.colour),
        qty = TextEditingController(text: v?.qty?.toString());
  void dispose() {
    size.dispose();
    colour.dispose();
    qty.dispose();
  }
}

/// Add or edit one product. Pops true once it is saved.
class FashionProductForm extends StatefulWidget {
  final FashionService service;
  final FashionProduct? product;

  /// The seller's shop, or null when TEHCS adds its own product.
  final FashionVendor? shop;
  const FashionProductForm(
      {super.key, required this.service, this.product, this.shop});

  @override
  State<FashionProductForm> createState() => _FashionProductFormState();
}

class _FashionProductFormState extends State<FashionProductForm> {
  static const _maxVariants = 40;
  final _form = GlobalKey<FormState>();
  late final _old = widget.product;
  late final _name = TextEditingController(text: _old?.name);
  late final _description = TextEditingController(text: _old?.description);
  late final _ghs = TextEditingController(text: _number(_old?.priceGhs));
  late final _gbp = TextEditingController(text: _number(_old?.priceGbp));
  late final _rows = [
    for (final v in _old?.variants ?? const [FashionVariant()]) _VariantRow(v)
  ];
  late String? _category =
      fashionCategories.contains(_old?.category) ? _old!.category : null;
  late bool _madeToOrder = _old?.madeToOrder ?? false;
  late bool _best = _old?.best ?? false;
  late final _kept = [...?_old?.images];
  final _removed = <String>[];
  final _new = <Uint8List>[];
  bool _saving = false;
  String? _error;

  static String _number(double? n) => n == null
      ? ''
      : n == n.roundToDouble()
          ? '${n.round()}'
          : '$n';

  /// Accepts "1,200.50" as well as "1200.50".
  static double? _parse(String s) =>
      double.tryParse(s.replaceAll(',', '').trim());

  @override
  void dispose() {
    for (final c in [_name, _description, _ghs, _gbp]) {
      c.dispose();
    }
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    final room = fashionMaxPhotos - _kept.length - _new.length;
    try {
      final picker = ImagePicker();
      final files = source == ImageSource.camera || room == 1
          ? [
              await picker.pickImage(
                  source: source, imageQuality: 80, maxWidth: 1400)
            ]
          : await picker.pickMultiImage(
              imageQuality: 80, maxWidth: 1400, limit: room);
      final photos = [
        for (final f in files.take(room))
          if (f != null) await f.readAsBytes()
      ];
      if (mounted) setState(() => _new.addAll(photos));
    } catch (_) {
      if (mounted) setState(() => _error = 'The photo could not be opened.');
    }
  }

  List<FashionVariant> get _variants => [
        for (final r in _rows)
          FashionVariant(
              size: r.size.text.trim(),
              colour: r.colour.text.trim(),
              qty: _madeToOrder ? null : int.tryParse(r.qty.text.trim()) ?? 0)
      ];

  Future<void> _save() async {
    if (_saving) return;
    final variants = _variants;
    String? problem;
    if (!_form.currentState!.validate()) {
      problem = 'Please check the boxes marked in red.';
    } else if (_kept.isEmpty && _new.isEmpty) {
      problem = 'Please add at least one photo.';
    } else if ({for (final v in variants) v.label.toLowerCase()}.length !=
        variants.length) {
      problem = 'The same size and colour is listed twice.';
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.service.saveProduct(
          FashionProduct(
            id: _old?.id ?? '',
            name: _name.text.trim(),
            description: _description.text.trim(),
            category: _category!,
            vendorId: _old?.vendorId ?? widget.shop?.id ?? '',
            vendorName: widget.shop?.shopName ?? _old?.vendorName ?? 'TEHCS',
            priceGhs: _parse(_ghs.text),
            priceGbp: _parse(_gbp.text),
            images: _kept,
            variants: variants,
            active: _old?.active ?? true,
            best: _best,
          ),
          newPhotos: _new,
          removed: _removed);
      if (mounted) Navigator.pop(context, true);
      return;
    } on FashionException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'The product could not be saved. Please try again.';
    }
    if (mounted) setState(() => _saving = false);
  }

  Widget _gap(Widget child) =>
      Padding(padding: const EdgeInsets.only(bottom: 14), child: child);

  Widget _price(TextEditingController c, String label) => _gap(TextFormField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label),
        validator: (v) {
          if ((v ?? '').trim().isEmpty) return null;
          final n = _parse(v!);
          return n == null || !n.isFinite || n <= 0
              ? 'Enter a price above 0, or leave it empty.'
              : null;
        },
      ));

  Widget _heading(String t, [String? hint]) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t,
              style: GoogleFonts.poppins(
                  fontSize: 16, fontWeight: FontWeight.w700, color: Dash.text)),
          if (hint != null)
            Text(hint,
                style: GoogleFonts.inter(
                    fontSize: 13, height: 1.4, color: Dash.textMid)),
        ]),
      );

  Widget _thumb(Widget image, VoidCallback remove) =>
      Stack(clipBehavior: Clip.none, children: [
        ClipRRect(borderRadius: BorderRadius.circular(12), child: image),
        Positioned(
          right: 2,
          top: 2,
          child: IconButton.filled(
              tooltip: 'Remove photo',
              style: IconButton.styleFrom(
                  backgroundColor: Colors.black.withValues(alpha: .7),
                  foregroundColor: Colors.white),
              visualDensity: VisualDensity.compact,
              iconSize: 16,
              onPressed: _saving ? null : () => setState(remove),
              icon: const Icon(Icons.close_rounded)),
        ),
      ]);

  Widget _variantRow(int i) {
    final r = _rows[i];
    return _gap(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
          flex: 3,
          child: TextFormField(
              controller: r.size,
              decoration: const InputDecoration(labelText: 'Size'),
              validator: (v) =>
                  (v ?? '').trim().length > 30 ? 'Too long' : null)),
      const SizedBox(width: 8),
      Expanded(
          flex: 3,
          child: TextFormField(
              controller: r.colour,
              decoration: const InputDecoration(labelText: 'Colour'),
              validator: (v) =>
                  (v ?? '').trim().length > 30 ? 'Too long' : null)),
      if (!_madeToOrder) ...[
        const SizedBox(width: 8),
        Expanded(
            flex: 2,
            child: TextFormField(
                controller: r.qty,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Stock'),
                validator: (v) {
                  final n = int.tryParse((v ?? '').trim());
                  return n == null || n < 0 || n > 100000 ? 'How many?' : null;
                })),
      ],
      if (_rows.length > 1)
        IconButton(
            tooltip: 'Remove this size and colour',
            onPressed: () => setState(() => _rows.removeAt(i).dispose()),
            icon: const Icon(Icons.close_rounded, color: AppTheme.red)),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final photos = _kept.length + _new.length;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: Dash.bg,
        appBar: AppBar(
            title: Text(_old == null ? 'Add a product' : 'Edit product')),
        body: Form(
          key: _form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _heading('Photos',
                      'Up to $fashionMaxPhotos. The first one shows in the shop.'),
                  if (photos > 0)
                    _gap(Wrap(spacing: 10, runSpacing: 10, children: [
                      for (final u in _kept)
                        _thumb(FashionPhoto(u, width: 96, height: 112), () {
                          _kept.remove(u);
                          _removed.add(u);
                        }),
                      for (final b in _new)
                        _thumb(
                            Image.memory(b,
                                width: 96, height: 112, fit: BoxFit.cover),
                            () => _new.remove(b)),
                    ])),
                  if (photos < fashionMaxPhotos)
                    _gap(Wrap(spacing: 8, children: [
                      TextButton.icon(
                          onPressed:
                              _saving ? null : () => _pick(ImageSource.gallery),
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('Choose photos')),
                      TextButton.icon(
                          onPressed:
                              _saving ? null : () => _pick(ImageSource.camera),
                          icon: const Icon(Icons.photo_camera_outlined),
                          label: const Text('Take photo')),
                    ])),
                  _gap(TextFormField(
                      controller: _name,
                      textCapitalization: TextCapitalization.sentences,
                      decoration:
                          const InputDecoration(labelText: 'Product name'),
                      validator: (v) {
                        final t = (v ?? '').trim();
                        if (t.isEmpty) return 'Enter the name.';
                        return t.length > 120 ? 'This is too long.' : null;
                      })),
                  _gap(DropdownButtonFormField<String>(
                      initialValue: _category,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: [
                        for (final c in fashionCategories)
                          DropdownMenuItem(value: c, child: Text(c))
                      ],
                      onChanged: (v) => setState(() => _category = v),
                      validator: (v) =>
                          v == null ? 'Choose a category.' : null)),
                  _gap(TextFormField(
                      controller: _description,
                      minLines: 3,
                      maxLines: 8,
                      textCapitalization: TextCapitalization.sentences,
                      decoration:
                          const InputDecoration(labelText: 'Description'),
                      validator: (v) => (v ?? '').trim().length > 2000
                          ? 'This is too long.'
                          : null)),
                  _heading('Price',
                      'Fill in the price for each country you sell to. Leave both empty and customers ask for a price.'),
                  _price(_ghs, 'Ghana (GH₵)'),
                  _price(_gbp, 'United Kingdom (£)'),
                  _heading('Sizes, colours and stock',
                      'Add a line for each one. Leave size or colour empty if it has none.'),
                  SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _madeToOrder,
                      onChanged: (v) => setState(() => _madeToOrder = v),
                      title: Text('Made to order',
                          style: GoogleFonts.inter(
                              fontWeight: FontWeight.w600, color: Dash.text)),
                      subtitle: Text(
                          'Custom wear, so there is no stock to count',
                          style: GoogleFonts.inter(
                              fontSize: 13, color: Dash.textMid))),
                  const SizedBox(height: 6),
                  for (var i = 0; i < _rows.length; i++) _variantRow(i),
                  if (_rows.length < _maxVariants)
                    TextButton.icon(
                        onPressed: () =>
                            setState(() => _rows.add(_VariantRow())),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Add another size or colour')),
                  if (widget.shop == null)
                    SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _best,
                        onChanged: (v) => setState(() => _best = v),
                        title: Text('Best seller',
                            style: GoogleFonts.inter(
                                fontWeight: FontWeight.w600, color: Dash.text)),
                        subtitle: Text('Show it under Best sellers in the shop',
                            style: GoogleFonts.inter(
                                fontSize: 13, color: Dash.textMid))),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(_error!,
                            style: GoogleFonts.inter(
                                fontWeight: FontWeight.w600,
                                color: AppTheme.red)),
                      ),
                    ),
                  const SizedBox(height: 10),
                  ElevatedButton(
                    onPressed: _saving ? null : _save,
                    child: Text(_saving ? 'Saving…' : 'Save product'),
                  ),
                ]),
          ),
        ),
      ),
    );
  }
}
