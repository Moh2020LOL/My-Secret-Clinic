import '../../core/i18n.dart';

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../domain/costing.dart';
import 'common.dart';
import 'lines_editor.dart';
import 'payments.dart';

/// سجل علاجات المريض داخل ملفه (للمدير والطبيب فقط).
class TreatmentsSection extends StatelessWidget {
  const TreatmentsSection({
    super.key,
    required this.clinic,
    required this.doctorId,
    required this.patientId,
  });
  final Clinic clinic;
  final String doctorId;
  final String patientId;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return StreamBuilder<StaffMember?>(
      stream: app.clinic.watchMe(app.userId),
      builder: (context, me) {
        if (me.data == null || me.data!.role == 'secretary') {
          return const SizedBox.shrink();
        }
        return StreamBuilder<List<Treatment>>(
          stream: app.finance.watchTreatments(patientId),
          builder: (context, snap) => Card(
            child: Column(
              children: [
                ListTile(
                  title: Text('العلاجات'.tr),
                  trailing: FilledButton.icon(
                    icon: const Icon(Icons.add),
                    label: Text('تسجيل علاج'.tr),
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => TreatmentScreen(
                          clinic: clinic,
                          doctorId: doctorId,
                          patientId: patientId,
                        ),
                      ),
                    ),
                  ),
                ),
                for (final t in snap.data ?? const <Treatment>[])
                  ListTile(
                    dense: true,
                    title: Text(t.name),
                    subtitle: Text(
                      '${t.day} • ${money(t.price, clinic.currency)}${t.mode == 'special' ? ' • حالة خاصة'.tr : ''}',
                    ),
                    trailing: IconButton(
                      tooltip: 'حذف'.tr,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => app.finance.deleteTreatment(t.id),
                    ),
                  ),
                PaymentsSection(
                  clinic: clinic,
                  patientId: patientId,
                  charged: (snap.data ?? const <Treatment>[]).fold(
                    0.0,
                    (s, t) => s + t.price,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// روتيني: اختر العلاج واحفظ. حالة خاصة: عدّل السعر والكميات لهذا المريض فقط.
class TreatmentScreen extends StatefulWidget {
  const TreatmentScreen({
    super.key,
    required this.clinic,
    required this.doctorId,
    required this.patientId,
  });
  final Clinic clinic;
  final String doctorId;
  final String patientId;
  @override
  State<TreatmentScreen> createState() => _TreatmentScreenState();
}

class _TreatmentScreenState extends State<TreatmentScreen> {
  ProcedureLayout? _procedure;
  List<CostLine> _lines = const [];
  bool _special = false;
  bool _saving = false;
  final _price = TextEditingController();
  final _other = TextEditingController();

  @override
  void dispose() {
    _price.dispose();
    _other.dispose();
    super.dispose();
  }

  Future<void> _choose(ProcedureLayout p) async {
    final lines = await AppScope.of(context).finance
        .currentLines(p.items, widget.clinic.kwhPrice);
    if (!mounted) return;
    setState(() {
      _procedure = p;
      _lines = lines;
      _price.text = trimNumber(p.price);
      _other.text = trimNumber(p.otherCost);
    });
  }

  Future<void> _save() async {
    final price = parseNumber(_price.text);
    if (_saving || _procedure == null || price == null) return;
    setState(() => _saving = true);
    await AppScope.of(context).finance.addTreatment(
      clinicId: widget.clinic.id,
      patientId: widget.patientId,
      doctorId: widget.doctorId,
      day: dayKey(DateTime.now()),
      name: _procedure!.name,
      special: _special,
      price: price,
      lines: _lines,
      otherCost: parseNumber(_other.text) ?? 0,
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final cost = Cost(_lines, parseNumber(_other.text) ?? 0);
    final price = parseNumber(_price.text) ?? 0;
    final c = widget.clinic.currency;
    return Scaffold(
      appBar: AppBar(title: Text('تسجيل علاج'.tr)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          StreamBuilder<List<ProcedureLayout>>(
            stream: app.finance.watchProcedures(),
            builder: (context, snap) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (snap.data?.isEmpty ?? false)
                  Text('لا توجد علاجات بعد. أضفها من «المالية > العلاجات».'.tr),
                for (final p in snap.data ?? const <ProcedureLayout>[])
                  ChoiceChip(
                    label: Text(p.name),
                    selected: _procedure?.id == p.id,
                    onSelected: (_) => _choose(p),
                  ),
              ],
            ),
          ),
          if (_procedure != null) ...[
            const SizedBox(height: 16),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: Text('روتيني'.tr)),
                ButtonSegment(value: true, label: Text('حالة خاصة'.tr)),
              ],
              selected: {_special},
              onSelectionChanged: (v) {
                setState(() => _special = v.first);
                // الرجوع للروتيني يعيد قيم القالب.
                if (!v.first) _choose(_procedure!);
              },
            ),
            const SizedBox(height: 12),
            if (_special) ...[
              NumberField(
                controller: _price,
                label: 'السعر ({0})'.trp([c]),
                onChanged: (_) => setState(() {}),
              ),
              NumberField(
                controller: _other,
                label: 'تكاليف أخرى للجلسة ({0})'.trp([c]),
                onChanged: (_) => setState(() {}),
              ),
              LinesEditor(
                key: ValueKey(_procedure!.id),
                clinic: widget.clinic,
                lines: _lines,
                onChanged: (v) => setState(() => _lines = v),
              ),
            ],
            Card(
              child: ListTile(
                title: Text('السعر: {0}'.trp([money(price, c)])),
                subtitle: Text(
                  'التكلفة: {0} • الربح: {1}'.trp([
                    money(cost.total, c),
                    money(price - cost.total, c),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text('حفظ'.tr),
            ),
          ],
        ],
      ),
    );
  }
}
