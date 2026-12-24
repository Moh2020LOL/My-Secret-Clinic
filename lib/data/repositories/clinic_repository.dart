import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/scheduling.dart';
import '../local/database.dart';

/// معرّف ثابت: جهازان أوفلاين يعدلان نفس اليوم ينتجان نفس الصف.
String stableId(String a, Object b) =>
    const Uuid().v5(Namespace.url.value, 'iyadati:$a:$b');

class ClinicRepository {
  ClinicRepository(this.db);
  final AppDatabase db;

  Stream<Clinic?> watchClinic() => db.select(db.clinics).watchSingleOrNull();

  Stream<StaffMember?> watchMe(String userId) => (db.select(
    db.staff,
  )..where((t) => t.userId.equals(userId))).watchSingleOrNull();

  Stream<List<StaffMember>> watchDoctors() =>
      (db.select(db.staff)..where((t) => t.isDoctor.equals(1))).watch();

  /// أول تشغيل في النمط المحلي.
  Future<void> createLocalClinic(
    String clinicName,
    String fullName,
    String userId,
  ) => db.transaction(() async {
    final clinicId = const Uuid().v4();
    await db
        .into(db.clinics)
        .insert(
          ClinicsCompanion(
            id: Value(clinicId),
            name: Value(clinicName),
            countryCode: const Value('970'),
            sessionMin: const Value(20),
            bufferMin: const Value(0),
            botMode: const Value('off'),
            currency: const Value(r'$'),
            kwhPrice: const Value(0),
            reminders: const Value(0),
          ),
        );
    await addLocalStaff(clinicId, fullName, userId, role: 'admin');
  });

  Future<void> addLocalStaff(
    String clinicId,
    String fullName,
    String userId, {
    String role = 'doctor',
  }) => db
      .into(db.staff)
      .insert(
        StaffCompanion(
          id: Value(const Uuid().v4()),
          clinicId: Value(clinicId),
          userId: Value(userId),
          fullName: Value(fullName),
          role: Value(role),
          isDoctor: const Value(1),
        ),
      );

  Future<void> updateClinic(String id, ClinicsCompanion changes) =>
      (db.update(db.clinics)..where((t) => t.id.equals(id))).write(changes);

  Stream<List<WorkingHour>> watchHours(String doctorId) => (db.select(
    db.workingHours,
  )..where((t) => t.doctorId.equals(doctorId))).watch();

  Stream<List<DayOverride>> watchOverrides(String doctorId) =>
      (db.select(db.dayOverrides)
            ..where((t) => t.doctorId.equals(doctorId))
            ..orderBy([(t) => OrderingTerm(expression: t.day)]))
          .watch();

  Future<DaySchedule> scheduleFor(
    String doctorId,
    DateTime date,
    String day,
  ) async {
    final o = await (db.select(
      db.dayOverrides,
    )..where((t) => t.doctorId.equals(doctorId) & t.day.equals(day))).get();
    final w =
        await (db.select(db.workingHours)..where(
              (t) =>
                  t.doctorId.equals(doctorId) & t.weekday.equals(date.weekday),
            ))
            .get();
    return effectiveSchedule(
      weekly: w.isEmpty
          ? null
          : toSchedule(w.first.isOff, w.first.startMin, w.first.endMin),
      override: o.isEmpty
          ? null
          : toSchedule(o.first.isOff, o.first.startMin, o.first.endMin),
    );
  }

  static DaySchedule toSchedule(int isOff, int start, int end) =>
      DaySchedule(isOff: isOff == 1, start: start, end: end);

  Future<void> saveWorkingHour(
    String clinicId,
    String doctorId,
    int weekday,
    DaySchedule s,
  ) async {
    final id = stableId(doctorId, weekday);
    final row = WorkingHoursCompanion(
      id: Value(id),
      clinicId: Value(clinicId),
      doctorId: Value(doctorId),
      weekday: Value(weekday),
      isOff: Value(s.isOff ? 1 : 0),
      startMin: Value(s.start),
      endMin: Value(s.end),
    );
    final exists = await (db.select(
      db.workingHours,
    )..where((t) => t.id.equals(id))).get();
    if (exists.isEmpty) {
      await db.into(db.workingHours).insert(row);
    } else {
      await (db.update(
        db.workingHours,
      )..where((t) => t.id.equals(id))).write(row);
    }
  }

  Future<void> saveOverride(
    String clinicId,
    String doctorId,
    String day,
    DaySchedule s,
  ) async {
    final id = stableId(doctorId, day);
    final row = DayOverridesCompanion(
      id: Value(id),
      clinicId: Value(clinicId),
      doctorId: Value(doctorId),
      day: Value(day),
      isOff: Value(s.isOff ? 1 : 0),
      startMin: Value(s.start),
      endMin: Value(s.end),
    );
    final exists = await (db.select(
      db.dayOverrides,
    )..where((t) => t.id.equals(id))).get();
    if (exists.isEmpty) {
      await db.into(db.dayOverrides).insert(row);
    } else {
      await (db.update(
        db.dayOverrides,
      )..where((t) => t.id.equals(id))).write(row);
    }
  }

  Future<void> deleteOverride(String id) =>
      (db.delete(db.dayOverrides)..where((t) => t.id.equals(id))).go();

  /// الحقول المعطلة فقط هي المهمة: الافتراضي أن كل الحقول مفعلة.
  Stream<Set<String>> watchDisabledFields(String doctorId) =>
      (db.select(db.fieldSettings)
            ..where((t) => t.doctorId.equals(doctorId) & t.enabled.equals(0)))
          .watch()
          .map((rows) => rows.map((r) => r.fieldKey).toSet());

  Future<void> setField(
    String clinicId,
    String doctorId,
    String key,
    bool enabled,
  ) async {
    final id = stableId(doctorId, key);
    final row = FieldSettingsCompanion(
      id: Value(id),
      clinicId: Value(clinicId),
      doctorId: Value(doctorId),
      fieldKey: Value(key),
      enabled: Value(enabled ? 1 : 0),
    );
    final exists = await (db.select(
      db.fieldSettings,
    )..where((t) => t.id.equals(id))).get();
    if (exists.isEmpty) {
      await db.into(db.fieldSettings).insert(row);
    } else {
      await (db.update(
        db.fieldSettings,
      )..where((t) => t.id.equals(id))).write(row);
    }
  }
}
