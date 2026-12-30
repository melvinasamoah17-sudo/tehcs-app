import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';
import '../models/booking.dart';
import '../services/photo_upload.dart';
import '../theme/app_theme.dart';
import '../theme/dash_theme.dart';
import '../services/region_service.dart';
import '../widgets/list_photos.dart';
import '../widgets/place_field.dart';
import 'delivery/delivery_home_screen.dart';
import 'map/map_picker_screen.dart';

/// Services where we buy or collect things for the customer, who can send a
/// photo of the list instead of typing it. Goes by name so that services the
/// admin adds are covered too.
bool asksForList(String service, String category) => category == 'Delivery'
    ? const [Vehicle.motorbike, null].contains(vehicleFor(service))
    : RegExp(r'shopping|errand|grocer|purchas|buying|prescription|parcel',
            caseSensitive: false)
        .hasMatch(service);

class BookingScreen extends StatefulWidget {
  final String service;
  final String icon;
  final String category;
  final PickPlace pickPlace;
  const BookingScreen({super.key, required this.service, required this.icon, this.category = '', this.pickPlace = MapPickerScreen.open});
  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  final _formKey   = GlobalKey<FormState>();
  final _dateCtrl  = TextEditingController();
  final _timeCtrl  = TextEditingController();
  final _addrCtrl  = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  // Laundry is collected, so the form asks about the collection.
  bool get _laundry => widget.category == 'Laundry';

  // A delivery or journey has two ends, and depends on the vehicle.
  bool get _delivery => widget.category == 'Delivery';
  Vehicle? get _vehicle => _delivery ? vehicleFor(widget.service) : null;
  final _toCtrl = TextEditingController();
  final _detailsCtrl = TextEditingController();
  PickedPlace? _place, _toPlace;
  List<File> _photos = [];
  bool get _list => asksForList(widget.service, widget.category);
  String? _load;
  bool _help = false;

  bool _loading  = false;
  bool _success  = false;
  String? _error;

  // EmailJS keys
  static const _ejKey = 'L79E9hHNieJbHYZL0';
  static const _ejSvc = 'service_g0m8tdi';
  static const _ejBiz = 'template_kswcorr';
  static const _ejClt = 'template_zljgoy6';

