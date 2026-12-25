/// العملات الإضافية: لكل عملة كم تساوي وحدة منها بعملة العيادة (الأساسية).
library;

import 'dart:convert';

const commonCurrencies = ['₪', 'JOD', 'USD', 'EUR', 'EGP', 'SAR', 'AED'];

Map<String, double> decodeRates(String? json) {
  if (json == null || json.isEmpty) return {};
  try {
    final map = jsonDecode(json) as Map;
    return {
      for (final e in map.entries)
        if (e.value is num && (e.value as num) > 0)
          e.key as String: (e.value as num).toDouble(),
    };
  } on Object {
    return {};
  }
}

String encodeRates(Map<String, double> rates) => jsonEncode(rates);

/// يحوّل مبلغاً بين عملتين حسب سعر كل منهما مقابل الأساسية، مقرباً لمنزلتين.
double convert(double amount, {double from = 1, double to = 1}) =>
    (amount * from / to * 100).round() / 100;
