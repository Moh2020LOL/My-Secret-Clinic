import 'package:flutter/material.dart';

import '../../core/i18n.dart';
import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../data/repositories/report_repository.dart';
import '../../domain/layouts.dart';
import '../finance/packs.dart';

/// الطبيب يشغّل اختصاصاته، ويعدّل النماذج أو يحذف أو يضيف.
class LayoutsScreen extends StatelessWidget {
  const LayoutsScreen({
    super.key,
    required this.clinic,
    required this.doctorId,
  });
  final Clinic clinic;
  final String doctorId;

  void _edit(BuildContext context, Layout? layout) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) =>
              _LayoutForm(clinic: clinic, doctorId: doctorId, layout: layout),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text('النماذج والاختصاصات'.tr)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, null),
        icon: const Icon(Icons.add),
        label: Text('نموذج جديد'.tr),
      ),
      body: StreamBuilder<List<LayoutRow>>(
        stream: app.reports.watchRows(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final chosen = ReportRepository.specialties(snap.data!, doctorId);
          final layouts = ReportRepository.layouts(snap.data!);
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
            children: [
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text('شغّل اختصاصك فقط، ثم عدّل نماذجه كما تريد.'.tr),
              ),
              for (final s in specialtiesOf(layouts))
                Card(
                  child: Column(
                    children: [
                      SwitchListTile(
                        title: Text(s),
                        value: chosen[s] ?? false,
                        onChanged: (v) async {
                          await app.reports.setSpecialty(
                            clinic.id,
                            doctorId,
                            s,
                            v,
                          );
                          if (v && context.mounted) {
                            await addSpecialtyPack(context, clinic, s);
                          }
                        },
                      ),
                      if (chosen[s] ?? false)
                        for (final l in layouts.where((l) => l.specialty == s))
                          ListTile(
                            dense: true,
                            title: Text(l.title),
                            onTap: () => _edit(context, l),
                            trailing: IconButton(
                              tooltip: 'حذف'.tr,
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => app.reports.saveLayout(
                                clinic.id,
                                l,
                                active: false,
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _LayoutForm extends StatefulWidget {
  const _LayoutForm({
    required this.clinic,
    required this.doctorId,
    required this.layout,
  });
  final Clinic clinic;
  final String doctorId;
  final Layout? layout;

  @override
  State<_LayoutForm> createState() => _LayoutFormState();
}

class _LayoutFormState extends State<_LayoutForm> {
  late final _title = TextEditingController(text: widget.layout?.title);
  late final _specialty = TextEditingController(text: widget.layout?.specialty);
  late final _fields = TextEditingController(
    text: widget.layout?.fields.join('\n'),
  );

  @override
  void dispose() {
    _title.dispose();
    _specialty.dispose();
    _fields.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final specialty = _specialty.text.trim();
    final fields = splitFields(_fields.text);
    if (title.isEmpty || specialty.isEmpty || fields.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('املأ كل الخانات'.tr)));
      return;
    }
    final reports = AppScope.of(context).reports;
    final navigator = Navigator.of(context);
    await reports.saveLayout(
      widget.clinic.id,
      Layout(widget.layout?.key ?? '', specialty, title, fields),
    );
    await reports.setSpecialty(
      widget.clinic.id,
      widget.doctorId,
      specialty,
      true,
    );
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.layout == null ? 'نموذج جديد'.tr : 'تعديل'.tr),
    ),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _title,
            decoration: InputDecoration(labelText: 'اسم النموذج'.tr),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _specialty,
            decoration: InputDecoration(labelText: 'الاختصاص'.tr),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _fields,
            minLines: 6,
            maxLines: null,
            decoration: InputDecoration(labelText: 'الحقول (سطر لكل حقل)'.tr),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: Text('حفظ'.tr)),
        ],
      ),
    ),
  );
}
