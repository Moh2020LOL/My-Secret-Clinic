import '../../core/i18n.dart';

import 'package:flutter/material.dart';

import '../../core/motion.dart';

import '../../core/text_utils.dart';
import '../../data/app_services.dart';
import '../../data/local/database.dart';
import 'patient_details.dart';
import 'patient_form.dart';

enum _Medical {
  allergy('مرضى الحساسية'),
  chronic('أمراض مزمنة'),
  insured('مؤمَّنون'),
  files('لديهم صور');

  const _Medical(this.label);
  final String label;
}

class PatientsScreen extends StatefulWidget {
  const PatientsScreen({
    super.key,
    required this.clinic,
    required this.doctorId,
  });
  final Clinic clinic;
  final String doctorId;
  @override
  State<PatientsScreen> createState() => _PatientsScreenState();
}

class _PatientsScreenState extends State<PatientsScreen> {
  String _query = '';
  final _filters = <_Medical>{};

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) =>
                PatientForm(clinic: widget.clinic, doctorId: widget.doctorId),
          ),
        ),
        icon: const Icon(Icons.person_add),
        label: Text('مريض جديد'.tr),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  decoration: InputDecoration(
                    labelText: 'بحث بالاسم أو الجوال'.tr,
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final f in _Medical.values)
                      FilterChip(
                        label: Text(f.label.tr),
                        selected: _filters.contains(f),
                        onSelected: (on) => setState(
                          () => on ? _filters.add(f) : _filters.remove(f),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<Set<String>>(
              stream: app.patients.watchPatientsWithFiles(),
              builder: (context, files) => StreamBuilder<List<Patient>>(
                stream: app.patients.watchAll(),
                builder: (context, snap) {
                  final withFiles = files.data ?? const <String>{};
                  final items = (snap.data ?? const <Patient>[]).where((p) {
                    if (!matchesPatient(_query, p.fullName, p.phone))
                      return false;
                    return _filters.every(
                      (f) => switch (f) {
                        _Medical.allergy => p.allergies != null,
                        _Medical.chronic => p.chronicDiseases != null,
                        _Medical.insured => p.insuranceCompany != null,
                        _Medical.files => withFiles.contains(p.id),
                      },
                    );
                  }).toList();
                  if (items.isEmpty)
                    return Center(child: Text('لا يوجد مرضى'.tr));
                  return ListView.builder(
                    padding: const EdgeInsets.only(bottom: 88),
                    itemCount: items.length,
                    itemBuilder: (context, i) {
                      final p = items[i];
                      return Appear(
                        index: i,
                        child: ListTile(
                          leading: const CircleAvatar(
                            child: Icon(Icons.person),
                          ),
                          title: Text(p.fullName),
                          subtitle: Text(p.phone),
                          onTap: () => Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (_) => PatientDetails(
                                clinic: widget.clinic,
                                doctorId: widget.doctorId,
                                patientId: p.id,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