  ColorScheme _pickerColours(BuildContext context) => ThemeController.isDark
      ? Theme.of(context).colorScheme
      : const ColorScheme.light(
          primary: AppTheme.navy,
          onPrimary: AppTheme.white,
          secondary: AppTheme.gold);

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: _pickerColours(ctx),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      _dateCtrl.text = '${picked.day.toString().padLeft(2,'0')}/${picked.month.toString().padLeft(2,'0')}/${picked.year}';
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: _pickerColours(ctx),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      _timeCtrl.text = picked.format(context);
    }
  }

  Future<void> _sendEmail(String template, Map<String, String> params) async {
    await http.post(
      Uri.parse('https://api.emailjs.com/api/v1.0/email/send'),
      headers: {'Content-Type': 'application/json', 'origin': 'https://tehcs.com'},
      body: jsonEncode({
        'service_id':  _ejSvc,
        'template_id': template,
        'user_id':     _ejKey,
        'template_params': params,
      }),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _loading = true; _error = null; });

    final user     = FirebaseAuth.instance.currentUser!;
    final email    = user.email ?? '';
    final name     = (user.displayName?.isNotEmpty ?? false)
        ? user.displayName!
        : (email.isNotEmpty ? email.split('@').first : 'Client');
    final date     = _dateCtrl.text;
    final time     = _timeCtrl.text.isEmpty ? 'Flexible' : _timeCtrl.text;
    final address  = _delivery
        ? journeyText(PlaceField.text(_addrCtrl.text, _place!), PlaceField.text(_toCtrl.text, _toPlace!))
        : PlaceField.text(_addrCtrl.text, _place!);
    final pins     = {
      'lat': _place!.lat, 'lng': _place!.lng,
      if (_delivery) ...{'toLat': _toPlace!.lat, 'toLng': _toPlace!.lng},
    };
    final maps     = Booking.placesOf(pins).map((p) => '${p.$1}: ${p.$2}').join('\n');
    final phone    = _phoneCtrl.text.trim();
    final notes    = deliveryNotes(details: _detailsCtrl.text, load: _load, help: _help, vehicle: _vehicle, notes: _notesCtrl.text);
    final service  = widget.service;
    final icon     = widget.icon;
    final category = widget.category;
    final ts       = DateTime.now().toString();

    final doc = FirebaseFirestore.instance.collection('bookings').doc();
    var photoUrls = const <String>[];
    if (_photos.isNotEmpty) {
      try {
        photoUrls = await uploadCustomerPhotos('booking_${doc.id}', _photos);
      } catch (e) {
        debugPrint('Photo upload failed: $e');
        if (mounted) {
          setState(() {
            _loading = false;
            _error = 'Your photos could not be uploaded. Check your internet and try again, or remove the photos.';
          });
        }
        return;
      }
    }

    try {
      debugPrint('Attempting to save booking to Firestore...');
      // 1. Save to Firestore
      await doc.set({
        'uid':         user.uid,
        'clientName':  name,
        'clientEmail': email,
        'phone':       phone,
        'service':     service,
        'category':    category,
        'icon':        icon,
        'date':        date,
        'time':        time,
        'address':     address,
        'notes':       notes,
        ...pins,
        if (photoUrls.isNotEmpty) 'photoUrls': photoUrls,
        'status':      'pending',
        'createdAt':   FieldValue.serverTimestamp(),
      });
      debugPrint('Booking saved to Firestore successfully');

      // 2. Notifications (EmailJS)
      try {
        debugPrint('Attempting to send notification emails...');
        // Notify TEHCS
        await _sendEmail(_ejBiz, {
          'from_name':  name,
          'from_email': email,
          'phone':      phone,
          'country':    'Via TEHCS App',
          'service':    service,
          'message':    '🔖 NEW APP BOOKING\nService: $service\nDate: $date\nTime: $time\nAddress: $address\n$maps\nPhone: $phone\nNotes: ${notes.isEmpty ? "None" : notes}${photoUrls.isEmpty ? "" : "\nPhotos of the list: ${photoUrls.length}, open the booking to see them"}',
          'timestamp':  ts,
          'reply_to':   email,
        });

        // Confirmation to client
        await _sendEmail(_ejClt, {
          'from_name':  name,
          'from_email': email,
          'phone':      phone,
          'service':    service,
          'message':    'Your booking for "$service" on $date${time != "Flexible" ? " at $time" : ""} has been received. We will contact you on $phone within 24 hours to agree the price and confirm.\n\nAddress: $address',
          'timestamp':  ts,
          'reply_to':   'twitchempireinfo@gmail.com',
        });
        debugPrint('Notification emails sent successfully');
      } catch (e) {
        debugPrint('Email notification failed: $e');
        // We don't fail the whole process if email fails, as it's saved in Firestore
      }

      if (mounted) setState(() { _loading = false; _success = true; });
    } catch (e) {
      debugPrint('Booking error: $e');
      String msg = e.toString();
      if (msg.contains('permission-denied')) {
        msg = 'Permission denied. Please check your Firestore rules.';
      }
      if (mounted) setState(() { _loading = false; _error = 'Booking failed: $msg'; });
    }
  }

  @override
  void dispose() {
    _toCtrl.dispose(); _detailsCtrl.dispose();
    _dateCtrl.dispose(); _timeCtrl.dispose(); _addrCtrl.dispose();
    _phoneCtrl.dispose(); _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Dash.page,
      appBar: AppBar(
        backgroundColor: AppTheme.navyDark,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('${widget.icon} Book Service',
          style: GoogleFonts.barlowCondensed(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.white, letterSpacing: 0.8),
        ),
      ),
      body: _success ? _buildSuccess() : _buildForm(),
    );
  }

  Widget _buildForm() => SingleChildScrollView(
    padding: const EdgeInsets.all(18),
    child: Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Service header
          Container(
            padding: const EdgeInsets.all(16),
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
              color: Dash.fill,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(children: [
              Text(widget.icon, style: const TextStyle(fontSize: 32)),
              const SizedBox(width: 12),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.service,
                    style: GoogleFonts.barlowCondensed(fontSize: 18, fontWeight: FontWeight.w900, color: AppTheme.white, letterSpacing: 0.5),
                  ),
                  Text('Fill in the details below',
                    style: GoogleFonts.nunito(fontSize: 12, color: Colors.white54, fontWeight: FontWeight.w300),
                  ),
                ],
              )),
            ]),
          ),

          // Error
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFCA5A5)),
              ),
              child: Text('⚠️ $_error', style: GoogleFonts.nunito(fontSize: 13, color: const Color(0xFFB91C1C))),
            ),
          ],

          // Date
          _label(_laundry ? 'Collection Date *' : _delivery ? 'Pickup Date *' : 'Preferred Date *'),
          GestureDetector(
            onTap: _pickDate,
            child: AbsorbPointer(
              child: TextFormField(
                controller: _dateCtrl,
                decoration: const InputDecoration(
                  hintText: 'Tap to select date',
                  prefixIcon: Icon(Icons.calendar_today_outlined, size: 20),
                  suffixIcon: Icon(Icons.arrow_drop_down, size: 22),
                ),
                validator: (v) => v == null || v.isEmpty ? 'Please select a date' : null,
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Time
          _label(_laundry
              ? 'Collection Time (optional)'
              : _delivery
                  ? (_vehicle == Vehicle.car ? 'Pickup Time *' : 'Pickup Time (optional)')
                  : 'Preferred Time (optional)'),
          GestureDetector(
            onTap: _pickTime,
            child: AbsorbPointer(
              child: TextFormField(
                controller: _timeCtrl,
                decoration: InputDecoration(
                  hintText: _vehicle == Vehicle.car ? 'Tap to select time' : 'Tap to select time (optional)',
                  prefixIcon: const Icon(Icons.access_time_outlined, size: 20),
                  suffixIcon: const Icon(Icons.arrow_drop_down, size: 22),
                ),
                validator: (v) => _vehicle == Vehicle.car && (v == null || v.isEmpty)
                    ? 'Please select a pickup time' : null,
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Address
          _label(_laundry ? 'Collection Address *' : _delivery ? 'Pickup Location *' : 'Address / Location *'),
          PlaceField(
            title: _delivery ? 'Pickup location' : _laundry ? 'Collection address' : 'Your location',
            missing: _delivery ? 'Please pin the pickup location on the map' : 'Please pin your location on the map',
            detail: _addrCtrl,
            detailHint: switch (_vehicle) {
              Vehicle.motorbike => 'Shop name, building or landmark (optional)',
              _ => 'House number, floor or landmark (optional)',
            },
            value: _place,
            onChanged: (p) => setState(() => _place = p),
            pick: widget.pickPlace,
          ),
          const SizedBox(height: 14),
          if (_delivery) ..._deliveryFields(),
          if (_list && !_delivery) ..._listFields('Your List (optional)'),

          // Phone
          _label('Phone / WhatsApp *'),
          TextFormField(
            controller: _phoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              hintText: '+${RegionService.current.dial} ${RegionService.current.phoneHint}',
              prefixIcon: const Icon(Icons.phone_outlined, size: 20),
            ),
            validator: (v) => v == null || v.trim().isEmpty ? 'Please enter your phone number' : null,
          ),
          const SizedBox(height: 14),

          // Notes
          _label('Additional Notes (optional)'),
          TextFormField(
            controller: _notesCtrl,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: switch (widget.category) {
                'Laundry' => 'How many bags, stains to treat, when you need it back...',
                'Beauty Care' => 'The style you want, how many people, any skin allergies...',
                _ => 'Any specific details about your needs...',
              },
              prefixIcon: const Padding(
                padding: EdgeInsets.only(bottom: 44),
                child: Icon(Icons.notes_outlined, size: 20),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Info box
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.gold.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.gold.withOpacity(0.25)),
            ),
            child: Row(children: [
              Icon(Icons.info_outline, color: Dash.gold, size: 18),
              const SizedBox(width: 10),
              Expanded(child: Text(
                'TEHCS will contact you within 24 hours to agree the price and confirm your booking. You pay our team directly, not in the app.',
                style: GoogleFonts.nunito(fontSize: 12, color: Dash.textMid, fontWeight: FontWeight.w400, height: 1.5),
              )),
            ]),
          ),
          const SizedBox(height: 22),

          // Submit
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _loading ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: Dash.fill,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: const StadiumBorder(),
              ),
              child: _loading
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                  : Text('Send Booking',
                style: GoogleFonts.barlowCondensed(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: 1, color: Colors.white),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancel', style: GoogleFonts.barlowCondensed(fontSize: 15, fontWeight: FontWeight.w700, color: Dash.textMute, letterSpacing: 0.5)),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    ),
  );

  List<Widget> _deliveryFields() => [
    _label('Destination *'),
    PlaceField(
      title: 'Destination',
      missing: 'Please pin the destination on the map',
      icon: Icons.flag_outlined,
      detail: _toCtrl,
      value: _toPlace,
      onChanged: (p) => setState(() => _toPlace = p),
      pick: widget.pickPlace,
    ),
    const SizedBox(height: 14),
    if (_list) ..._listFields(_vehicle == null ? 'What Should We Collect? (optional)' : 'What Should We Collect? *'),
    if (_vehicle == Vehicle.car) ...[
      _label('Passengers and Luggage (optional)'),
      TextFormField(
        controller: _detailsCtrl,
        maxLines: null,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          hintText: '2 people, 1 suitcase',
          prefixIcon: Icon(Icons.people_outline, size: 20),
        ),
      ),
      const SizedBox(height: 14),
    ],
    if (_vehicle == Vehicle.van) ...[
      _label('Size of Load *'),
      DropdownButtonFormField<String>(
        initialValue: _load,
        isExpanded: true,
        decoration: const InputDecoration(
          hintText: 'Tap to choose',
          prefixIcon: Icon(Icons.inventory_2_outlined, size: 20),
        ),
        items: [
          for (final s in loadSizes) DropdownMenuItem(value: s, child: Text(s)),
        ],
        onChanged: (v) => setState(() => _load = v),
        validator: (v) => v == null ? 'Please choose the size of your load' : null,
      ),
      CheckboxListTile(
        value: _help,
        onChanged: (v) => setState(() => _help = v ?? false),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: Text('I would like help with packing or moving, if available',
          style: GoogleFonts.nunito(fontSize: 14, color: Dash.textMid)),
      ),
      const SizedBox(height: 6),
    ],
  ];

  /// The list can be typed, photographed or both.
  List<Widget> _listFields(String label) => [
    _label(label),
    TextFormField(
      controller: _detailsCtrl,
      maxLines: null,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(
        hintText: 'Type your list, order or parcel here',
        prefixIcon: Icon(Icons.inventory_2_outlined, size: 20),
      ),
      validator: (v) => _vehicle == Vehicle.motorbike && _photos.isEmpty && (v == null || v.trim().isEmpty)
          ? 'Type your list or add a photo of it' : null,
    ),
    const SizedBox(height: 10),
    Text('Prefer not to type? Send a photo of your list.',
      style: GoogleFonts.nunito(fontSize: 13, color: Dash.textMid)),
    const SizedBox(height: 6),
    ListPhotos(
      photos: _photos,
      enabled: !_loading,
      onChanged: (p) => setState(() => _photos = p),
    ),
    const SizedBox(height: 14),
  ];

  Widget _buildSuccess() => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 90, height: 90,
            decoration: BoxDecoration(color: const Color(0xFFEAFAF1), shape: BoxShape.circle),
            child: const Center(child: Text('✅', style: TextStyle(fontSize: 40))),
          ),
          const SizedBox(height: 24),
          Text('Booking Received!',
            style: GoogleFonts.barlowCondensed(fontSize: 28, fontWeight: FontWeight.w900, color: Dash.accent, letterSpacing: 0.5),
          ),
          const SizedBox(height: 12),
          Text(
            'Your request for ${widget.service} has been received. TEHCS will contact you within 24 hours to agree the price and confirm.',
            textAlign: TextAlign.center,
            style: GoogleFonts.nunito(fontSize: 14, color: Dash.textMid, fontWeight: FontWeight.w300, height: 1.7),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Dash.field, borderRadius: BorderRadius.circular(12), border: Border.all(color: Dash.border)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _successRow('📧', 'Confirmation email sent'),
                _successRow('📋', 'Saved to your bookings'),
                _successRow('📞', 'We\'ll call or WhatsApp you soon'),
              ],
            ),
          ),
          const SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.gold, foregroundColor: AppTheme.navyDark, padding: const EdgeInsets.symmetric(vertical: 14), shape: const StadiumBorder()),
              child: Text('Done', style: GoogleFonts.barlowCondensed(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: 1)),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _successRow(String emoji, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(children: [
      Text(emoji, style: const TextStyle(fontSize: 16)),
      const SizedBox(width: 10),
      Text(text, style: GoogleFonts.nunito(fontSize: 13, color: Dash.textMid, fontWeight: FontWeight.w400)),
    ]),
  );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text.toUpperCase(),
      style: GoogleFonts.barlowCondensed(fontSize: 11, fontWeight: FontWeight.w700, color: Dash.textMid, letterSpacing: 1.2),
    ),
  );
}