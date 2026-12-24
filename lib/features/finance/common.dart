import 'package:flutter/material.dart';

import '../../core/text_utils.dart';

/// يقبل الأرقام العربية والفاصلة.
double? parseNumber(String s) {
  var t = toLatinDigits(s).replaceAll('٬', '').replaceAll('٫', '.').trim();
  // 1,500 فاصلة آلاف، و 0,5 فاصلة عشرية.
  t = RegExp(r'^[1-9]\d{0,2}(,\d{3})+(\.\d+)?$').hasMatch(t)
      ? t.replaceAll(',', '')
      : t.replaceAll(',', '.');
  final v = double.tryParse(t);
  return v != null && v >= 0 && v.isFinite ? v : null;
}

String money(double v, String currency) => '${v.toStringAsFixed(2)} $currency';

String trimNumber(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();

class NumberField extends StatelessWidget {
  const NumberField({
    super.key,
    required this.controller,
    required this.label,
    this.onChanged,
  });
  final TextEditingController controller;
  final String label;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      controller: controller,
      onChanged: onChanged,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label),
    ),
  );
}
