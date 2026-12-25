import 'package:drift/drift.dart';
import 'package:drift_sqlite_async/drift_sqlite_async.dart';
import 'package:powersync/powersync.dart' show PowerSyncDatabase;

part 'database.g.dart';

/// PowerSync ينشئ الجداول كـ Views؛ Drift هنا للاستعلامات ذات الأنواع فقط.
/// ملاحظة: الـ Views لا تدعم UPSERT — استعمل insert أو update.
mixin IdTable on Table {
  TextColumn get id => text()();
  @override
  Set<Column> get primaryKey => {id};
}

mixin ClinicTable on Table {
  TextColumn get clinicId => text()();
}

@DataClassName('Clinic')
class Clinics extends Table with IdTable {
  TextColumn get name => text()();
  TextColumn get address => text().nullable()();
  TextColumn get phone => text().nullable()();
  TextColumn get countryCode => text()();
  IntColumn get sessionMin => integer()();
  IntColumn get bufferMin => integer()();
  TextColumn get botMode => text()();
  TextColumn get currency => text()();
  RealColumn get kwhPrice => real()();
  IntColumn get reminders => integer()();
  TextColumn get rates => text().nullable()();
}

@DataClassName('StaffMember')
class Staff extends Table with IdTable, ClinicTable {
  @override
  String get tableName => 'staff';
  TextColumn get userId => text()();
  TextColumn get fullName => text()();
  TextColumn get role => text()();
  IntColumn get isDoctor => integer()();
}

@DataClassName('WorkingHour')
class WorkingHours extends Table with IdTable, ClinicTable {
  TextColumn get doctorId => text()();
  IntColumn get weekday => integer()();
  IntColumn get isOff => integer()();
  IntColumn get startMin => integer()();
  IntColumn get endMin => integer()();
}

@DataClassName('DayOverride')
class DayOverrides extends Table with IdTable, ClinicTable {
  TextColumn get doctorId => text()();
  TextColumn get day => text()();
  IntColumn get isOff => integer()();
  IntColumn get startMin => integer()();
  IntColumn get endMin => integer()();
}

@DataClassName('Patient')
class Patients extends Table with IdTable, ClinicTable {
  TextColumn get fullName => text()();
  TextColumn get phone => text()();
  TextColumn get phoneKey => text()();
  TextColumn get gender => text().nullable()();
  TextColumn get nationalId => text().nullable()();
  IntColumn get birthYear => integer().nullable()();
  TextColumn get allergies => text().nullable()();
  TextColumn get chronicDiseases => text().nullable()();
  TextColumn get currentMedications => text().nullable()();
  TextColumn get familyHistory => text().nullable()();
  TextColumn get insuranceCompany => text().nullable()();
  TextColumn get createdAt => text().nullable()();
}

@DataClassName('FieldSetting')
class FieldSettings extends Table with IdTable, ClinicTable {
  TextColumn get doctorId => text()();
  TextColumn get fieldKey => text()();
  IntColumn get enabled => integer()();
}

@DataClassName('Appointment')
class Appointments extends Table with IdTable, ClinicTable {
  TextColumn get doctorId => text()();
  TextColumn get patientId => text()();
  TextColumn get day => text()();
  IntColumn get startMin => integer()();
  IntColumn get durationMin => integer()();
  TextColumn get kind => text()();
  TextColumn get status => text()();
  TextColumn get source => text()();
  TextColumn get chiefComplaint => text().nullable()();
  IntColumn get needsReview => integer()();
  TextColumn get createdAt => text().nullable()();
}

@DataClassName('PatientFile')
class PatientFiles extends Table with IdTable, ClinicTable {
  TextColumn get patientId => text()();
  TextColumn get category => text()();
  TextColumn get storagePath => text()();
  IntColumn get sizeBytes => integer()();
  TextColumn get createdAt => text().nullable()();
}

@DataClassName('MaterialItem')
class Materials extends Table with IdTable, ClinicTable {
  TextColumn get name => text()();
  TextColumn get unit => text()();
  RealColumn get packagePrice => real()();
  RealColumn get packageQty => real()();
  RealColumn get lowStock => real()();
  IntColumn get active => integer()();
}

@DataClassName('Device')
class Devices extends Table with IdTable, ClinicTable {
  TextColumn get name => text()();
  RealColumn get watts => real()();
  IntColumn get active => integer()();
}

@DataClassName('ProcedureLayout')
class Procedures extends Table with IdTable, ClinicTable {
  TextColumn get name => text()();
  RealColumn get price => real()();
  RealColumn get otherCost => real()();
  TextColumn get items => text()();
  IntColumn get active => integer()();
}

@DataClassName('Treatment')
class Treatments extends Table with IdTable, ClinicTable {
  TextColumn get patientId => text()();
  TextColumn get doctorId => text()();
  TextColumn get day => text()();
  TextColumn get name => text()();
  TextColumn get mode => text()();
  RealColumn get price => real()();
  RealColumn get materialCost => real()();
  RealColumn get powerCost => real()();
  RealColumn get otherCost => real()();
  TextColumn get items => text()();
  TextColumn get createdAt => text().nullable()();
}

@DataClassName('Expense')
class Expenses extends Table with IdTable, ClinicTable {
  TextColumn get day => text()();
  TextColumn get category => text()();
  RealColumn get amount => real()();
  TextColumn get note => text().nullable()();
}

@DataClassName('Payment')
class Payments extends Table with IdTable, ClinicTable {
  TextColumn get patientId => text()();
  TextColumn get day => text()();
  RealColumn get amount => real()();
  TextColumn get note => text().nullable()();
  TextColumn get createdAt => text().nullable()();
}

@DataClassName('StockEntry')
class StockEntries extends Table with IdTable, ClinicTable {
  TextColumn get materialId => text()();
  TextColumn get kind => text()();
  RealColumn get qty => real()();
  TextColumn get createdAt => text().nullable()();
}

@DataClassName('LayoutRow')
class ReportLayouts extends Table with IdTable, ClinicTable {
  TextColumn get doctorId => text().nullable()();
  TextColumn get kind => text()();
  TextColumn get layoutKey => text()();
  TextColumn get specialty => text()();
  TextColumn get title => text()();
  TextColumn get fields => text()();
  IntColumn get active => integer()();
}

@DataClassName('PatientReport')
class PatientReports extends Table with IdTable, ClinicTable {
  TextColumn get patientId => text()();
  TextColumn get doctorId => text()();
  TextColumn get day => text()();
  TextColumn get title => text()();
  TextColumn get content => text()();
  TextColumn get createdAt => text().nullable()();
}

@DriftDatabase(
  tables: [
    Clinics,
    Staff,
    WorkingHours,
    DayOverrides,
    Patients,
    FieldSettings,
    Appointments,
    PatientFiles,
    Materials,
    Devices,
    Procedures,
    Treatments,
    Expenses,
    Payments,
    StockEntries,
    ReportLayouts,
    PatientReports,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(PowerSyncDatabase db) : super(SqliteAsyncDriftConnection(db));

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {},
    onUpgrade: (m, from, to) async {},
  );
}
