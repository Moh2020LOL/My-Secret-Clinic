import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../domain/enums.dart';
import '../finance/treatments.dart';
import 'patient_form.dart';

class PatientDetails extends StatelessWidget {
  const PatientDetails({
    super.key,
    required this.clinic,
    required this.doctorId,
    required this.patientId,
  });
  final Clinic clinic;
  final String doctorId;
  final String patientId;

  Future<void> _addImages(BuildContext context) async {
    final app = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final category = await showDialog<FileCategory>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('نوع الصورة'),
        children: [
          for (final c in FileCategory.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, c),
              child: Text(c.label),
            ),
        ],
      ),
    );
    if (category == null) return;
    for (final picked in await ImagePicker().pickMultiImage()) {
      try {
        await app.files.add(
          clinicId: clinic.id,
          patientId: patientId,
          category: category.db,
          original: await picked.readAsBytes(),
        );
      } on FormatException catch (e) {
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return StreamBuilder<Patient?>(
      stream: app.patients.watchOne(patientId),
      builder: (context, snap) {
        final p = snap.data;
        if (p == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        return StreamBuilder<Set<String>>(
          stream: app.clinic.watchDisabledFields(doctorId),
          builder: (context, offSnap) {
            final off = offSnap.data ?? const <String>{};
            final rows = <(String, String, String?)>[
              ('phone', 'الجوال', p.phone),
              (
                'gender',
                'الجنس',
                p.gender == null ? null : (p.gender == 'male' ? 'ذكر' : 'أنثى'),
              ),
              ('national_id', 'رقم الهوية', p.nationalId),
              (
                'age',
                'العمر',
                p.birthYear == null
                    ? null
                    : '${DateTime.now().year - p.birthYear!}',
              ),
              ('allergies', 'الحساسية', p.allergies),
              ('chronic_diseases', 'الأمراض المزمنة', p.chronicDiseases),
              ('current_medications', 'الأدوية الحالية', p.currentMedications),
              ('family_history', 'تاريخ العائلة', p.familyHistory),
              ('insurance', 'التأمين', p.insuranceCompany),
            ];
            return Scaffold(
              appBar: AppBar(
                title: Text(p.fullName),
                actions: [
                  IconButton(
                    tooltip: 'تعديل',
                    icon: const Icon(Icons.edit),
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => PatientForm(
                          clinic: clinic,
                          doctorId: doctorId,
                          patient: p,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              floatingActionButton: off.contains('files')
                  ? null
                  : FloatingActionButton.extended(
                      onPressed: () => _addImages(context),
                      icon: const Icon(Icons.add_photo_alternate),
                      label: const Text('إضافة صور'),
                    ),
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final (key, label, value) in rows)
                    if (value != null && !off.contains(key))
                      ListTile(
                        dense: true,
                        title: Text(label),
                        subtitle: Text(value),
                      ),
                  TreatmentsSection(
                    clinic: clinic,
                    doctorId: doctorId,
                    patientId: patientId,
                  ),
                  if (!off.contains('files')) _Gallery(patientId: patientId),
                  const SizedBox(height: 88),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _Gallery extends StatelessWidget {
  const _Gallery({required this.patientId});
  final String patientId;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return StreamBuilder<List<PatientFile>>(
      stream: app.patients.watchFiles(patientId),
      builder: (context, snap) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final f in snap.data ?? const <PatientFile>[])
            _Thumb(key: ValueKey(f.id), file: f),
        ],
      ),
    );
  }
}

class _Thumb extends StatefulWidget {
  const _Thumb({super.key, required this.file});
  final PatientFile file;
  @override
  State<_Thumb> createState() => _ThumbState();
}

class _ThumbState extends State<_Thumb> {
  Future<Uint8List?>? _bytes;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bytes ??= AppScope.of(context).files.read(widget.file.id);
  }

  void _open(Uint8List bytes) {
    final app = AppScope.of(context);
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: InteractiveViewer(child: Image.memory(bytes))),
            OverflowBar(
              children: [
                TextButton(
                  onPressed: () {
                    app.files.delete(widget.file.id, widget.file.storagePath);
                    Navigator.pop(context);
                  },
                  child: const Text('حذف نهائي'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('إغلاق'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final label = FileCategory.values
        .firstWhere(
          (c) => c.db == widget.file.category,
          orElse: () => FileCategory.exam,
        )
        .label;
    return FutureBuilder<Uint8List?>(
      future: _bytes,
      builder: (context, snap) {
        final bytes = snap.data;
        return InkWell(
          onTap: bytes == null
              ? () => setState(() {
                  _bytes = AppScope.of(context).files.read(widget.file.id);
                })
              : () => _open(bytes),
          child: Column(
            children: [
              SizedBox.square(
                dimension: 110,
                child: bytes == null
                    ? const Icon(Icons.cloud_download)
                    : Image.memory(bytes, fit: BoxFit.cover),
              ),
              Text(label),
            ],
          ),
        );
      },
    );
  }
}
