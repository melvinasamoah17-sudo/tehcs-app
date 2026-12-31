import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../services/payment_service.dart';
import '../../theme/dash_theme.dart';

TextStyle get _body => GoogleFonts.inter(fontSize: 14, color: Dash.text);
TextStyle get _small => GoogleFonts.inter(fontSize: 13, color: Dash.textMid);
String _when(DateTime? d) =>
    d == null ? '' : DateFormat('d MMM yyyy, HH:mm').format(d);

Widget _message(IconData icon, String text) => Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 44, color: Dash.textMute),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: _body),
        ]),
      ),
    );

BoxDecoration get _card => BoxDecoration(
    color: Dash.card,
    borderRadius: BorderRadius.circular(14),
    border: Border.all(color: Dash.border));

/// The customer's payments, newest first.
class MyPaymentsScreen extends StatefulWidget {
  final PaymentService? service;
  const MyPaymentsScreen({super.key, this.service});

  @override
  State<MyPaymentsScreen> createState() => _MyPaymentsScreenState();
}

class _MyPaymentsScreenState extends State<MyPaymentsScreen> {
  late final _service = widget.service ?? PaymentService.instance;
  late final _list = _service.mine();

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Dash.page,
        appBar: AppBar(title: const Text('My payments')),
        body: StreamBuilder(
          stream: _list,
          builder: (_, s) {
            if (s.hasError) {
              return _message(Icons.cloud_off_rounded,
                  'Your payments could not be loaded. Check your internet and open this page again.');
            }
            if (!s.hasData) {
              return Center(
                  child: CircularProgressIndicator(color: Dash.accent));
            }
            if (s.data!.isEmpty) {
              return _message(Icons.receipt_long_outlined,
                  'No payments yet. Your receipts show here after you pay.');
            }
            return ListView(padding: const EdgeInsets.all(16), children: [
              for (final p in s.data!) PaymentRow(p, service: _service)
            ]);
          },
        ),
      );
}

/// One payment in a list; opens its receipt.
class PaymentRow extends StatelessWidget {
  final Payment payment;
  final PaymentService? service;

  /// For the admin: also says whose payment it is.
  final bool admin;
  const PaymentRow(this.payment, {super.key, this.service, this.admin = false});

  @override
  Widget build(BuildContext context) {
    final p = payment;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Dash.card,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: Dash.border)),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => ReceiptScreen(id: p.id, service: service))),
          title: Text(p.what,
              style: _body.copyWith(fontWeight: FontWeight.w600)),
          subtitle: Text(
              [
                if (admin && p.customer.isNotEmpty) p.customer,
                _when(p.paidAt ?? p.createdAt),
                p.statusName,
                if (p.duplicate) 'paid twice',
                if (p.disputed) 'the customer’s bank asks it back',
                if (p.test) 'test',
              ].where((x) => x.isNotEmpty).join(' · '),
              style: _small),
          trailing: Text('${p.money}',
              style: GoogleFonts.poppins(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: Dash.text)),
        ),
      ),
    );
  }
}

class ReceiptScreen extends StatefulWidget {
  final String id;
  final PaymentService? service;
  const ReceiptScreen({super.key, required this.id, this.service});

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> {
  late final _payment =
      (widget.service ?? PaymentService.instance).one(widget.id);

  Widget _row(String label, String value, {bool strong = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 2, child: Text(label, style: _small)),
          Expanded(
              flex: 3,
              child: Text(value,
                  textAlign: TextAlign.end,
                  style: strong
                      ? _body.copyWith(
                          fontSize: 17, fontWeight: FontWeight.w700)
                      : _body)),
        ]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Dash.page,
        appBar: AppBar(title: const Text('Receipt')),
        body: StreamBuilder(
          stream: _payment,
          builder: (_, s) {
            if (s.hasError) {
              return _message(Icons.cloud_off_rounded,
                  'This receipt could not be loaded. Check your internet and try again.');
            }
            if (s.connectionState == ConnectionState.waiting) {
              return Center(
                  child: CircularProgressIndicator(color: Dash.accent));
            }
            final p = s.data;
            if (p == null) {
              return _message(Icons.receipt_long_outlined,
                  'This receipt is not available. Please contact TEHCS.');
            }
            return ListView(padding: const EdgeInsets.all(16), children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: _card,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('TEHCS',
                          style: GoogleFonts.poppins(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: Dash.accent)),
                      Text('Twitch Empire Home Care Service', style: _small),
                      const SizedBox(height: 12),
                      Divider(color: Dash.border),
                      _row('Receipt number', p.ref),
                      _row('For', p.what),
                      if (p.customer.isNotEmpty) _row('Name', p.customer),
                      _row('Date', _when(p.paidAt ?? p.createdAt)),
                      if (p.method.isNotEmpty) _row('Paid with', p.method),
                      _row('Status', p.statusName),
                      Divider(color: Dash.border),
                      if (p.parts.length > 1)
                        for (final x in p.parts)
                          _row(x.name, '${Money(x.amount, p.currency)}'),
                      _row('Total', '${p.money}', strong: true),
                      if (p.refunded > 0)
                        _row('Given back', '${Money(p.refunded, p.currency)}'),
                      if (p.test) ...[
                        const SizedBox(height: 10),
                        Text('This was a test. No real money was taken.',
                            style: _small.copyWith(color: Dash.red)),
                      ],
                    ]),
              ),
            ]);
          },
        ),
      );
}

/// The admin's Finance page: what came in, from the payment records.
class PaymentsOverview extends StatefulWidget {
  final PaymentService? service;
  const PaymentsOverview({super.key, this.service});

  @override
  State<PaymentsOverview> createState() => _PaymentsOverviewState();
}

class _PaymentsOverviewState extends State<PaymentsOverview> {
  late final _service = widget.service ?? PaymentService.instance;
  late final _list = _service.all();

  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: _list,
        builder: (_, s) {
          if (s.hasError) {
            return _message(Icons.cloud_off_rounded,
                'The payments could not be loaded. Check your internet and that the newest database rules are published.');
          }
          if (!s.hasData) {
            return Center(child: CircularProgressIndicator(color: Dash.accent));
          }
          final now = DateTime.now();
          final month = [
            for (final p in s.data!)
              if (p.real &&
                  !p.test &&
                  p.paidAt?.year == now.year &&
                  p.paidAt?.month == now.month)
                p
          ];
          return ListView(padding: const EdgeInsets.all(16), children: [
            Text('Received in ${DateFormat('MMMM').format(now)}',
                style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Dash.text)),
            const SizedBox(height: 10),
            for (final (code, name) in const [
              ('GBP', 'United Kingdom'),
              ('GHS', 'Ghana')
            ])
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(16),
                decoration: _card,
                child: Row(children: [
                  Expanded(child: Text(name, style: _body)),
                  Text(
                      '${Money(month.where((p) => p.currency == code).fold(0, (a, p) => a + p.kept.amount), code)}',
                      style: GoogleFonts.poppins(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: Dash.accent)),
                ]),
              ),
            Text(
                'After money given back. To give money back or record cash, use Payments on the management site.',
                style: _small),
            const SizedBox(height: 18),
            if (s.data!.isEmpty)
              _message(Icons.payments_outlined, 'No payments yet.')
            else
              for (final p in s.data!)
                PaymentRow(p, service: _service, admin: true),
          ]);
        },
      );
}
