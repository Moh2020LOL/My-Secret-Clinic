import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/motion.dart';
import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../data/repositories/report_repository.dart';
import 'layouts_screen.dart';
import 'send_report.dart';

void _push(BuildContext context, Widget page) =>
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));

/// اختيار النموذج لمريض.
class PickLayoutScreen extends StatelessWidget {
  const PickLayoutScreen({
    super.key,
    required this.clinic,
    required this.doctorId,
    required this.patient,
  });
  final Clinic clinic;
  final String doctorId;
  final Patient patient;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('اختر النموذج'.tr),
        actions: [
          IconButton(
            tooltip: 'النماذج والاختصاصات'.tr,
            icon: const Icon(Icons.tune),
            onPressed: () => _push(
              context,
              LayoutsScreen(clinic: clinic, doctorId: doctorId),
            ),
          ),
        ],
      ),
      body: StreamBuilder<List<LayoutRow>>(
        stream: app.reports.watchRows(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final chosen = ReportRepository.specialties(snap.data!, doctorId);
          final layouts = [
            for (final l in ReportRepository.layouts(snap.data!))
              if (chosen[l.specialty] ?? false) l,
          ];
          if (layouts.isEmpty) {
            return Center(
              child: FilledButton.icon(
                icon: const Icon(Icons.medical_services),
                label: Text('اختر اختصاصك أولاً'.tr),
                onPressed: () => _push(
                  context,
                  LayoutsScreen(clinic: clinic, doctorId: doctorId),
                ),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              for (final (i, l) in layouts.indexed)
                Appear(
                  index: i,
                  child: Card(
                    child: ListTile(
                      leading: const Icon(Icons.description),
                      title: Text(l.title),
                      subtitle: Text(l.specialty),
                      onTap: () =>
                          Navigator.of(context).pushReplacement<void, void>(
                            MaterialPageRoute(
                              builder: (_) => ReportForm(
                                clinic: clinic,
                                doctorId: doctorId,
                                patient: patient,
                                title: l.title,
                                content: [for (final f in l.fields) (f, '')],
                              ),
                            ),
                          ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// تعبئة تقرير جديد أو تعديل محفوظ.
class ReportForm extends StatefulWidget {
  const ReportForm({
    super.key,
    required this.clinic,
    required this.doctorId,
    required this.patient,
    required this.title,
    required this.content,
    this.report,
  });
  final Clinic clinic;
  final String doctorId;
  final Patient patient;
  final String title;
  final List<(String, String)> content;
  final PatientReport? report;

  @override
  State<ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<ReportForm> {
  late final _fields = [
    for (final (_, value) in widget.content)
      TextEditingController(text: value)..addListener(_changed),
  ];
  bool _saving = false;
  late String? _id = widget.report?.id;
  late final String _day = widget.report?.day ?? dayKey(DateTime.now());
  List<String>? _saved; // النصوص كما حُفظت آخر مرة

  List<String> get _values => [for (final c in _fields) c.text];

  /// زر الإرسال يظهر فقط والمعروض مطابق للمحفوظ.
  void _changed() {
    if (_saved != null && !listEquals(_saved, _values)) {
      setState(() => _saved = null);
    }
  }

  List<(String, String)> _content(List<String> values) => [
    for (var i = 0; i < values.length; i++) (widget.content[i].$1, values[i]),
  ];

  @override
  void dispose() {
    for (final c in _fields) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final values = _values;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final id = await AppScope.of(context).reports.saveReport(
        id: _id,
        clinicId: widget.clinic.id,
        patientId: widget.patient.id,
        doctorId: widget.doctorId,
        day: _day,
        title: widget.title,
        content: _content(values),
      );
      if (!mounted) return;
      setState(() {
        _id = id;
        // إن عُدّل النص أثناء الحفظ فلا يُعرض زر الإرسال.
        _saved = listEquals(values, _values) ? values : null;
      });
      messenger.showSnackBar(SnackBar(content: Text('تم الحفظ'.tr)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.patient.fullName),
          for (var i = 0; i < _fields.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: TextField(
                controller: _fields[i],
                minLines: 1,
                maxLines: null,
                decoration: InputDecoration(labelText: widget.content[i].$1),
              ),
            ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.save),
            label: Text('حفظ'.tr),
          ),
          if (_saved case final saved?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Appear(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.send),
                  label: Text('إرسال التشخيص'.tr),
                  onPressed: () => showSendReport(
                    context,
                    clinic: widget.clinic,
                    patient: widget.patient,
                    draft: ReportDraft(
                      doctorId: widget.doctorId,
                      day: _day,
                      title: widget.title,
                      content: _content(saved),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// قسم التقارير داخل ملف المريض: فتح، تعديل، مشاركة.
class ReportsSection extends StatelessWidget {
  const ReportsSection({
    super.key,
    required this.clinic,
    required this.doctorId,
    required this.patient,
  });
  final Clinic clinic;
  final String doctorId;
  final Patient patient;

  Future<void> _delete(BuildContext context, PatientReport r) async {
    final reports = AppScope.of(context).reports;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('حذف التقرير؟'.tr),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('إلغاء'.tr),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('حذف'.tr),
          ),
        ],
      ),
    );
    if (sure == true) await reports.deleteReport(r.id);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    // السكرتارية لا ترى التقارير الطبية.
    return StreamBuilder<StaffMember?>(
      stream: app.clinic.watchMe(app.userId),
      builder: (context, me) => me.data == null || me.data!.role == 'secretary'
          ? const SizedBox.shrink()
          : _list(context, app),
    );
  }

  Widget _list(BuildContext context, AppServices app) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: FilledButton.icon(
            icon: const Icon(Icons.note_add),
            label: Text('تقرير طبي جديد'.tr),
            onPressed: () => _push(
              context,
              PickLayoutScreen(
                clinic: clinic,
                doctorId: doctorId,
                patient: patient,
              ),
            ),
          ),
        ),
        StreamBuilder<List<PatientReport>>(
          stream: app.reports.watchReports(patient.id),
          builder: (context, snap) => Column(
            children: [
              for (final r in snap.data ?? const <PatientReport>[])
                Card(
                  child: ListTile(
                    title: Text(r.title),
                    subtitle: Text(r.day),
                    onTap: () => _push(
                      context,
                      ReportForm(
                        clinic: clinic,
                        doctorId: r.doctorId,
                        patient: patient,
                        title: r.title,
                        content: decodeContent(r.content),
                        report: r,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'إرسال التشخيص'.tr,
                          icon: const Icon(Icons.send),
                          onPressed: () => showSendReport(
                            context,
                            clinic: clinic,
                            patient: patient,
                            draft: ReportDraft(
                              doctorId: r.doctorId,
                              day: r.day,
                              title: r.title,
                              content: decodeContent(r.content),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'حذف'.tr,
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _delete(context, r),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
