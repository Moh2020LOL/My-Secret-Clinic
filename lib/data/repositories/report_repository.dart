import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/layouts.dart';
import '../local/database.dart';

List<(String, String)> decodeContent(String json) => [
  for (final row in jsonDecode(json) as List)
    ((row as List)[0] as String, row[1] as String),
];

class ReportRepository {
  ReportRepository(this.db);
  final AppDatabase db;

  Stream<List<LayoutRow>> watchRows() => db.select(db.reportLayouts).watch();

  static List<Layout> layouts(List<LayoutRow> rows) => mergeLayouts([
    for (final r in rows)
      if (r.kind == 'layout')
        SavedLayout(r.layoutKey, r.specialty, r.title, r.fields, r.active == 1),
  ]);

  /// اختيار الطبيب للاختصاصات؛ فارغ = لم يختر بعد.
  static Map<String, bool> specialties(List<LayoutRow> rows, String doctorId) =>
      {
        for (final r in rows)
          if (r.kind == 'specialty' && r.doctorId == doctorId)
            r.specialty: r.active == 1,
      };

  Future<void> _upsert(
    String clinicId, {
    required String kind,
    required String key,
    String? doctorId,
    required String specialty,
    String title = '',
    String fields = '',
    required bool active,
  }) async {
    final old =
        await (db.select(db.reportLayouts)..where(
              (t) =>
                  t.kind.equals(kind) &
                  t.layoutKey.equals(key) &
                  (doctorId == null
                      ? t.doctorId.isNull()
                      : t.doctorId.equals(doctorId)),
            ))
            .get();
    final row = ReportLayoutsCompanion(
      clinicId: Value(clinicId),
      doctorId: Value(doctorId),
      kind: Value(kind),
      layoutKey: Value(key),
      specialty: Value(specialty),
      title: Value(title),
      fields: Value(fields),
      active: Value(active ? 1 : 0),
    );
    if (old.isEmpty) {
      await db
          .into(db.reportLayouts)
          .insert(row.copyWith(id: Value(const Uuid().v4())));
    } else {
      await (db.update(
        db.reportLayouts,
      )..where((t) => t.id.equals(old.first.id))).write(row);
    }
  }

  Future<void> setSpecialty(
    String clinicId,
    String doctorId,
    String specialty,
    bool active,
  ) => _upsert(
    clinicId,
    kind: 'specialty',
    key: specialty,
    doctorId: doctorId,
    specialty: specialty,
    active: active,
  );

  Future<void> saveLayout(
    String clinicId,
    Layout layout, {
    bool active = true,
  }) => _upsert(
    clinicId,
    kind: 'layout',
    key: layout.key.isEmpty ? const Uuid().v4() : layout.key,
    specialty: layout.specialty,
    title: layout.title,
    fields: layout.fields.join('\n'),
    active: active,
  );

  Stream<List<PatientReport>> watchReports(String patientId) =>
      (db.select(db.patientReports)
            ..where((t) => t.patientId.equals(patientId))
            ..orderBy([
              (t) => OrderingTerm.desc(t.day),
              (t) => OrderingTerm.desc(t.createdAt),
            ]))
          .watch();

  /// يعيد معرّف التقرير.
  Future<String> saveReport({
    String? id,
    required String clinicId,
    required String patientId,
    required String doctorId,
    required String day,
    required String title,
    required List<(String, String)> content,
  }) async {
    final json = jsonEncode([
      for (final (label, value) in content) [label, value],
    ]);
    if (id != null) {
      await (db.update(db.patientReports)..where((t) => t.id.equals(id))).write(
        PatientReportsCompanion(content: Value(json)),
      );
      return id;
    }
    final newId = const Uuid().v4();
    await db
        .into(db.patientReports)
        .insert(
          PatientReportsCompanion.insert(
            id: newId,
            clinicId: clinicId,
            patientId: patientId,
            doctorId: doctorId,
            day: day,
            title: title,
            content: json,
            createdAt: Value(DateTime.now().toUtc().toIso8601String()),
          ),
        );
    return newId;
  }

  Future<void> deleteReport(String id) =>
      (db.delete(db.patientReports)..where((t) => t.id.equals(id))).go();
}
