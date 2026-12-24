import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../domain/costing.dart';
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
            leading: const Icon(Icons.add),
            title: const Text('علاج جديد'),
            onTap: () => _edit(context, null),
          ),
          if (snap.data?.isEmpty ?? false)
            ListTile(
              leading: const Icon(Icons.auto_awesome),
              title: const Text('أضف أمثلة جاهزة للتعديل'),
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
        title: const Text('قالب العلاج'),
        actions: [
          if (widget.procedure != null)
            IconButton(
              tooltip: 'إخفاء',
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
            decoration: const InputDecoration(labelText: 'اسم العلاج'),
          ),
          const SizedBox(height: 10),
          NumberField(
            controller: _price,
            label: 'سعر العلاج ($c)',
            onChanged: (_) => setState(() {}),
          ),
          NumberField(
            controller: _other,
            label: 'تكاليف أخرى: تعقيم، قفازات… ($c)',
            onChanged: (_) => setState(() {}),
          ),
          LinesEditor(
            clinic: widget.clinic,
            lines: _lines,
            onChanged: (v) => setState(() => _lines = v),
          ),
          Card(
            child: ListTile(
              title: Text('تكلفة الجلسة: ${money(cost.total, c)}'),
              subtitle: Text('الربح المتوقع: ${money(price - cost.total, c)}'),
            ),
          ),
          FilledButton(
            onPressed: _ready ? () => _save() : null,
            child: const Text('حفظ'),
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
    final currency = TextEditingController(text: clinic.currency);
    final kwh = TextEditingController(text: trimNumber(clinic.kwhPrice));
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('العملة وسعر الكهرباء'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: currency,
              decoration: const InputDecoration(labelText: 'العملة'),
            ),
            const SizedBox(height: 10),
            NumberField(controller: kwh, label: 'سعر الكيلوواط ساعة'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await repo.updateClinic(
      clinic.id,
      ClinicsCompanion(
        currency: Value(
          currency.text.trim().isEmpty ? r'$' : currency.text.trim(),
        ),
        kwhPrice: Value(parseNumber(kwh.text) ?? 0),
      ),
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
          title: const Text('مادة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'الاسم'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: unit,
                  decoration: const InputDecoration(labelText: 'تُستهلك بوحدة'),
                  items: [
                    for (final u in unitLabels.entries)
                      DropdownMenuItem(value: u.key, child: Text(u.value)),
                  ],
                  onChanged: (v) => setState(() => unit = v!),
                ),
                const SizedBox(height: 10),
                NumberField(controller: price, label: 'سعر العبوة كاملة'),
                NumberField(controller: qty, label: 'كم في العبوة؟'),
                NumberField(
                  controller: low,
                  label: 'نبهني عندما يبقى (بوحدة الاستهلاك)',
                ),
                if (unit == 'ml')
                  DropdownButton<String>(
                    value: volume,
                    items: [
                      for (final v in volumeFactors.keys)
                        DropdownMenuItem(
                          value: v,
                          child: Text('حجم العبوة بـ$v'),
                        ),
                    ],
                    onChanged: (v) => setState(() => volume = v!),
                  ),
                if (m != null)
                  SwitchListTile(
                    title: const Text('مستعملة'),
                    value: active,
                    onChanged: (v) => setState(() => active = v),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('حفظ'),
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
          title: Text('مخزون ${m.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('اشتريت')),
                  ButtonSegment(value: true, label: Text('جرد')),
                ],
                selected: {isCount},
                onSelectionChanged: (v) => setState(() => isCount = v.first),
              ),
              const SizedBox(height: 12),
              NumberField(
                controller: value,
                label: isCount
                    ? 'الموجود الآن (${unitLabels[m.unit]})'
                    : 'عدد العبوات',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('حفظ'),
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
          title: const Text('جهاز'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'الاسم'),
              ),
              const SizedBox(height: 10),
              NumberField(controller: watts, label: 'قدرة السحب (واط)'),
              if (d != null)
                SwitchListTile(
                  title: const Text('مستعمل'),
                  value: active,
                  onChanged: (v) => setState(() => active = v),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('حفظ'),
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
        ? 'المخزون غير متتبع'
        : 'المتبقي ${trimNumber(double.parse(left.toStringAsFixed(2)))} ${unitLabels[m.unit]}';
    return ListTile(
      leading: low
          ? const Icon(Icons.warning_amber, color: Colors.orange)
          : null,
      title: Text(m.name),
      subtitle: Text(
        'العبوة ${money(m.packagePrice, clinic.currency)} / ${trimNumber(m.packageQty)} ${unitLabels[m.unit]}\n$stock',
      ),
      trailing: IconButton(
        tooltip: 'المخزون',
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
        if (admin)
          ListTile(
            leading: const Icon(Icons.bolt),
            title: const Text('العملة وسعر الكهرباء'),
            subtitle: Text(
              '${clinic.currency} • ${trimNumber(clinic.kwhPrice)} لكل كيلوواط ساعة',
            ),
            onTap: () => _pricing(context),
          ),
        ListTile(
          leading: const Icon(Icons.add),
          title: const Text('مادة جديدة'),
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
          title: const Text('جهاز جديد'),
          onTap: () => _device(context, null),
        ),
        StreamBuilder<List<Device>>(
          stream: finance.watchDevices(),
          builder: (context, snap) => Column(
            children: [
              for (final d in snap.data ?? const <Device>[])
                ListTile(
                  title: Text(d.name),
                  subtitle: Text('${trimNumber(d.watts)} واط'),
                  onTap: () => _device(context, d),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
