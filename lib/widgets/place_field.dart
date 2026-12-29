import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../screens/map/map_picker_screen.dart';
import '../theme/dash_theme.dart';

typedef PickPlace = Future<PickedPlace?> Function(
    BuildContext context, String title, PickedPlace? current);

/// A required point on the map, plus room for what a map can't show.
class PlaceField extends StatelessWidget {
  final String title, missing, detailHint;
  final IconData icon;
  final TextEditingController detail;
  final PickedPlace? value;
  final ValueChanged<PickedPlace> onChanged;
  final PickPlace pick;
  const PlaceField({
    super.key,
    required this.title,
    required this.missing,
    required this.detail,
    required this.value,
    required this.onChanged,
    this.detailHint = 'House number, floor or landmark (optional)',
    this.icon = Icons.location_on_outlined,
    this.pick = MapPickerScreen.open,
  });

  /// The address staff read: the customer's own words, then the map's.
  static String text(String detail, PickedPlace place) =>
      [detail.trim(), place.address].where((s) => s.isNotEmpty).join(', ');

  @override
  Widget build(BuildContext context) => FormField<PickedPlace>(
        initialValue: value,
        validator: (v) => v == null ? missing : null,
        builder: (field) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                button: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () async {
                    FocusScope.of(context).unfocus();
                    final place = await pick(context, title, field.value);
                    if (place == null || !field.mounted) return;
                    field.didChange(place);
                    if (field.hasError) field.validate();
                    onChanged(place);
                  },
                  child: InputDecorator(
                    decoration: InputDecoration(
                      prefixIcon: Icon(icon, size: 20),
                      suffixIcon: Icon(Icons.map_outlined,
                          size: 22, color: Dash.accent),
                      errorText: field.errorText,
                    ),
                    child: Text(field.value?.address ?? 'Tap to pin it on the map',
                        style: GoogleFonts.inter(
                            fontSize: 15,
                            height: 1.35,
                            fontWeight: FontWeight.w500,
                            color: field.value == null
                                ? Dash.accent
                                : Dash.text)),
                  ),
                ),
              ),
              if (field.value != null) ...[
                const SizedBox(height: 8),
                TextFormField(
                  controller: detail,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 200,
                  decoration: InputDecoration(
                      hintText: detailHint,
                      counterText: '',
                      prefixIcon: const Icon(Icons.home_outlined, size: 20)),
                ),
              ],
            ]),
      );
}
