import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/motion.dart';
import '../../core/text_utils.dart';
import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../data/repositories/report_repository.dart';
import '../../domain/layouts.dart';
import '../finance/export.dart';
import 'layouts_screen.dart';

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
    for (final (_, value) in widget.content) TextEditingController(text: value),
  ];
  bool _saving = false;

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
    final navigator = Navigator.of(context);
    await AppScope.of(context).reports.saveReport(
      id: widget.report?.id,
      clinicId: widget.clinic.id,
      patientId: widget.patient.id,
      doctorId: widget.doctorId,
      day: dayKey(DateTime.now()),
      title: widget.title,
      content: [
        for (var i = 0; i < _fields.length; i++)
          (widget.content[i].$1, _fields[i].text),
      ],
    );
    navigator.pop();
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

  Future<void> _share(
    BuildContext context,
    PatientReport r, {
    required bool pdf,
  }) async {
    final app = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final doctors = await app.clinic.watchDoctors().first;
      final doctor = doctors
          .where((d) => d.id == r.doctorId)
          .map((d) => d.fullName)
          .firstOrNull;
      final text = reportText(
        clinic: clinic.name,
        doctor: doctor ?? '',
        patient: patient.fullName,
        day: r.day,
        title: r.title,
        content: decodeContent(r.content),
      );
      if (pdf) {
        await exportTextPdf(text, '${r.title} ${r.day}.pdf');
      } else {
        final opened = await launchUrl(
          Uri.https(
            'wa.me',
            '/${waNumber(patient.phone, clinic.countryCode)}',
            {'text': text},
          ),
          mode: LaunchMode.externalApplication,
        );
        if (!opened) {
          messenger.showSnackBar(SnackBar(content: Text('تعذر فتح واتساب'.tr)));
        }
      }
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('تعذرت المشاركة: {0}'.trp([e]))),
      );
    }
  }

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
                    trailing: PopupMenuButton<String>(
                      icon: const Icon(Icons.share),
                      tooltip: 'مشاركة'.tr,
                      onSelected: (v) => v == 'delete'
                          ? _delete(context, r)
                          : _share(context, r, pdf: v == 'pdf'),
                      itemBuilder: (context) => [
                        PopupMenuItem(value: 'wa', child: Text('واتساب'.tr)),
                        PopupMenuItem(
                          value: 'pdf',
                          child: Text('مشاركة PDF'.tr),
                        ),
                        PopupMenuItem(value: 'delete', child: Text('حذف'.tr)),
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
