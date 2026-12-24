import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/enums.dart';
import '../../domain/scheduling.dart';
import '../local/database.dart';

class AppointmentView {
  AppointmentView(this.appointment, this.patient);
  final Appointment appointment;
  final Patient patient;
}

class AppointmentRepository {
  AppointmentRepository(this.db);
  final AppDatabase db;

  Stream<List<AppointmentView>> watchRange(
    String from,
    String to, {
    String? doctorId,
  }) {
    final query =
        db.select(db.appointments).join([
            innerJoin(
              db.patients,
              db.patients.id.equalsExp(db.appointments.patientId),
            ),
          ])
          ..where(
            db.appointments.day.isBiggerOrEqualValue(from) &
                db.appointments.day.isSmallerOrEqualValue(to),
          )
          ..orderBy([
            OrderingTerm(expression: db.appointments.day),
            OrderingTerm(expression: db.appointments.startMin),
          ]);
    if (doctorId != null) {
      query.where(db.appointments.doctorId.equals(doctorId));
    }
    return query.watch().map(
      (rows) => [
        for (final r in rows)
          AppointmentView(
            r.readTable(db.appointments),
            r.readTable(db.patients),
          ),
      ],
    );
  }

  Future<List<Busy>> busyOn(String doctorId, String day) async {
    final rows =
        await (db.select(db.appointments)..where(
              (t) =>
                  t.doctorId.equals(doctorId) &
                  t.day.equals(day) &
                  t.status.equals(AppointmentStatus.cancelled.db).not(),
            ))
            .get();
    return [for (final a in rows) Busy(a.startMin, a.durationMin, id: a.id)];
  }

  Future<void> create({
    required String clinicId,
    required String doctorId,
    required String patientId,
    required String day,
    required int start,
    required int duration,
    required AppointmentKind kind,
    String? complaint,
    BookingSource source = BookingSource.manual,
  }) => db
      .into(db.appointments)
      .insert(
        AppointmentsCompanion(
          id: Value(const Uuid().v4()),
          clinicId: Value(clinicId),
          doctorId: Value(doctorId),
          patientId: Value(patientId),
          day: Value(day),
          startMin: Value(start),
          durationMin: Value(duration),
          kind: Value(kind.db),
          status: Value(AppointmentStatus.upcoming.db),
          source: Value(source.db),
          chiefComplaint: Value(complaint),
          needsReview: const Value(0),
          createdAt: Value(DateTime.now().toUtc().toIso8601String()),
        ),
      );

  Future<void> _write(String id, AppointmentsCompanion c) =>
      (db.update(db.appointments)..where((t) => t.id.equals(id))).write(c);

  Future<void> setStatus(String id, AppointmentStatus s) =>
      _write(id, AppointmentsCompanion(status: Value(s.db)));

  Future<void> reschedule(
    String id,
    String day,
    int start,
    int duration,
    AppointmentKind kind,
  ) => _write(
    id,
    AppointmentsCompanion(
      day: Value(day),
      startMin: Value(start),
      durationMin: Value(duration),
      kind: Value(kind.db),
      needsReview: const Value(0),
    ),
  );

  /// قبول التضارب بعد المراجعة.
  Future<void> acceptAsException(String id) => _write(
    id,
    AppointmentsCompanion(
      kind: Value(AppointmentKind.exception.db),
      needsReview: const Value(0),
    ),
  );
}
