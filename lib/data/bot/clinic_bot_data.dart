import 'package:drift/drift.dart';

import '../../core/format.dart';
import '../../core/text_utils.dart';
import '../../domain/bot_engine.dart';
import '../../domain/enums.dart';
import '../../domain/scheduling.dart';
import '../app_services.dart';
import '../local/database.dart';
import '../repositories/patient_repository.dart';

/// يربط محادثة البوت بقاعدة البيانات المحلية.
class ClinicBotData implements BotData {
  ClinicBotData(this.app);
  final AppServices app;

  Future<Clinic> _clinic() async => (await app.clinic.watchClinic().first)!;

  @override
  Future<({String name, String? address, String? phone})> clinic() async {
    final c = await _clinic();
    return (name: c.name, address: c.address, phone: c.phone);
  }

  @override
  Future<List<(String, String)>> doctors() async => [
    for (final d in await app.clinic.watchDoctors().first) (d.id, d.fullName),
  ];

  Future<List<Patient>> _byPhone(String phone) => (app.db.select(
    app.db.patients,
  )..where((t) => t.phoneKey.equals(phoneKey(phone)))).get();

  @override
  Future<List<(String, String)>> patients(String phone) async => [
    for (final p in await _byPhone(phone)) (p.id, p.fullName),
  ];

  @override
  Future<List<String>> fields(String doctorId) async {
    final off = await app.clinic.watchDisabledFields(doctorId).first;
    return [
      for (final key in questions.keys)
        if (key != 'full_name' && !off.contains(key)) key,
    ];
  }

  @override
  Future<String> createPatient(String phone, Map<String, String> f) async =>
      app.patients.save(
        (await _clinic()).id,
        PatientInput(
          fullName: f['full_name']!,
          phone: '+${phone.replaceFirst('+', '')}',
          gender: (f['gender'] ?? '').isEmpty ? null : f['gender'],
          age: int.tryParse(f['age'] ?? ''),
          nationalId: f['national_id'],
          allergies: f['allergies'],
          chronicDiseases: f['chronic_diseases'],
          currentMedications: f['current_medications'],
          familyHistory: f['family_history'],
          insuranceCompany: f['insurance'],
        ),
      );

  @override
  Future<List<int>> slots(String doctorId, DateTime day) async {
    final now = DateTime.now();
    final today = dateOnly(now);
    if (day.isBefore(today) || day.isAfter(addDays(today, 30))) return [];
    final c = await _clinic();
    final free = availableSlots(
      day: await app.clinic.scheduleFor(doctorId, day, dayKey(day)),
      busy: await app.appointments.busyOn(doctorId, dayKey(day)),
      duration: c.sessionMin,
      buffer: c.bufferMin,
    );
    if (day != today) return free;
    final soonest = now.hour * 60 + now.minute + 15;
    return free.where((m) => m > soonest).toList();
  }

  @override
  Future<List<DateTime>> days(String doctorId) async {
    final days = <DateTime>[];
    for (var i = 0; i <= 30 && days.length < 7; i++) {
      final d = addDays(dateOnly(DateTime.now()), i);
      if ((await slots(doctorId, d)).isNotEmpty) days.add(d);
    }
    return days;
  }

  @override
  Future<String?> book(
    String phone,
    String doctorId,
    String patientId,
    DateTime day,
    int start,
    String complaint,
  ) async {
    if (!(await _byPhone(phone)).any((p) => p.id == patientId)) {
      return 'الملف غير مرتبط برقمك.';
    }
    if ((await upcoming(phone)).length >= maxUpcoming) {
      return 'لديك الحد الأقصى من المواعيد القادمة.';
    }
    if (!(await slots(doctorId, day)).contains(start)) {
      return 'هذا الوقت لم يعد متاحاً.';
    }
    final c = await _clinic();
    await app.appointments.create(
      clinicId: c.id,
      doctorId: doctorId,
      patientId: patientId,
      day: dayKey(day),
      start: start,
      duration: c.sessionMin,
      kind: AppointmentKind.normal,
      complaint: complaint,
      source: BookingSource.bot,
    );
    return null;
  }

  @override
  Future<List<(String, String)>> upcoming(String phone) async {
    final names = {for (final p in await _byPhone(phone)) p.id: p.fullName};
    final now = DateTime.now();
    final today = dayKey(now);
    final rows =
        await (app.db.select(app.db.appointments)
              ..where(
                (t) =>
                    t.patientId.isIn(names.keys) &
                    t.status.equals(AppointmentStatus.upcoming.db) &
                    t.day.isBiggerOrEqualValue(today),
              )
              ..orderBy([
                (t) => OrderingTerm(expression: t.day),
                (t) => OrderingTerm(expression: t.startMin),
              ]))
            .get();
    return [
      for (final a in rows)
        if (a.day != today || a.startMin >= now.hour * 60 + now.minute)
          (
            a.id,
            '${names[a.patientId]} — ${formatDay(parseDay(a.day))} ${formatMinutes(a.startMin)}',
          ),
    ];
  }

  @override
  Future<void> cancel(String appointmentId) =>
      app.appointments.setStatus(appointmentId, AppointmentStatus.cancelled);
}
