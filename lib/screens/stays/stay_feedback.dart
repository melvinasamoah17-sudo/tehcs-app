import 'package:flutter/material.dart';

import '../../services/stay_booking.dart';
import '../../services/stay_money.dart';
import '../../services/stay_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/dash_theme.dart';
import 'stay_widgets.dart';

// What guests tell after or during a stay: reviews for everyone, problems for
// TEHCS only.

class StayStars extends StatelessWidget {
  final int rating;
  const StayStars(this.rating, {super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$rating of 5 stars',
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 1; i <= 5; i++)
            Icon(i <= rating ? Icons.star_rounded : Icons.star_outline_rounded,
                size: 18, color: stayInk),
        ]),
      );
}

/// The reviews of one place: the newest few, then all of them.
class StayReviews extends StatefulWidget {
  final StayService service;
  final String propertyId;
  const StayReviews(
      {super.key, required this.service, required this.propertyId});

  @override
  State<StayReviews> createState() => _StayReviewsState();
}

class _StayReviewsState extends State<StayReviews> {
  late final _list = widget.service.reviewsOf(widget.propertyId);
  bool _all = false;

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _list,
        builder: (context, s) {
          if (s.hasError) {
            return Text('The reviews could not be loaded.', style: stayBody);
          }
          final list = s.data;
          if (list == null) return Text('Loading…', style: stayBody);
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final r in _all ? list : list.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      StayStars(r.rating),
                      if (r.comment.isNotEmpty)
                        Text(r.comment,
                            style: stayBody.copyWith(color: Dash.text)),
                      Text(
                          [
                            r.name,
                            if (r.createdAt case final d?)
                              '${stayMonths[d.month - 1]} ${d.year}',
                          ].where((t) => t.isNotEmpty).join(' · '),
                          style: staySmall),
                    ]),
              ),
            if (!_all && list.length > 3)
              TextButton(
                  style: TextButton.styleFrom(
                      foregroundColor: stayInk, padding: EdgeInsets.zero),
                  onPressed: () => setState(() => _all = true),
                  child: Text('Show all ${list.length} reviews')),
          ]);
        },
      );
}

/// A problem the guest told, with the answer of TEHCS.
class StayComplaintBox extends StatelessWidget {
  final StayComplaint complaint;
  const StayComplaintBox(this.complaint, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = complaint;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: Dash.page, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${c.open ? 'Problem sent' : 'Problem solved'}: ${c.kind}',
            style: staySmall.copyWith(
                fontWeight: FontWeight.w700, color: Dash.text)),
        Text(c.text, style: staySmall),
        const SizedBox(height: 4),
        Text(
            c.answer.isEmpty
                ? 'TEHCS is looking at it and will answer you here.'
                : 'TEHCS: ${c.answer}',
            style: stayBody.copyWith(color: Dash.text)),
      ]),
    );
  }
}

Future<void> reviewStay(BuildContext context, StayService service,
        StayBooking b, StayReview? old) =>
    showDialog(
        context: context,
        builder: (_) => _ReviewDialog(service, b, old));

Future<void> reportStayProblem(
        BuildContext context, StayService service, StayBooking b) =>
    showDialog(
        context: context, builder: (_) => _ProblemDialog(service, b));

class _ReviewDialog extends StatefulWidget {
  final StayService service;
  final StayBooking booking;
  final StayReview? old;
  const _ReviewDialog(this.service, this.booking, this.old);

  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  late int _stars = widget.old?.rating ?? 0;
  late final _text = TextEditingController(text: widget.old?.comment);
  bool _busy = false, _asked = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_stars == 0) return setState(() => _asked = true);
    setState(() => _busy = true);
    final ok = await stayDo(
        context,
        () => widget.service.review(widget.booking, _stars, _text.text.trim(),
            again: widget.old != null),
        done: 'Thank you for your review');
    if (!mounted) return;
    ok ? Navigator.pop(context) : setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text('How was “${widget.booking.title}”?'),
        content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(children: [
                for (var i = 1; i <= 5; i++)
                  IconButton(
                      tooltip: i == 1 ? '1 star' : '$i stars',
                      isSelected: i <= _stars,
                      onPressed: () => setState(() => _stars = i),
                      icon: Icon(
                          i <= _stars
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          color: stayInk)),
              ]),
              if (_asked && _stars == 0)
                const Text('Please tap the stars first.',
                    style: TextStyle(color: AppTheme.red)),
              const SizedBox(height: 8),
              TextField(
                  controller: _text,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 1000,
                  decoration: const InputDecoration(
                      labelText: 'What should other guests know?')),
              Text('Everyone can read this, with your first name.',
                  style: staySmall),
            ]),
        actions: [
          TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: const Text('Close')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: kStayColor),
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'Please wait…' : 'Send review')),
        ],
      );
}

class _ProblemDialog extends StatefulWidget {
  final StayService service;
  final StayBooking booking;
  const _ProblemDialog(this.service, this.booking);

  @override
  State<_ProblemDialog> createState() => _ProblemDialogState();
}

class _ProblemDialogState extends State<_ProblemDialog> {
  final _form = GlobalKey<FormState>();
  final _text = TextEditingController();
  String? _kind;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final ok = await stayDo(
        context,
        () =>
            widget.service.complain(widget.booking, _kind!, _text.text.trim()),
        done: 'TEHCS got your message and will answer you');
    if (!mounted) return;
    ok ? Navigator.pop(context) : setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Report a problem'),
        content: Form(
          key: _form,
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                    'Only TEHCS reads this, not the host. In danger? Call 112 in Ghana or 999 in the UK first.',
                    style: stayBody),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                    isExpanded: true,
                    decoration:
                        const InputDecoration(labelText: 'What is wrong?'),
                    items: [
                      for (final k in stayProblems)
                        DropdownMenuItem(
                            value: k,
                            child: Text(k, overflow: TextOverflow.ellipsis))
                    ],
                    onChanged: (v) => _kind = v,
                    validator: (v) => v == null ? 'Please choose one.' : null),
                const SizedBox(height: 12),
                TextFormField(
                    controller: _text,
                    minLines: 3,
                    maxLines: 6,
                    maxLength: 2000,
                    decoration:
                        const InputDecoration(labelText: 'What happened?'),
                    validator: (v) => (v ?? '').trim().isEmpty
                        ? 'Please tell us what happened.'
                        : null),
              ]),
        ),
        actions: [
          TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: const Text('Close')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: kStayColor),
              onPressed: _busy ? null : _send,
              child: Text(_busy ? 'Please wait…' : 'Send')),
        ],
      );
}
