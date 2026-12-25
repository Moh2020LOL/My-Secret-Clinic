import '../../core/i18n.dart';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../domain/costing.dart';
import '../../domain/currency.dart';
import 'currency.dart';
import 'price_setup.dart';
import 'packs.dart';
import 'common.dart';
import 'lines_editor.dart';

class ProceduresTab extends StatelessWidget {
  const ProceduresTab({super.key, required this.clinic});
  final Clinic clinic;

  void _edit(BuildContext context, ProcedureLayout? p) => Navigator.of(context)
      .push<void>(
        MaterialPageRoute(
          builder: (_) => ProcedureEditor(clinic: clinic, procedure: p),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final finance = AppScope.of(context).finance;
    return StreamBuilder<List<ProcedureLayout>>(
      stream: finance.watchProcedures(),
      builder: (context, snap) => ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.medical_services),
            title: Text('حزم جاهزة حسب الاختصاص'.tr),
            onTap: () => pickSpecialtyPack(context, clinic),
          ),
          ListTile(
            leading: const Icon(Icons.price_change),
            title: Text('تعبئة الأسعار'.tr),
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => PriceSetupScreen(clinic: clinic),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.add),
            title: Text('علاج جديد'.tr),
            onTap: () => _edit(context, null),
          ),
          if (snap.data?.isEmpty ?? false)
            ListTile(
              leading: const Icon(Icons.auto_awesome),
              title: Text('أضف أمثلة جاهزة للتعديل'.tr),
              onTap: () => finance.addExamples(clinic.id, clinic.kwhPrice),
            ),
          for (final p in snap.data ?? const <ProcedureLayout>[])
            ListTile(
              title: Text(p.name),
              subtitle: Text(money(p.price, clinic.currency)),
              trailing: const Icon(Icons.edit),
              onTap: () => _edit(context, p),
            ),
        ],
      ),
    );
  }
}

class ProcedureEditor extends StatefulWidget {
  const ProcedureEditor({super.key, required this.clinic, this.procedure});
  final Clinic clinic;
  final ProcedureLayout? procedure;
  @override
  State<ProcedureEditor> createState() => _ProcedureEditorState();
}

class _ProcedureEditorState extends State<ProcedureEditor> {
  late final _name = TextEditingController(text: widget.procedure?.name ?? '');
  late final _price = TextEditingController(
    text: widget.procedure == null ? '' : trimNumber(widget.procedure!.price),
  );
  late final _other = TextEditingController(
    text: widget.procedure == null
        ? '0'
        : trimNumber(widget.procedure!.otherCost),
  );
  List<CostLine> _lines = const [];
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final lines = await AppScope.of(context).finance.currentLines(
        widget.procedure?.items ?? '[]',
        widget.clinic.kwhPrice,
      );
      if (mounted) {
        setState(() {
          _lines = lines;
          _ready = true;
        });
      }
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _other.dispose();
    super.dispose();
  }

  Future<void> _save({bool active = true}) async {
    final price = parseNumber(_price.text);
    if (!_ready || _name.text.trim().isEmpty || price == null) return;
    await AppScope.of(context).finance.saveProcedure(
      widget.clinic.id,
      id: widget.procedure?.id,
      name: _name.text.trim(),
      price: price,
      otherCost: parseNumber(_other.text) ?? 0,
      lines: _lines,
      active: active,
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cost = Cost(_lines, parseNumber(_other.text) ?? 0);
    final price = parseNumber(_price.text) ?? 0;
    final c = widget.clinic.currency;
    return Scaffold(
      appBar: AppBar(
        title: Text('قالب العلاج'.tr),
        actions: [
          if (widget.procedure != null)
            IconButton(
              tooltip: 'إخفاء'.tr,
              icon: const Icon(Icons.archive),
              onPressed: () => _save(active: false),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _name,
            decoration: InputDecoration(labelText: 'اسم العلاج'.tr),
          ),
          const SizedBox(height: 10),
          NumberField(
            controller: _price,
            label: 'سعر العلاج ({0})'.trp([c]),
            onChanged: (_) => setState(() {}),
          ),
          NumberField(
            controller: _other,
            label: 'تكاليف أخرى: تعقيم، قفازات… ({0})'.trp([c]),
            onChanged: (_) => setState(() {}),
          ),
          LinesEditor(
            clinic: widget.clinic,
            lines: _lines,
            onChanged: (v) => setState(() => _lines = v),
          ),
          Card(
            child: ListTile(
              title: Text('تكلفة الجلسة: {0}'.trp([money(cost.total, c)])),
              subtitle: Text(
                'الربح المتوقع: {0}'.trp([money(price - cost.total, c)]),
              ),
            ),
          ),
          FilledButton(
            onPressed: _ready ? () => _save() : null,
            child: Text('حفظ'.tr),
          ),
        ],
      ),
    );
  }
}

