import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../services/customer_notices.dart';
import '../theme/app_theme.dart';
import '../theme/dash_theme.dart';

/// Admin panel page: write an announcement for every customer, and see or
/// delete earlier ones.
class AnnouncementsAdmin extends StatefulWidget {
  final Future<void> Function(String title, String body) send;
  final Future<void> Function(String id) delete;
  final Stream<List<CustomerNotice>> Function() announcements;
  const AnnouncementsAdmin({
    super.key,
    this.send = AnnouncementService.send,
    this.delete = AnnouncementService.delete,
    this.announcements = AnnouncementService.latest,
  });

  @override
  State<AnnouncementsAdmin> createState() => _AnnouncementsAdminState();
}

class _AnnouncementsAdminState extends State<AnnouncementsAdmin> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _body = TextEditingController();
  late Stream<List<CustomerNotice>> _sent = widget.announcements();
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<bool> _confirm(String title, String text, String action,
          {bool danger = false}) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
                style: danger
                    ? FilledButton.styleFrom(
                        backgroundColor: AppTheme.red,
                        foregroundColor: Colors.white)
                    : null,
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(action)),
          ],
        ),
      ) ??
      false;

  Future<void> _run(Future<void> Function() job, String done) async {
    setState(() => _busy = true);
    String message;
    try {
      await job();
      message = done;
    } on TimeoutException {
      // Firestore keeps the change on this phone until it is online.
      message = 'No connection. This will finish when the phone is online.';
    } on FirebaseException catch (e) {
      message = e.code == 'permission-denied'
          ? 'Not allowed yet. Publish the announcements rule in Firebase first.'
          : 'That did not work. Please try again.';
    } catch (_) {
      message = 'That did not work. Please try again.';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _send() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final title = _title.text.trim(), body = _body.text.trim();
    if (!await _confirm('Send to all customers?', '$title\n\n$body', 'Send')) {
      return;
    }
    if (!mounted) return;
    await _run(() async {
      try {
        await widget.send(title, body);
      } on TimeoutException {
        // It is queued, so sending it again would post it twice.
        _clear();
        rethrow;
      }
      _clear();
    }, 'Announcement sent.');
  }

  void _clear() {
    if (!mounted) return;
    _title.clear();
    _body.clear();
  }

  Future<void> _delete(CustomerNotice n) async {
    if (!await _confirm('Delete this announcement?',
        '"${n.title}" will disappear for all customers.', 'Delete',
        danger: true)) {
      return;
    }
    if (mounted) await _run(() => widget.delete(n.id), 'Announcement deleted.');
  }

  String? Function(String?) _needs(String message) =>
      (v) => (v ?? '').trim().isEmpty ? message : null;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Form(
            key: _form,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Customers see this under the bell on their home page.',
                      style:
                          GoogleFonts.inter(fontSize: 14, color: Dash.textMid)),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _title,
                    maxLength: AnnouncementService.maxTitle,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: 'Title'),
                    validator: _needs('Enter a title.'),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _body,
                    maxLength: AnnouncementService.maxBody,
                    minLines: 3,
                    maxLines: 6,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: 'Message'),
                    validator: _needs('Enter a message.'),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    onPressed: _busy ? null : _send,
                    icon: const Icon(Icons.campaign_rounded),
                    label: Text(_busy ? 'Please wait…' : 'Send announcement'),
                  ),
                ]),
          ),
          const SizedBox(height: 24),
          Text('Sent announcements',
              style: GoogleFonts.poppins(
                  fontSize: 16, fontWeight: FontWeight.w700, color: Dash.text)),
          const SizedBox(height: 10),
          StreamBuilder<List<CustomerNotice>>(
            stream: _sent,
            builder: (_, snap) {
              if (snap.hasError) {
                return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('The announcements could not be loaded.',
                          style: GoogleFonts.inter(color: AppTheme.red)),
                      TextButton(
                          onPressed: () =>
                              setState(() => _sent = widget.announcements()),
                          child: const Text('Try again')),
                    ]);
              }
              final list = snap.data;
              if (list == null) {
                return const Center(child: CircularProgressIndicator());
              }
              if (list.isEmpty) {
                return Text('Nothing sent yet.',
                    style: GoogleFonts.inter(color: Dash.textMid));
              }
              return Column(children: [for (final n in list) _row(n)]);
            },
          ),
        ],
      );

  Widget _row(CustomerNotice n) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 10, 4, 12),
        decoration: BoxDecoration(
            color: Dash.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Dash.border)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(n.title,
                  style: GoogleFonts.poppins(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: Dash.text)),
              const SizedBox(height: 2),
              Text(n.body,
                  style: GoogleFonts.inter(
                      fontSize: 13.5, height: 1.4, color: Dash.textMid)),
              const SizedBox(height: 4),
              Text(DateFormat('d MMM yyyy, HH:mm').format(n.at),
                  style: GoogleFonts.inter(fontSize: 12, color: Dash.textMid)),
            ]),
          ),
          IconButton(
              tooltip: 'Delete ${n.title}',
              onPressed: _busy ? null : () => _delete(n),
              icon: const Icon(Icons.delete_outline_rounded,
                  color: AppTheme.red)),
        ]),
      );
}
