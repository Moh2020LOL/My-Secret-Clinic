import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../domain/costing.dart';
import 'catalog.dart';
import 'common.dart';
import 'export.dart';
import 'payments.dart';

class FinanceScreen extends StatelessWidget {
  const FinanceScreen({
    super.key,
    required this.clinic,
    required this.admin,
    required this.doctorId,
  });
  final String doctorId;
  final Clinic clinic;
  final bool admin; // التقرير والمصاريف لصاحب العيادة فقط

  @override
  Widget build(BuildContext context) {
    final tabs = <(String, Widget)>[
      if (admin) ('التقرير', _ReportTab(clinic: clinic)),
      ('العلاجات', ProceduresTab(clinic: clinic)),
      ('المواد', MaterialsTab(clinic: clinic, admin: admin)),
      ('الديون', DebtsTab(clinic: clinic, doctorId: doctorId)),
      if (admin) ('المصاريف', _ExpensesTab(clinic: clinic)),
    ];
    return DefaultTabController(
      length: tabs.length,
      child: Column(
        children: [
          TabBar(
            isScrollable: true,
            tabs: [for (final t in tabs) Tab(text: t.$1)],
          ),
          Expanded(child: TabBarView(children: [for (final t in tabs) t.$2])),
        ],
      ),
    );
  }
}

class _ReportTab extends StatefulWidget {
  const _ReportTab({required this.clinic});
  final Clinic clinic;
  @override
  State<_ReportTab> createState() => _ReportTabState();
}

class _ReportTabState extends State<_ReportTab> {
  late DateTime _from = DateTime(DateTime.now().year, DateTime.now().month);
  late DateTime _to = dateOnly(DateTime.now());
  Future<Report>? _report;

  Future<Report> _load() =>
      AppScope.of(context).finance.report(dayKey(_from), dayKey(_to));

  void _range(DateTime from, DateTime to) => setState(() {
    _from = from;
    _to = to;
    _report = _load();
  });

  Future<void> _pick() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDateRange: DateTimeRange(start: _from, end: _to),
    );
    if (r != null) _range(r.start, r.end);
  }

  Future<void> _export(Future<void> Function() run) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await run();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('تعذر التصدير: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    final c = widget.clinic.currency;
    _report ??= _load();
    return FutureBuilder<Report>(
      future: _report,
      builder: (context, snap) {
        final r = snap.data;
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  label: const Text('اليوم'),
                  onPressed: () => _range(today, today),
                ),
                ActionChip(
                  label: const Text('هذا الشهر'),
                  onPressed: () =>
                      _range(DateTime(today.year, today.month), today),
                ),
                ActionChip(
                  label: const Text('هذه السنة'),
                  onPressed: () => _range(DateTime(today.year), today),
                ),
                ActionChip(label: const Text('فترة محددة'), onPressed: _pick),
                ActionChip(
                  avatar: const Icon(Icons.refresh, size: 18),
                  label: const Text('تحديث'),
                  onPressed: () => _range(_from, _to),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text('من ${dayKey(_from)} إلى ${dayKey(_to)}'),
            ),
            if (snap.hasError) Text('تعذر حساب التقرير: ${snap.error}'),
            if (r != null) ...[
              Card(
                child: Column(
                  children: [
                    for (final (label, value) in r.summary())
                      ListTile(
                        dense: true,
                        title: Text(label),
                        trailing: Text(money(value, c)),
                      ),
                  ],
                ),
              ),
              for (final e in r.byProcedure.entries)
                ListTile(
                  title: Text('${e.key} × ${e.value.count}'),
                  subtitle: Text('إيراد ${money(e.value.revenue, c)}'),
                  trailing: Text('ربح ${money(e.value.profit, c)}'),
                ),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton.icon(
                    icon: const Icon(Icons.picture_as_pdf),
                    label: const Text('PDF'),
                    onPressed: () => _export(
                      () => exportPdf(
                        r,
                        dayKey(_from),
                        dayKey(_to),
                        widget.clinic.name,
                        c,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.table_view),
                    label: const Text('CSV'),
                    onPressed: () =>
                        _export(() => exportCsv(r, dayKey(_from), dayKey(_to))),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ExpensesTab extends StatelessWidget {
  const _ExpensesTab({required this.clinic});
  final Clinic clinic;

  Future<void> _add(BuildContext context) async {
    final finance = AppScope.of(context).finance;
    final amount = TextEditingController();
    final note = TextEditingController();
    var category = 'electricity';
    var date = DateTime.now();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('مصروف جديد'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: category,
                isExpanded: true,
                items: [
                  for (final e in expenseLabels.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) => category = v!,
              ),
              const SizedBox(height: 10),
              NumberField(
                controller: amount,
                label: 'المبلغ (${clinic.currency})',
              ),
              TextField(
                controller: note,
                decoration: const InputDecoration(labelText: 'ملاحظة'),
              ),
              TextButton(
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: date,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                  );
                  if (d != null) setState(() => date = d);
                },
                child: Text(formatDay(date)),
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
    final value = parseNumber(amount.text);
    if (ok == true && value != null) {
      await finance.addExpense(
        clinic.id,
        dayKey(date),
        category,
        value,
        note.text.trim(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final finance = AppScope.of(context).finance;
    return StreamBuilder<List<Expense>>(
      stream: finance.watchExpenses(),
      builder: (context, snap) => ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('مصروف جديد'),
            onTap: () => _add(context),
          ),
          for (final e in snap.data ?? const <Expense>[])
            ListTile(
              title: Text(
                '${expenseLabels[e.category]} • ${money(e.amount, clinic.currency)}',
              ),
              subtitle: Text('${e.day} ${e.note ?? ''}'),
              trailing: IconButton(
                tooltip: 'حذف',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => finance.deleteExpense(e.id),
              ),
            ),
        ],
      ),
    );
  }
}
