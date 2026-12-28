import 'package:flutter/material.dart';

/// Youngest age allowed to have an account (also in the privacy policy).
const kMinimumAge = 18;

const kTooYoungMessage =
    'You must be $kMinimumAge or older to use TEHCS. Nothing was saved.';

/// Reads "dd/MM/yyyy"; null when it isn't a real date.
DateTime? parseDob(String text) {
  final m = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(text.trim());
  if (m == null) return null;
  final d = int.parse(m[1]!), mo = int.parse(m[2]!), y = int.parse(m[3]!);
  final date = DateTime(y, mo, d);
  return date.day == d && date.month == mo ? date : null;
}

String formatDob(DateTime d) => '${d.day.toString().padLeft(2, '0')}/'
    '${d.month.toString().padLeft(2, '0')}/${d.year}';

bool isOldEnough(DateTime dob, {DateTime? today}) {
  final now = today ?? DateTime.now();
  // On the birthday itself they are old enough.
  return !DateTime(dob.year + kMinimumAge, dob.month, dob.day).isAfter(now);
}

/// Any date can be picked, so the answer isn't hinted at.
Future<DateTime?> pickDob(BuildContext context, {DateTime? current}) {
  final now = DateTime.now();
  return showDatePicker(
    context: context,
    helpText: 'Date of birth',
    initialDate: current ?? DateTime(now.year - 30),
    firstDate: DateTime(1900),
    lastDate: now,
    initialDatePickerMode: DatePickerMode.year,
  );
}
