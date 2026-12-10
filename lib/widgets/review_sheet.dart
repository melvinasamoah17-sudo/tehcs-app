import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/booking.dart';
import '../services/region_service.dart';
import '../theme/app_theme.dart';

/// Reviews live in `reviews/{uid}_{bookingId}` (one per booking) or
/// `reviews/{uid}_app` (one general review of TEHCS). Saving again edits it.
class ReviewService {
  static final _db = FirebaseFirestore.instance;

  static String _id(String uid, Booking? booking) =>
      '${uid}_${booking?.id ?? 'app'}';

  static Future<Map<String, dynamic>?> mine(Booking? booking) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    try {
      final snap = await _db.collection('reviews').doc(_id(uid, booking)).get();
      return snap.data();
    } catch (_) {
      return null;
    }
  }

  static Future<void> save({
    required int rating,
    required String comment,
    Booking? booking,
  }) async {
    final user = FirebaseAuth.instance.currentUser!;
    final ref = _db.collection('reviews').doc(_id(user.uid, booking));
    final existing = await ref.get();
    await ref.set({
      'uid': user.uid,
      'name': user.displayName?.trim().isNotEmpty == true
          ? user.displayName!.trim()
          : (booking?.clientName ?? ''),
      'email': user.email ?? '',
      'rating': rating,
      'comment': comment.trim(),
      'bookingId': booking?.id ?? '',
      'service': booking?.service ?? '',
      'category': booking?.category ?? '',
      'country': RegionService.current.code,
      'updatedAt': FieldValue.serverTimestamp(),
      if (!existing.exists) 'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}

/// Opens the "rate us" sheet. Pass [booking] to review a finished job.
Future<void> showReviewSheet(BuildContext context, {Booking? booking}) async {
  final existing = await ReviewService.mine(booking);
  if (!context.mounted) return;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ReviewSheet(booking: booking, existing: existing),
  );
  if (saved == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Thank you for your review! 💛',
          style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
      backgroundColor: AppTheme.navy,
      behavior: SnackBarBehavior.floating,
    ));
  }
}

class _ReviewSheet extends StatefulWidget {
  final Booking? booking;
  final Map<String, dynamic>? existing;
  const _ReviewSheet({this.booking, this.existing});

  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  late int _rating = (widget.existing?['rating'] as num?)?.toInt() ?? 0;
  late final _comment =
      TextEditingController(text: widget.existing?['comment'] as String? ?? '');
  bool _saving = false;
  String? _error;

  static const _labels = ['', 'Poor', 'Fair', 'Good', 'Very good', 'Excellent'];

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_rating == 0) {
      setState(() => _error = 'Tap the stars to choose a rating.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ReviewService.save(
          rating: _rating, comment: _comment.text, booking: widget.booking);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Review save failed: $e');
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not send your review. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    final editing = widget.existing != null;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        decoration: const BoxDecoration(
          color: AppTheme.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: AppTheme.border,
                  borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 18),
            Text(
              b == null ? 'How are we doing?' : 'Rate your ${b.service}',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.navy),
            ),
            const SizedBox(height: 4),
            Text(
              b == null
                  ? 'Tell us about your experience with TEHCS.'
                  : 'Your feedback helps our team improve.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(fontSize: 13, color: AppTheme.textMid),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 1; i <= 5; i++)
                  GestureDetector(
                    onTap: () => setState(() {
                      _rating = i;
                      _error = null;
                    }),
                    child: AnimatedScale(
                      scale: i <= _rating ? 1.12 : 1,
                      duration: const Duration(milliseconds: 180),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Icon(
                          i <= _rating
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          size: 44,
                          color: i <= _rating
                              ? AppTheme.gold
                              : AppTheme.textMute,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            SizedBox(
              height: 22,
              child: Text(_labels[_rating],
                  style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.goldDark)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _comment,
              maxLines: 4,
              maxLength: 1000,
              textCapitalization: TextCapitalization.sentences,
              style: GoogleFonts.inter(fontSize: 14, color: AppTheme.navyDark),
              decoration: InputDecoration(
                hintText: 'What went well? What could be better? (optional)',
                hintStyle:
                    GoogleFonts.inter(fontSize: 13, color: AppTheme.textMute),
                filled: true,
                fillColor: AppTheme.offWhite,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppTheme.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppTheme.border),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 4),
              Text(_error!,
                  style: GoogleFonts.inter(fontSize: 12.5, color: AppTheme.red)),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saving ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.navy,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  elevation: 0,
                ),
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : Text(editing ? 'Update review' : 'Send review',
                        style: GoogleFonts.poppins(
                            fontSize: 15, fontWeight: FontWeight.w700)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
