import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/text_utils.dart';
import '../local/database.dart';

class PatientInput {
  PatientInput({
    required this.fullName,
    required this.phone,
    this.gender,
    this.nationalId,
    this.age,
    this.allergies,
    this.chronicDiseases,
    this.currentMedications,
    this.familyHistory,
    this.insuranceCompany,
  });
  final String fullName;
  final String phone;
  final String? gender, nationalId, allergies, chronicDiseases;
  final String? currentMedications, familyHistory, insuranceCompany;
  final int? age;
}

class PatientRepository {
  PatientRepository(this.db);
  final AppDatabase db;

  Stream<List<Patient>> watchAll() => (db.select(
    db.patients,
  )..orderBy([(t) => OrderingTerm(expression: t.fullName)])).watch();

  Stream<Patient?> watchOne(String id) => (db.select(
    db.patients,
  )..where((t) => t.id.equals(id))).watchSingleOrNull();

  Stream<List<PatientFile>> watchFiles(String patientId) => (db.select(
    db.patientFiles,
  )..where((t) => t.patientId.equals(patientId))).watch();

  Stream<Set<String>> watchPatientsWithFiles() => db
      .select(db.patientFiles)
      .watch()
      .map((rows) => rows.map((r) => r.patientId).toSet());

  /// إضافة (id == null) أو تعديل. يعيد معرف المريض.
  Future<String> save(String clinicId, PatientInput input, {String? id}) async {
    String? clean(String? v) =>
        (v == null || v.trim().isEmpty) ? null : v.trim();
    final newId = id ?? const Uuid().v4();
    final row = PatientsCompanion(
      id: Value(newId),
      clinicId: Value(clinicId),
      fullName: Value(input.fullName.trim()),
      phone: Value(toLatinDigits(input.phone).trim()),
      phoneKey: Value(phoneKey(input.phone)),
      gender: Value(input.gender),
      nationalId: Value(clean(input.nationalId)),
      birthYear: Value(
        input.age == null ? null : DateTime.now().year - input.age!,
      ),
      allergies: Value(clean(input.allergies)),
      chronicDiseases: Value(clean(input.chronicDiseases)),
      currentMedications: Value(clean(input.currentMedications)),
      familyHistory: Value(clean(input.familyHistory)),
      insuranceCompany: Value(clean(input.insuranceCompany)),
    );
    if (id == null) {
      await db
          .into(db.patients)
          .insert(
            row.copyWith(
              createdAt: Value(DateTime.now().toUtc().toIso8601String()),
            ),
          );
    } else {
      await (db.update(db.patients)..where((t) => t.id.equals(id))).write(row);
    }
    return newId;
  }
}
