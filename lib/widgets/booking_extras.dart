import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/booking.dart';
import '../theme/dash_theme.dart';

/// The pinned places of a booking, which open in the phone's maps app, and
/// the photos the customer sent. Nothing for bookings without them.
class BookingExtras extends StatelessWidget {
  final List<(String, String)> places;
  final List<String> photos;
  BookingExtras(Map<String, dynamic> data, {super.key})
      : places = Booking.placesOf(data),
        photos = Booking.photosOf(data);
  BookingExtras.of(Booking b, {super.key})
      : places = b.places,
        photos = b.photos;

  @override
  Widget build(BuildContext context) => places.isEmpty && photos.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 8),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, children: [
              for (final (label, url) in places)
                OutlinedButton.icon(
                  onPressed: () => launchUrl(Uri.parse(url),
                      mode: LaunchMode.externalApplication),
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Dash.accent,
                      side: BorderSide(color: Dash.border),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8)),
                  icon: const Icon(Icons.map_outlined, size: 17),
                  label: Text(label,
                      style: GoogleFonts.inter(
                          fontSize: 13, fontWeight: FontWeight.w600)),
                ),
            ]),
            if (photos.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Photos of the list',
                  style: GoogleFonts.inter(fontSize: 12, color: Dash.textMid)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (i, url) in photos.indexed)
                  Semantics(
                    button: true,
                    label: 'Open photo ${i + 1}',
                    child: GestureDetector(
                      onTap: () => showDialog(
                          context: context,
                          builder: (_) => Dialog(
                              clipBehavior: Clip.antiAlias,
                              child: InteractiveViewer(
                                  maxScale: 5, child: Image.network(url)))),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(url,
                            width: 64,
                            height: 64,
                            cacheWidth: 200,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                                width: 64,
                                height: 64,
                                color: Dash.light,
                                child: Icon(Icons.broken_image_outlined,
                                    color: Dash.textMute))),
                      ),
                    ),
                  ),
              ]),
            ],
          ]),
        );
}
