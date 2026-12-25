import '../../core/i18n.dart';

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../domain/costing.dart';
import 'catalog.dart';
import '../../domain/currency.dart';
import 'currency.dart';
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
      if (admin) ('التقرير'.tr, _ReportTab(clinic: clinic)),
      ('العلاجات'.tr, ProceduresTab(clinic: clinic)),
      ('المواد'.tr, MaterialsTab(clinic: clinic, admin: admin)),
      ('الديون'.tr, DebtsTab(clinic: clinic, doctorId: doctorId)),
      if (admin) ('المصاريف'.tr, _ExpensesTab(clinic: clinic)),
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
  /// عملة العرض فقط؛ التصدير بالعملة الأساسية.
  late final _view = ValueNotifier(widget.clinic.currency);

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
      messenger.showSnackBar(
        SnackBar(content: Text('تعذر التصدير: {0}'.trp([e]))),
      );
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
                  label: Text('اليوم'.tr),
                  onPressed: () => _range(today, today),
                ),
                ActionChip(
                  label: Text('هذا الشهر'.tr),
                  onPressed: () =>
                      _range(DateTime(today.year, today.month), today),
                ),
                ActionChip(
                  label: Text('هذه السنة'.tr),
                  onPressed: () => _range(DateTime(today.year), today),
                ),
                ActionChip(label: Text('فترة محددة'.tr), onPressed: _pick),
                ActionChip(
                  avatar: const Icon(Icons.refresh, size: 18),
                  label: Text('تحديث'.tr),
                  onPressed: () => _range(_from, _to),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text('من {0} إلى {1}'.trp([dayKey(_from), dayKey(_to)])),
            ),
            if (snap.hasError) Text('تعذر حساب التقرير: {0}'.trp([snap.error])),
            if (r != null) ...[
              CurrencyPicker(clinic: widget.clinic, value: _view),
              ValueListenableBuilder<String>(
                valueListenable: _view,
                builder: (context, view, _) => Card(
                  child: Column(
                    children: [
                      for (final (label, value) in r.summary())
                        ListTile(
                          dense: true,
                          title: Text(label),
                          trailing: Text(
                            money(
                              convert(value, to: rateOf(widget.clinic, view)),
                              view,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              for (final e in r.byProcedure.entries)
                ListTile(
                  title: Text('${e.key} × ${e.value.count}'),
                  subtitle: Text('إيراد {0}'.trp([money(e.value.revenue, c)])),
                  trailing: Text('ربح {0}'.trp([money(e.value.profit, c)])),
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
    final currency = ValueNotifier(clinic.currency);
    var date = DateTime.now();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('مصروف جديد'.tr),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: category,
                isExpanded: true,
                items: [
                  for (final e in expenseLabels.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value.tr)),
                ],
                onChanged: (v) => category = v!,
              ),
              const SizedBox(height: 10),
              CurrencyPicker(
                clinic: clinic,
                value: currency,
                controllers: [amount],
              ),
              ValueListenableBuilder<String>(
                valueListenable: currency,
                builder: (context, c, _) => NumberField(
                  controller: amount,
                  label: 'المبلغ ({0})'.trp([c]),
                ),
              ),
              TextField(
                controller: note,
                decoration: InputDecoration(labelText: 'ملاحظة'.tr),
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
                child: Text(uiDay(date)),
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
    final value = parseNumber(amount.text);
    if (ok == true && value != null) {
      await finance.addExpense(
        clinic.id,
        dayKey(date),
        category,
        convert(value, from: rateOf(clinic, currency.value)),
        currencyNote(clinic, value, currency.value, note.text.trim()),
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
            title: Text('مصروف جديد'.tr),
            onTap: () => _add(context),
          ),
          for (final e in snap.data ?? const <Expense>[])
            ListTile(
              title: Text(
                '${expenseLabels[e.category]?.tr} • ${money(e.amount, clinic.currency)}',
              ),
              subtitle: Text('${e.day} ${e.note ?? ''}'),
              trailing: IconButton(
                tooltip: 'حذف'.tr,
                icon: const Icon(Icons.delete_outline),
                onPressed: () => finance.deleteExpense(e.id),
              ),
            ),
        ],
      ),
    );
  }
}
