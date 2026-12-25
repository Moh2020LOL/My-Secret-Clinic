import '../../core/i18n.dart';

import 'package:flutter/material.dart';

import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../domain/costing.dart';
import 'common.dart';

/// قائمة المواد والأجهزة المستهلكة، مع تعديل الكمية.
class LinesEditor extends StatelessWidget {
  const LinesEditor({
    super.key,
    required this.clinic,
    required this.lines,
    required this.onChanged,
  });
  final Clinic clinic;
  final List<CostLine> lines;
  final ValueChanged<List<CostLine>> onChanged;

  Future<void> _add(BuildContext context) async {
    final repo = AppScope.of(context).finance;
    final materials = (await repo.watchMaterials().first).where(
      (m) => m.active == 1,
    );
    final devices = (await repo.watchDevices().first).where(
      (d) => d.active == 1,
    );
    if (!context.mounted) return;
    final options = [
      for (final m in materials)
        CostLine(
          refId: m.id,
          isDevice: false,
          name: m.name,
          qty: 1,
          unitCost: materialUnitCost(m.packagePrice, m.packageQty),
        ),
      for (final d in devices)
        CostLine(
          refId: d.id,
          isDevice: true,
          name: d.name,
          qty: 10,
          unitCost: deviceMinuteCost(d.watts, clinic.kwhPrice),
        ),
    ];
    final picked = await showDialog<CostLine>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('إضافة مادة أو جهاز'.tr),
        children: [
          if (options.isEmpty)
            Padding(
              padding: EdgeInsets.all(16),
              child: Text('أضف المواد والأجهزة أولاً من تبويب «المواد».'.tr),
            ),
          for (final o in options)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, o),
              child: Text(
                o.isDevice ? '{0} (جهاز، بالدقيقة)'.trp([o.name]) : o.name,
              ),
            ),
        ],
      ),
    );
    if (picked != null) onChanged([...lines, picked]);
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < lines.length; i++)
        Padding(
          key: ValueKey('${lines[i].refId}-$i-${lines.length}'),
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${lines[i].name}\n${money(lines[i].total, clinic.currency)}',
                ),
              ),
              SizedBox(
                width: 110,
                child: TextFormField(
                  initialValue: trimNumber(lines[i].qty),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: lines[i].isDevice ? 'دقائق'.tr : 'الكمية'.tr,
                  ),
                  onChanged: (v) => onChanged(
                    [...lines]..[i] = lines[i].withQty(parseNumber(v) ?? 0),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'حذف'.tr,
                icon: const Icon(Icons.close),
                onPressed: () => onChanged([...lines]..removeAt(i)),
              ),
            ],
          ),
        ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: () => _add(context),
          icon: const Icon(Icons.add),
          label: Text('إضافة مادة أو جهاز'.tr),
        ),
      ),
    ],
  );
}
