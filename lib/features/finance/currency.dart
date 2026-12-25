import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import '../../core/i18n.dart';
import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../domain/currency.dart';
import 'common.dart';

/// سعر عملة مقابل الأساسية (1 للأساسية).
double rateOf(Clinic clinic, String currency) =>
    decodeRates(clinic.rates)[currency] ?? 1;

/// أزرار اختيار العملة؛ تختفي إن لم تُضف عملات. تحوّل ما كُتب عند التبديل.
class CurrencyPicker extends StatelessWidget {
  const CurrencyPicker({
    super.key,
    required this.clinic,
    required this.value,
    this.controllers = const [],
  });
  final Clinic clinic;
  final ValueNotifier<String> value;
  final List<TextEditingController> controllers;

  void _select(String next) {
    final from = rateOf(clinic, value.value);
    final to = rateOf(clinic, next);
    for (final c in controllers) {
      final amount = parseNumber(c.text);
      if (amount != null) {
        c.text = trimNumber(convert(amount, from: from, to: to));
      }
    }
    value.value = next;
  }

  @override
  Widget build(BuildContext context) {
    final rates = decodeRates(clinic.rates);
    if (rates.isEmpty) return const SizedBox.shrink();
    return ValueListenableBuilder<String>(
      valueListenable: value,
      builder: (context, selected, _) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Wrap(
          spacing: 6,
          children: [
            for (final c in {clinic.currency, ...rates.keys})
              ChoiceChip(
                label: Text(c),
                selected: selected == c,
                onSelected: (_) => _select(c),
              ),
          ],
        ),
      ),
    );
  }
}

/// ملاحظة توثّق العملة الأصلية للمبلغ.
String currencyNote(
  Clinic clinic,
  double amount,
  String currency,
  String note,
) {
  if (currency == clinic.currency) return note;
  final original =
      '(${money(amount, currency)} × ${trimNumber(rateOf(clinic, currency))})';
  return note.isEmpty ? original : '$note $original';
}

/// العملة الأساسية، وأسعار العملات الأخرى مقابلها.
class CurrenciesScreen extends StatefulWidget {
  const CurrenciesScreen({super.key, required this.clinic});
  final Clinic clinic;
  @override
  State<CurrenciesScreen> createState() => _CurrenciesScreenState();
}

class _CurrenciesScreenState extends State<CurrenciesScreen> {
  late final _base = TextEditingController(text: widget.clinic.currency);
  late final _rows = [
    for (final e in decodeRates(widget.clinic.rates).entries)
      (
        TextEditingController(text: e.key),
        TextEditingController(text: trimNumber(e.value)),
      ),
  ];

  @override
  void dispose() {
    _base.dispose();
    for (final (name, rate) in _rows) {
      name.dispose();
      rate.dispose();
    }
    super.dispose();
  }

  void _add(String name) => setState(
    () =>
        _rows.add((TextEditingController(text: name), TextEditingController())),
  );

  Future<void> _save() async {
    final base = _base.text.trim();
    final rates = <String, double>{};
    var invalid = base.isEmpty;
    for (final (name, rate) in _rows) {
      final n = name.text.trim();
      final r = parseNumber(rate.text);
      if (n.isEmpty || n == base || r == null || r <= 0) {
        invalid = true;
      } else {
        rates[n] = r;
      }
    }
    if (invalid) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('املأ كل الخانات'.tr)));
      return;
    }
    final navigator = Navigator.of(context);
    await AppScope.of(context).clinic.updateClinic(
      widget.clinic.id,
      ClinicsCompanion(currency: Value(base), rates: Value(encodeRates(rates))),
    );
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final used = {_base.text, for (final (name, _) in _rows) name.text};
    return Scaffold(
      appBar: AppBar(title: Text('العملات'.tr)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _base,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: 'العملة الأساسية'.tr),
            ),
            const SizedBox(height: 8),
            Text('تغيير العملة الأساسية لا يحوّل المبالغ المسجلة سابقاً.'.tr),
            const SizedBox(height: 16),
            for (final row in _rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: row.$1,
                        decoration: InputDecoration(labelText: 'العملة'.tr),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: row.$2,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'الوحدة منها كم تساوي بالأساسية؟'.tr,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'حذف'.tr,
                      icon: const Icon(Icons.close),
                      // لا نتخلص من المتحكمين هنا: الحقول ما زالت مبنية.
                      onPressed: () => setState(() => _rows.remove(row)),
                    ),
                  ],
                ),
              ),
            Wrap(
              spacing: 6,
              children: [
                for (final c in commonCurrencies)
                  if (!used.contains(c))
                    ActionChip(
                      avatar: const Icon(Icons.add, size: 18),
                      label: Text(c),
                      onPressed: () => _add(c),
                    ),
                ActionChip(
                  label: Text('عملة أخرى'.tr),
                  onPressed: () => _add(''),
                ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _save, child: Text('حفظ'.tr)),
          ],
        ),
      ),
    );
  }
}
