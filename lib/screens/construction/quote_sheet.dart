import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import '../../services/quote_service.dart';
import '../../services/region_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/place_field.dart';
import '../map/map_picker_screen.dart';
import '../../theme/dash_theme.dart';

/// Opens the "Request a quote" form and confirms once it has been sent.
Future<void> showQuoteSheet(BuildContext context) async {
  final result = await showModalBottomSheet<QuoteResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Dash.card,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (_) => const QuoteForm(),
  );
  if (result == null || !context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(result == QuoteResult.sent
        ? 'Quote request sent! We\'ll contact you within 24 hours.'
        : 'You seem to be offline. Your request will be sent when you\'re '
            'back online.'),
    backgroundColor:
        result == QuoteResult.sent ? AppTheme.green : Dash.fill,
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  ));
}

class QuoteForm extends StatefulWidget {
  final Future<QuoteResult> Function(QuoteRequest) send;
  final PickPlace pick;
  const QuoteForm(
      {super.key,
      this.send = QuoteService.send,
      this.pick = MapPickerScreen.open});

  @override
  State<QuoteForm> createState() => _QuoteFormState();
}

class _QuoteFormState extends State<QuoteForm> {
  static const _green = Color(0xFF1E8449);
  final _description = TextEditingController();
  final _address = TextEditingController();
  final _budget = TextEditingController();
  List<File> _photos = [];
  PickedPlace? _place;
  bool _sending = false;
  String? _descriptionError;
  String? _error;

  @override
  void dispose() {
    _description.dispose();
    _address.dispose();
    _budget.dispose();
    super.dispose();
  }

  Future<void> _pin() async {
    FocusScope.of(context).unfocus();
    final place = await widget.pick(context, 'Property location', _place);
    if (place == null || !mounted) return;
    setState(() {
      _place = place;
      if (_address.text.trim().isEmpty) _address.text = place.address;
    });
  }

  Future<void> _pickPhotos() async {
    try {
      final picked = await ImagePicker()
          .pickMultiImage(imageQuality: 70, maxWidth: 1600);
      if (!mounted || picked.isEmpty) return;
      setState(() {
        _photos = picked
            .take(QuoteService.maxPhotos)
            .map((x) => File(x.path))
            .toList();
        _error = picked.length > QuoteService.maxPhotos
            ? 'Only the first ${QuoteService.maxPhotos} photos were added.'
            : null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not open your photos.');
    }
  }

  Future<void> _submit() async {
    if (_sending) return;
    final description = _description.text.trim();
    if (description.isEmpty) {
      setState(() => _descriptionError = 'Tell us what work you need done.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final result = await widget.send(QuoteRequest(
        description: description,
        address: _address.text.trim(),
        place: _place,
        budget: _budget.text.trim(),
        photos: _photos,
      ));
      if (mounted) Navigator.of(context).pop(result);
    } on QuoteException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() =>
            _error = 'Your request could not be sent. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_sending,
        child: Padding(
          padding:
              EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                            color: Dash.border,
                            borderRadius: BorderRadius.circular(2))),
                  ),
                  const SizedBox(height: 18),
                  Text('Request a quote',
                      style: GoogleFonts.poppins(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Dash.accent)),
                  const SizedBox(height: 16),
                  _label('Describe the job'),
                  TextField(
                    controller: _description,
                    enabled: !_sending,
                    maxLines: 4,
                    maxLength: 2000,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) {
                      if (_descriptionError != null) {
                        setState(() => _descriptionError = null);
                      }
                    },
                    decoration: _deco('What work needs to be done?')
                        .copyWith(errorText: _descriptionError, counterText: ''),
                  ),
                  const SizedBox(height: 12),
                  _label('Property address'),
                  TextField(
                      controller: _address,
                      enabled: !_sending,
                      maxLength: 300,
                      decoration: _deco(RegionService.current.addressHint)
                          .copyWith(counterText: '')),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _sending ? null : _pin,
                    style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10)),
                    icon: Icon(
                        _place == null
                            ? Icons.map_outlined
                            : Icons.check_circle_outline,
                        size: 20),
                    label: Text(_place == null
                        ? 'Pin it on the map'
                        : 'Pinned on the map. Change'),
                  ),
                  const SizedBox(height: 12),
                  _label('Budget (optional)'),
                  TextField(
                      controller: _budget,
                      enabled: !_sending,
                      maxLength: 60,
                      decoration: _deco(RegionService.current.budgetHint)
                          .copyWith(counterText: '')),
                  const SizedBox(height: 14),
                  _label('Photos (optional)'),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _sending ? null : _pickPhotos,
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: Text(_photos.isEmpty
                            ? 'Add photos'
                            : '${_photos.length} photo${_photos.length == 1 ? '' : 's'} added'),
                      ),
                    ),
                    if (_photos.isNotEmpty)
                      TextButton(
                          onPressed: _sending
                              ? null
                              : () => setState(() => _photos = []),
                          child: const Text('Remove')),
                  ]),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Semantics(
                      liveRegion: true,
                      child: Text(_error!,
                          style: GoogleFonts.inter(
                              fontSize: 13,
                              color: const Color(0xFFB3261E),
                              height: 1.4)),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _sending ? null : _submit,
                      style: ElevatedButton.styleFrom(
                          backgroundColor: _green,
                          foregroundColor: Colors.white),
                      child: _sending
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2.5))
                          : const Text('Send quote request'),
                    ),
                  ),
                ]),
          ),
        ),
      );

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Text(t,
            style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Dash.textMid)),
      );

  InputDecoration _deco(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: GoogleFonts.inter(fontSize: 13, color: Dash.textMid),
        contentPadding: const EdgeInsets.all(13),
      );
}
