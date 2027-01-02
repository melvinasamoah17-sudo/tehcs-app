import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/region_service.dart';
import '../../services/store_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/dash_theme.dart';
import 'store_widgets.dart';

/// Admin panel page: add, edit and delete store products.
class StoreAdmin extends StatefulWidget {
  final StoreService? service;
  final String email;
  const StoreAdmin({super.key, this.service, this.email = ''});

  @override
  State<StoreAdmin> createState() => _StoreAdminState();
}

class _StoreAdminState extends State<StoreAdmin> {
  late final _service = widget.service ?? StoreService.instance;
  late final _email = TextEditingController(text: widget.email);
  final _password = TextEditingController();
  final _search = TextEditingController();
  bool _busy = false, _hidePassword = true;
  String? _error, _info;

  @override
  void initState() {
    super.initState();
    if (_service.isOwner) _load();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _search.dispose();
    super.dispose();
  }

  /// Runs [job], showing progress and any problem on the page.
  Future<bool> _run(Future<void> Function() job) async {
    if (_busy) return false;
    setState(() {
      _busy = true;
      _error = _info = null;
    });
    String? error;
    try {
      await job();
    } on StoreException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Something went wrong. Please try again.';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
    return error == null;
  }

  Future<bool> _load() => _run(_service.load);

  Future<void> _signIn() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Enter the store email and password.');
      return;
    }
    FocusScope.of(context).unfocus();
    final ok = await _run(() => _service.signIn(_email.text, _password.text));
    if (!ok || !mounted) return;
    _password.clear();
    await _load();
  }

  Future<void> _forgot() async {
    if (_email.text.trim().isEmpty) {
      setState(() => _error = 'Enter the store email first.');
      return;
    }
    final ok = await _run(() => _service.sendPasswordReset(_email.text));
    if (ok && mounted) {
      setState(() => _info =
          'If that store account exists, a reset link is on its way to ${_email.text.trim()}.');
    }
  }

  Future<void> _edit([StoreProduct? p]) async {
    final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => StoreProductForm(service: _service, product: p)));
    if (!mounted) return;
    if (saved == true) {
      final ok = await _load();
      if (ok && mounted) {
        setState(() => _info = p == null ? 'Product added.' : 'Product saved.');
      }
    } else {
      setState(() {}); // the store session may have ended
    }
  }

  Future<void> _delete(StoreProduct p) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${p.name}?'),
        content: const Text(
            'It will be removed from the app and the store website. This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep it')),
          FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.red, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final ok = await _run(() => _service.delete(p));
    if (ok && mounted) setState(() => _info = '${p.name} was deleted.');
  }

  @override
  Widget build(BuildContext context) =>
      _service.isOwner ? _products() : _signInForm();

  Widget _status() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_busy) const LinearProgressIndicator(minHeight: 3),
        for (final (text, color) in [
          (_error, AppTheme.red),
          (_info, AppTheme.green)
        ])
          if (text != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(text,
                  style: GoogleFonts.inter(
                      fontSize: 14, fontWeight: FontWeight.w600, color: color)),
            ),
      ]);

  Widget _signInForm() => SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Sign in to the store',
              style: GoogleFonts.poppins(
                  fontSize: 18, fontWeight: FontWeight.w700, color: Dash.text)),
          const SizedBox(height: 4),
          Text(
              'Use the same email and password as the owner page on the store website.',
              style: GoogleFonts.inter(fontSize: 14, color: Dash.textMid)),
          const SizedBox(height: 16),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Store email'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            obscureText: _hidePassword,
            onSubmitted: (_) => _signIn(),
            decoration: InputDecoration(
              labelText: 'Store password',
              suffixIcon: IconButton(
                tooltip: _hidePassword ? 'Show password' : 'Hide password',
                icon: Icon(_hidePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined),
                onPressed: () => setState(() => _hidePassword = !_hidePassword),
              ),
            ),
          ),
          const SizedBox(height: 8),
          _status(),
          const SizedBox(height: 8),
          ElevatedButton(
              onPressed: _busy ? null : _signIn, child: const Text('Sign in')),
          TextButton(
              onPressed: _busy ? null : _forgot,
              child: const Text('Forgot store password?')),
        ]),
      );

  Widget _products() => ValueListenableBuilder(
        valueListenable: _service.products,
        builder: (context, all, _) {
          final query = _search.text.trim().toLowerCase();
          final shown = (all ?? [])
              .where((p) =>
                  '${p.name} ${p.category}'.toLowerCase().contains(query))
              .toList();
          return Column(children: [
            // Outside the list, so messages stay visible while scrolled down.
            Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _status()),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: shown.length + 1,
                  itemBuilder: (_, i) =>
                      i == 0 ? _top(all, shown.length) : _row(shown[i - 1]),
                ),
              ),
            ),
          ]);
        },
      );

  Widget _top(List<StoreProduct>? all, int shown) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ElevatedButton.icon(
          onPressed: _busy ? null : _edit,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add a product'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _search,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
              hintText: 'Find a product',
              prefixIcon: Icon(Icons.search_rounded)),
        ),
        const SizedBox(height: 8),
        Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                  all == null
                      ? 'Loading products…'
                      : '$shown product${shown == 1 ? '' : 's'}',
                  style: GoogleFonts.inter(fontSize: 13, color: Dash.textMid)),
              TextButton(
                onPressed:
                    _busy ? null : () => setState(() => _service.signOut()),
                child: const Text('Sign out of store'),
              ),
            ]),
      ]);

  Widget _row(StoreProduct p) {
    final details = [
      p.priceGhs == null
          ? 'No GH₵ price'
          : storeMoney(p.priceGhs!, AppRegion.ghana),
      p.priceGbp == null ? '£ by today’s rate' : storeMoney(p.priceGbp!, AppRegion.uk),
      p.stock == null
          ? 'Stock not counted'
          : p.soldOut
              ? 'Sold out'
              : '${p.stock} in stock',
    ].join(' · ');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(10, 10, 2, 10),
      decoration: BoxDecoration(
          color: Dash.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Dash.border)),
      child: Row(children: [
        ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: StorePhoto(p.imageUrl, size: 54)),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.name,
                style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Dash.text)),
            Text(details,
                style: GoogleFonts.inter(fontSize: 12.5, color: Dash.textMid)),
          ]),
        ),
        IconButton(
            tooltip: 'Edit ${p.name}',
            onPressed: _busy ? null : () => _edit(p),
            icon: Icon(Icons.edit_outlined, color: Dash.accent)),
        IconButton(
            tooltip: 'Delete ${p.name}',
            onPressed: _busy ? null : () => _delete(p),
            icon:
                const Icon(Icons.delete_outline_rounded, color: AppTheme.red)),
      ]),
    );
  }
}