class MaterialsTab extends StatelessWidget {
  const MaterialsTab({super.key, required this.clinic, required this.admin});
  final Clinic clinic;
  final bool admin;

  Future<void> _pricing(BuildContext context) async {
    final repo = AppScope.of(context).clinic;
    final kwh = TextEditingController(text: trimNumber(clinic.kwhPrice));
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('سعر الكيلوواط ساعة'.tr),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NumberField(controller: kwh, label: 'سعر الكيلوواط ساعة'.tr),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('حفظ'.tr),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await repo.updateClinic(
      clinic.id,
      ClinicsCompanion(kwhPrice: Value(parseNumber(kwh.text) ?? 0)),
    );
  }

  Future<void> _material(BuildContext context, MaterialItem? m) async {
    final finance = AppScope.of(context).finance;
    final name = TextEditingController(text: m?.name ?? '');
    final price = TextEditingController(
      text: m == null ? '' : trimNumber(m.packagePrice),
    );
    final qty = TextEditingController(
      text: m == null ? '' : trimNumber(m.packageQty),
    );
    final low = TextEditingController(
      text: m == null ? '' : trimNumber(m.lowStock),
    );
    var unit = m?.unit ?? 'piece';
    var volume = 'مل';
    var active = (m?.active ?? 1) == 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('مادة'.tr),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: InputDecoration(labelText: 'الاسم'.tr),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: unit,
                  decoration: InputDecoration(labelText: 'تُستهلك بوحدة'.tr),
                  items: [
                    for (final u in unitLabels.entries)
                      DropdownMenuItem(value: u.key, child: Text(u.value.tr)),
                  ],
                  onChanged: (v) => setState(() => unit = v!),
                ),
                const SizedBox(height: 10),
                NumberField(controller: price, label: 'سعر العبوة كاملة'.tr),
                NumberField(controller: qty, label: 'كم في العبوة؟'.tr),
                NumberField(
                  controller: low,
                  label: 'نبهني عندما يبقى (بوحدة الاستهلاك)'.tr,
                ),
                if (unit == 'ml')
                  DropdownButton<String>(
                    value: volume,
                    items: [
                      for (final v in volumeFactors.keys)
                        DropdownMenuItem(
                          value: v,
                          child: Text('حجم العبوة بـ{0}'.trp([v.tr])),
                        ),
                    ],
                    onChanged: (v) => setState(() => volume = v!),
                  ),
                if (m != null)
                  SwitchListTile(
                    title: Text('مستعملة'.tr),
                    value: active,
                    onChanged: (v) => setState(() => active = v),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text('حفظ'.tr),
            ),
          ],
        ),
      ),
    );
    final p = parseNumber(price.text), q = parseNumber(qty.text);
    if (ok != true ||
        name.text.trim().isEmpty ||
        p == null ||
        q == null ||
        q <= 0)
      return;
    await finance.saveMaterial(
      clinic.id,
      id: m?.id,
      name: name.text.trim(),
      unit: unit,
      packagePrice: p,
      packageQty: unit == 'ml' ? q * volumeFactors[volume]! : q,
      lowStock: parseNumber(low.text) ?? 0,
      active: active,
    );
  }

  Future<void> _stock(BuildContext context, MaterialItem m) async {
    final finance = AppScope.of(context).finance;
    final value = TextEditingController();
    var isCount = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('مخزون {0}'.trp([m.name])),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: false, label: Text('اشتريت'.tr)),
                  ButtonSegment(value: true, label: Text('جرد'.tr)),
                ],
                selected: {isCount},
                onSelectionChanged: (v) => setState(() => isCount = v.first),
              ),
              const SizedBox(height: 12),
              NumberField(
                controller: value,
                label: isCount
                    ? 'الموجود الآن ({0})'.trp([unitLabels[m.unit]?.tr])
                    : 'عدد العبوات'.tr,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text('حفظ'.tr),
            ),
          ],
        ),
      ),
    );
    final v = parseNumber(value.text);
    if (ok == true && v != null) {
      await finance.addStock(
        clinic.id,
        m.id,
        isCount,
        isCount ? v : v * m.packageQty,
      );
    }
  }

  Future<void> _device(BuildContext context, Device? d) async {
    final finance = AppScope.of(context).finance;
    final name = TextEditingController(text: d?.name ?? '');
    final watts = TextEditingController(
      text: d == null ? '' : trimNumber(d.watts),
    );
    var active = (d?.active ?? 1) == 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('جهاز'.tr),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: InputDecoration(labelText: 'الاسم'.tr),
              ),
              const SizedBox(height: 10),
              NumberField(controller: watts, label: 'قدرة السحب (واط)'.tr),
              if (d != null)
                SwitchListTile(
                  title: Text('مستعمل'.tr),
                  value: active,
                  onChanged: (v) => setState(() => active = v),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text('حفظ'.tr),
            ),
          ],
        ),
      ),
    );
    final w = parseNumber(watts.text);
    if (ok != true || name.text.trim().isEmpty || w == null) return;
    await finance.saveDevice(
      clinic.id,
      id: d?.id,
      name: name.text.trim(),
      watts: w,
      active: active,
    );
  }

  Widget _materialTile(BuildContext context, MaterialItem m, double? left) {
    final low = m.active == 1 && left != null && left <= m.lowStock;
    final stock = left == null
        ? 'المخزون غير متتبع'.tr
        : 'المتبقي {0} {1}'.trp([
            trimNumber(double.parse(left.toStringAsFixed(2))),
            unitLabels[m.unit]?.tr,
          ]);
    return ListTile(
      leading: low
          ? const Icon(Icons.warning_amber, color: Colors.orange)
          : null,
      title: Text(m.name),
      subtitle: Text(
        'العبوة {0} / {1} {2}\n{3}'.trp([
          money(m.packagePrice, clinic.currency),
          trimNumber(m.packageQty),
          unitLabels[m.unit]?.tr,
          stock,
        ]),
      ),
      trailing: IconButton(
        tooltip: 'المخزون'.tr,
        icon: const Icon(Icons.inventory_2),
        onPressed: () => _stock(context, m),
      ),
      onTap: () => _material(context, m),
    );
  }

  @override
  Widget build(BuildContext context) {
    final finance = AppScope.of(context).finance;
    return ListView(
      children: [
        ListTile(
          leading: const Icon(Icons.price_change),
          title: Text('تعبئة الأسعار'.tr),
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute(builder: (_) => PriceSetupScreen(clinic: clinic)),
          ),
        ),
        if (admin)
          ListTile(
            leading: const Icon(Icons.currency_exchange),
            title: Text('العملات'.tr),
            subtitle: Text(
              {clinic.currency, ...decodeRates(clinic.rates).keys}.join(' • '),
            ),
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => CurrenciesScreen(clinic: clinic),
              ),
            ),
          ),
        if (admin)
          ListTile(
            leading: const Icon(Icons.bolt),
            title: Text('سعر الكيلوواط ساعة'.tr),
            subtitle: Text(
              '{0} • {1} لكل كيلوواط ساعة'.trp([
                clinic.currency,
                trimNumber(clinic.kwhPrice),
              ]),
            ),
            onTap: () => _pricing(context),
          ),
        ListTile(
          leading: const Icon(Icons.add),
          title: Text('مادة جديدة'.tr),
          onTap: () => _material(context, null),
        ),
        StreamBuilder<Map<String, double>>(
          stream: finance.watchStock(),
          builder: (context, stockSnap) => StreamBuilder<List<MaterialItem>>(
            stream: finance.watchMaterials(),
            builder: (context, snap) => Column(
              children: [
                for (final m in snap.data ?? const <MaterialItem>[])
                  _materialTile(context, m, stockSnap.data?[m.id]),
              ],
            ),
          ),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.add),
          title: Text('جهاز جديد'.tr),
          onTap: () => _device(context, null),
        ),
        StreamBuilder<List<Device>>(
          stream: finance.watchDevices(),
          builder: (context, snap) => Column(
            children: [
              for (final d in snap.data ?? const <Device>[])
                ListTile(
                  title: Text(d.name),
                  subtitle: Text('{0} واط'.trp([trimNumber(d.watts)])),
                  onTap: () => _device(context, d),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
