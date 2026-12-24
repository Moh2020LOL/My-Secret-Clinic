import 'package:flutter/material.dart';

import '../../core/text_utils.dart';
import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../data/repositories/patient_repository.dart';

/// يعيد المريض المحفوظ عبر Navigator.pop.
class PatientForm extends StatefulWidget {
  const PatientForm({
    super.key,
    required this.clinic,
    required this.doctorId,
    this.patient,
  });
  final Clinic clinic;
  final String doctorId;
  final Patient? patient;
  @override
  State<PatientForm> createState() => _PatientFormState();
}

class _PatientFormState extends State<PatientForm> {
  final _form = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _c;
  String? _gender;

  @override
  void initState() {
    super.initState();
    final p = widget.patient;
    _gender = p?.gender;
    final age = p?.birthYear == null
        ? ''
        : '${DateTime.now().year - p!.birthYear!}';
    _c = {
      for (final e in <String, String?>{
        'name': p?.fullName,
        'phone': p?.phone,
        'national_id': p?.nationalId,
        'age': age,
        'allergies': p?.allergies,
        'chronic_diseases': p?.chronicDiseases,
        'current_medications': p?.currentMedications,
        'family_history': p?.familyHistory,
        'insurance': p?.insuranceCompany,
      }.entries)
        e.key: TextEditingController(text: e.value ?? ''),
    };
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final repo = AppScope.of(context).patients;
    String text(String k) => _c[k]!.text;
    final id = await repo.save(
      widget.clinic.id,
      PatientInput(
        fullName: text('name'),
        phone: text('phone'),
        gender: _gender,
        nationalId: text('national_id'),
        age: int.tryParse(toLatinDigits(text('age')).trim()),
        allergies: text('allergies'),
        chronicDiseases: text('chronic_diseases'),
        currentMedications: text('current_medications'),
        familyHistory: text('family_history'),
        insuranceCompany: text('insurance'),
      ),
      id: widget.patient?.id,
    );
    final saved = await repo.watchOne(id).first;
    if (mounted) Navigator.pop(context, saved);
  }

  Widget _field(
    String key,
    String label, {
    int lines = 1,
    String? Function(String?)? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: _c[key],
      minLines: lines,
      maxLines: lines == 1 ? 1 : lines + 2,
      validator: validator,
      decoration: InputDecoration(labelText: label),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.patient == null ? 'مريض جديد' : 'تعديل الملف'),
      ),
      body: StreamBuilder<Set<String>>(
        stream: app.clinic.watchDisabledFields(widget.doctorId),
        builder: (context, snap) {
          final off = snap.data ?? const <String>{};
          bool on(String k) => !off.contains(k);
          return Form(
            key: _form,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _field(
                    'name',
                    'الاسم الثلاثي *',
                    validator: (v) =>
                        isTripleName(v ?? '') ? null : 'أدخل الاسم الثلاثي',
                  ),
                  _field(
                    'phone',
                    'رقم الجوال *',
                    validator: (v) =>
                        digitsOnly(v ?? '').length >= 9 ? null : 'رقم غير صحيح',
                  ),
                  if (on('gender'))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: DropdownButtonFormField<String>(
                        initialValue: _gender,
                        decoration: const InputDecoration(labelText: 'الجنس'),
                        items: const [
                          DropdownMenuItem(value: 'male', child: Text('ذكر')),
                          DropdownMenuItem(
                            value: 'female',
                            child: Text('أنثى'),
                          ),
                        ],
                        onChanged: (v) => _gender = v,
                      ),
                    ),
                  if (on('national_id')) _field('national_id', 'رقم الهوية'),
                  if (on('age'))
                    _field(
                      'age',
                      'العمر',
                      validator: (v) {
                        final t = toLatinDigits(v ?? '').trim();
                        if (t.isEmpty) return null;
                        final n = int.tryParse(t);
                        return n != null && n >= 0 && n <= 130
                            ? null
                            : 'عمر غير صحيح';
                      },
                    ),
                  if (on('allergies'))
                    _field('allergies', 'الحساسية', lines: 2),
                  if (on('chronic_diseases'))
                    _field('chronic_diseases', 'الأمراض المزمنة', lines: 2),
                  if (on('current_medications'))
                    _field('current_medications', 'الأدوية الحالية', lines: 2),
                  if (on('family_history'))
                    _field(
                      'family_history',
                      'التاريخ المرضي للعائلة',
                      lines: 2,
                    ),
                  if (on('insurance')) _field('insurance', 'شركة التأمين'),
                  FilledButton(onPressed: _save, child: const Text('حفظ')),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