/// Add or edit one product. Pops true once it is saved.
class StoreProductForm extends StatefulWidget {
  final StoreService service;
  final StoreProduct? product;
  const StoreProductForm({super.key, required this.service, this.product});

  @override
  State<StoreProductForm> createState() => _StoreProductFormState();
}

class _StoreProductFormState extends State<StoreProductForm> {
  final _form = GlobalKey<FormState>();
  late final _old = widget.product;
  late final _name = TextEditingController(text: _old?.name);
  late final _category = TextEditingController(text: _old?.category);
  late final _unit = TextEditingController(text: _old?.unit);
  late final _description = TextEditingController(text: _old?.description);
  late final _ghs = TextEditingController(text: _number(_old?.priceGhs));
  late final _gbp = TextEditingController(text: _number(_old?.priceGbp));
  late final _wasGhs = TextEditingController(text: _number(_old?.wasGhs));
  late final _wasGbp = TextEditingController(text: _number(_old?.wasGbp));
  late final _stock = TextEditingController(text: _old?.stock?.toString());
  Uint8List? _photo;
  bool _saving = false;
  String? _error;

  static String _number(double? n) => n == null
      ? ''
      : n == n.roundToDouble()
          ? '${n.round()}'
          : '$n';

  /// Accepts "1,200.50" as well as "1200.50".
  static double? _parse(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '').trim());

  @override
  void dispose() {
    for (final c in [
      _name, _category, _unit, _description, //
      _ghs, _gbp, _wasGhs, _wasGbp, _stock
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final x = await ImagePicker()
          .pickImage(source: source, imageQuality: 80, maxWidth: 1400);
      if (x == null) return;
      final bytes = await x.readAsBytes();
      if (mounted) setState(() => _photo = bytes);
    } catch (_) {
      if (mounted) setState(() => _error = 'The photo could not be opened.');
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_form.currentState!.validate()) {
      setState(() => _error = 'Please check the boxes marked in red.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.service.save(
          StoreProduct(
            id: _old?.id ?? '',
            name: _name.text.trim(),
            category: _category.text.trim(),
            unit: _unit.text.trim(),
            description: _description.text.trim(),
            priceGhs: _parse(_ghs),
            priceGbp: _parse(_gbp),
            wasGhs: _parse(_wasGhs),
            wasGbp: _parse(_wasGbp),
            stock: _parse(_stock)?.floor(),
            imageUrl: _old?.imageUrl,
          ),
          newPhoto: _photo);
      if (mounted) Navigator.pop(context, true);
      return;
    } on StoreException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'The product could not be saved. Please try again.';
    }
    if (mounted) setState(() => _saving = false);
  }

  Widget _field(TextEditingController c, String label,
          {String? hint, int lines = 1, String? Function(String)? check}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          controller: c,
          minLines: 1,
          maxLines: lines,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
              labelText: label, helperText: hint, helperMaxLines: 2),
          validator: (v) => check?.call((v ?? '').trim()),
        ),
      );

  Widget _numberField(TextEditingController c, String label,
          {String? hint, bool required = false, bool whole = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          controller: c,
          keyboardType: TextInputType.numberWithOptions(decimal: !whole),
          decoration: InputDecoration(
              labelText: label, helperText: hint, helperMaxLines: 2),
          validator: (v) {
            if ((v ?? '').trim().isEmpty) {
              return required ? 'Enter a price.' : null;
            }
            final n = _parse(c);
            if (n == null || !n.isFinite || n < 0) return 'Enter a number.';
            if (required && n == 0) return 'Enter a price above 0.';
            if (whole && n != n.floorToDouble()) return 'Use a whole number.';
            return null;
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final categories = (widget.service.products.value ?? [])
        .map((p) => p.category)
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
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
                  Row(children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: _photo == null
                          ? StorePhoto(_old?.imageUrl, size: 96)
                          : Image.memory(_photo!,
                              width: 96, height: 96, fit: BoxFit.cover),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TextButton.icon(
                                onPressed: _saving
                                    ? null
                                    : () => _pick(ImageSource.gallery),
                                icon: const Icon(Icons.photo_library_outlined),
                                label: const Text('Choose photo')),
                            TextButton.icon(
                                onPressed: _saving
                                    ? null
                                    : () => _pick(ImageSource.camera),
                                icon: const Icon(Icons.photo_camera_outlined),
                                label: const Text('Take photo')),
                          ]),
                    ),
                  ]),
                  const SizedBox(height: 16),
                  _field(_name, 'Product name',
                      check: (v) => v.isEmpty ? 'Enter the name.' : null),
                  _field(_category, 'Category (optional)'),
                  if (categories.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Wrap(spacing: 8, children: [
                        for (final c in categories)
                          ActionChip(
                              label: Text(c),
                              onPressed: () => _category.text = c),
                      ]),
                    ),
                  _field(_unit, 'Sold per (optional)',
                      hint: 'For example: 1 kg bag, tin, box'),
                  _numberField(_ghs, 'Price in Ghana cedis (GH₵)',
                      required: true),
                  _numberField(_gbp, 'Price in pounds (£), or empty for today’s rate',
                      hint: 'Leave blank and UK customers ask for the price.'),
                  _numberField(_stock, 'Quantity in stock (optional)',
                      whole: true,
                      hint: 'Blank: not counted. 0: shown as sold out.'),
                  _field(_description, 'Description (optional)',
                      lines: 5,
                      check: (v) =>
                          v.length > 2000 ? 'This is too long.' : null),
                  _numberField(_wasGhs, 'Old price GH₵, if on offer (optional)',
                      hint: 'Shown crossed out next to the new price.'),
                  _numberField(_wasGbp, 'Old price £, if on offer (optional)'),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(_error!,
                          style: GoogleFonts.inter(
                              fontWeight: FontWeight.w600,
                              color: AppTheme.red)),
                    ),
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
