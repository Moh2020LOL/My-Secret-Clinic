import 'package:flutter/material.dart';

import '../../core/i18n.dart';
import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../domain/costing.dart';
import '../../domain/currency.dart';
import 'common.dart';
import 'currency.dart';

/// كل الأسعار في شاشة واحدة: الطبيب يكتب المبالغ فقط.
class PriceSetupScreen extends StatefulWidget {
  const PriceSetupScreen({super.key, required this.clinic});
  final Clinic clinic;
  @override
  State<PriceSetupScreen> createState() => _PriceSetupScreenState();
}

class _PriceSetupScreenState extends State<PriceSetupScreen> {
  late final _currency = ValueNotifier(widget.clinic.currency);
  List<ProcedureLayout>? _procedures;
  List<MaterialItem> _materials = const [];
  final _fields = <String, TextEditingController>{};
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_procedures == null) _load();
  }

  Future<void> _load() async {
    final finance = AppScope.of(context).finance;
    final procedures = await finance.watchProcedures().first;
    final materials = await finance.watchMaterials().first;
    if (!mounted || _procedures != null) return;
    String show(double v) => v == 0 ? '' : trimNumber(v);
    setState(() {
      _procedures = procedures;
      _materials = materials;
      for (final p in procedures) {
        _fields[p.id] = TextEditingController(text: show(p.price));
      }
      for (final m in materials) {
        _fields[m.id] = TextEditingController(text: show(m.packagePrice));
      }
    });
  }

  @override
  void dispose() {
    _currency.dispose();
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// المبلغ الجديد بالعملة الأساسية، أو null إن لم يتغير.
  double? _changed(String id, double old) {
    final typed = parseNumber(_fields[id]!.text);
    if (typed == null) return null;
    final rate = rateOf(widget.clinic, _currency.value);
    // لا نعيد حفظ ما لم يلمسه المستخدم حتى لا يتغير بالتقريب.
    if (typed == convert(old, to: rate)) return null;
    return convert(typed, from: rate);
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final finance = AppScope.of(context).finance;
    final navigator = Navigator.of(context);
    await finance.setPrices(
      procedures: {
        for (final p in _procedures!) p.id: ?_changed(p.id, p.price),
      },
      materials: {
        for (final m in _materials) m.id: ?_changed(m.id, m.packagePrice),
      },
    );
    navigator.pop();
  }

  Widget _field(String id, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      controller: _fields[id],
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(labelText: label),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('تعبئة الأسعار'.tr)),
    body: _procedures == null
        ? const Center(child: CircularProgressIndicator())
        : SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CurrencyPicker(
                  clinic: widget.clinic,
                  value: _currency,
                  controllers: _fields.values.toList(),
                ),
                Text(
                  'أسعار العلاجات'.tr,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                for (final p in _procedures!) _field(p.id, p.name),
                const SizedBox(height: 8),
                Text(
                  'سعر العبوة لكل مادة'.tr,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                for (final m in _materials)
                  _field(
                    m.id,
                    '${m.name} (${trimNumber(m.packageQty)} ${unitLabels[m.unit]?.tr})',
                  ),
              ],
            ),
          ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _procedures == null || _saving ? null : _save,
      icon: const Icon(Icons.save),
      label: Text('حفظ'.tr),
    ),
  );
}
