import '../../core/i18n.dart';

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../data/repositories/finance_repository.dart';
import '../patients/patient_details.dart';
import '../../domain/currency.dart';
import 'currency.dart';
import 'common.dart';
import 'export.dart';

/// رصيد المريض ودفعاته ووصل القبض.
class PaymentsSection extends StatelessWidget {
  const PaymentsSection({
    super.key,
    required this.clinic,
    required this.patientId,
    required this.charged,
  });
  final Clinic clinic;
  final String patientId;
  final double charged;

  Future<void> _add(BuildContext context, double due) async {
    final finance = AppScope.of(context).finance;
    final amount = TextEditingController(text: due > 0 ? trimNumber(due) : '');
    final note = TextEditingController();
    final currency = ValueNotifier(clinic.currency);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('دفعة جديدة'.tr),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CurrencyPicker(
              clinic: clinic,
              value: currency,
              controllers: [amount],
            ),
            ValueListenableBuilder<String>(
              valueListenable: currency,
              builder: (context, c, _) => NumberField(
                controller: amount,
                label: 'المبلغ المقبوض ({0})'.trp([c]),
              ),
            ),
            TextField(
              controller: note,
              decoration: InputDecoration(labelText: 'ملاحظة'.tr),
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
    );
    final value = parseNumber(amount.text);
    if (ok == true && value != null && value > 0) {
      await finance.addPayment(
        clinic.id,
        patientId,
        dayKey(DateTime.now()),
        convert(value, from: rateOf(clinic, currency.value)),
        currencyNote(clinic, value, currency.value, note.text.trim()),
      );
    }
  }

  Future<void> _receipt(
    BuildContext context,
    Payment payment,
    double paid,
  ) async {
    final app = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final patient = await app.patients.watchOne(patientId).first;
      await exportReceipt(
        clinic,
        patient?.fullName ?? '',
        payment,
        charged: charged,
        paid: paid,
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('تعذر إنشاء الوصل: {0}'.trp([e]))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final finance = AppScope.of(context).finance;
    final c = clinic.currency;
    return StreamBuilder<List<Payment>>(
      stream: finance.watchPayments(patientId),
      builder: (context, snap) {
        final payments = snap.data ?? const <Payment>[];
        final paid = payments.fold(0.0, (s, p) => s + p.amount);
        final due = charged - paid;
        return Column(
          children: [
            const Divider(),
            ListTile(
              title: Text(
                due < -0.005
                    ? 'رصيد للمريض: {0}'.trp([money(-due, c)])
                    : 'الباقي عليه: {0}'.trp([money(due.abs(), c)]),
              ),
              subtitle: Text(
                'المطلوب {0} • المدفوع {1}'.trp([
                  money(charged, c),
                  money(paid, c),
                ]),
              ),
              trailing: OutlinedButton.icon(
                icon: const Icon(Icons.payments),
                label: Text('دفعة'.tr),
                onPressed: () => _add(context, due),
              ),
            ),
            for (final p in payments)
              ListTile(
                dense: true,
                title: Text(money(p.amount, c)),
                subtitle: Text('${p.day} ${p.note ?? ''}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'وصل'.tr,
                      icon: const Icon(Icons.receipt_long),
                      onPressed: () => _receipt(context, p, paid),
                    ),
                    IconButton(
                      tooltip: 'حذف'.tr,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => finance.deletePayment(p.id),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class DebtsTab extends StatelessWidget {
  const DebtsTab({super.key, required this.clinic, required this.doctorId});
  final Clinic clinic;
  final String doctorId;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Debt>>(
      stream: AppScope.of(context).finance.watchDebts(),
      builder: (context, snap) {
        final debts = snap.data ?? const <Debt>[];
        final total = debts.fold(0.0, (s, d) => s + d.due);
        return ListView(
          children: [
            ListTile(
              title: Text(
                'مجموع الديون: {0}'.trp([money(total, clinic.currency)]),
              ),
            ),
            for (final d in debts)
              ListTile(
                title: Text(d.name),
                subtitle: Text(d.phone),
                trailing: Text(money(d.due, clinic.currency)),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => PatientDetails(
                      clinic: clinic,
                      doctorId: doctorId,
                      patientId: d.patientId,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
