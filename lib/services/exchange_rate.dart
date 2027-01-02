import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// How many cedis one pound is today, for store products that only have a
/// price in cedis. The server works the price out again before it takes money
/// (functions/payments.js) and allows a small difference.
class ExchangeRate {
  static const _prefKey = 'ghs_per_gbp', _prefAt = 'ghs_per_gbp_at';
  static final _url = Uri.parse('https://open.er-api.com/v6/latest/GBP');

  /// The service asks for this link wherever its rates are used.
  static final credit = Uri.parse('https://www.exchangerate-api.com');

  /// Null until it is known.
  static final ghsPerGbp = ValueNotifier<double?>(null);
  static DateTime _at = DateTime(0);

  /// Something outside this is a mistake, not a rate.
  static bool _sane(double r) => r > 3 && r < 100;

  static double? toGbp(double? ghs) {
    final rate = ghsPerGbp.value;
    return ghs == null || rate == null
        ? null
        : (ghs / rate * 100).roundToDouble() / 100;
  }

  /// The rate changes once a day. Without internet the last one is used, for
  /// a week at most.
  static Future<void> load({http.Client? client}) async {
    final now = DateTime.now();
    if (ghsPerGbp.value != null && now.difference(_at).inHours < 6) return;
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      final saved = prefs.getDouble(_prefKey);
      final at =
          DateTime.fromMillisecondsSinceEpoch(prefs.getInt(_prefAt) ?? 0);
      if (saved != null && _sane(saved) && now.difference(at).inDays < 7) {
        _at = at;
        ghsPerGbp.value = saved;
        if (now.difference(at).inHours < 6) return;
      }
    } catch (_) {}
    try {
      final r = await (client?.get(_url) ?? http.get(_url))
          .timeout(const Duration(seconds: 10));
      final rate =
          ((jsonDecode(r.body) as Map)['rates']['GHS'] as num).toDouble();
      if (r.statusCode != 200 || !_sane(rate)) return;
      _at = now;
      ghsPerGbp.value = rate;
      await prefs?.setDouble(_prefKey, rate);
      await prefs?.setInt(_prefAt, now.millisecondsSinceEpoch);
    } catch (_) {} // the store then says "Ask us"
  }
}
