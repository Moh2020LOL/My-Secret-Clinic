import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/costing.dart';
import '../local/database.dart';

class FinanceRepository {
  FinanceRepository(this.db);
  final AppDatabase db;

  Stream<List<MaterialItem>> watchMaterials() => (db.select(
    db.materials,
  )..orderBy([(t) => OrderingTerm(expression: t.name)])).watch();
  Stream<List<Device>> watchDevices() => db.select(db.devices).watch();
  Stream<List<ProcedureLayout>> watchProcedures() =>
      (db.select(db.procedures)
            ..where((t) => t.active.equals(1))
            ..orderBy([(t) => OrderingTerm(expression: t.name)]))
          .watch();
  Stream<List<Treatment>> watchTreatments(String patientId) =>
      (db.select(db.treatments)
            ..where((t) => t.patientId.equals(patientId))
            ..orderBy([(t) => OrderingTerm.desc(t.day)]))
          .watch();
  Stream<List<Expense>> watchExpenses() => (db.select(
    db.expenses,
  )..orderBy([(t) => OrderingTerm.desc(t.day)])).watch();

  Future<void> saveMaterial(
    String clinicId, {
    String? id,
    required String name,
    required String unit,
    required double packagePrice,
    required double packageQty,
    bool active = true,
  }) async {
    final row = MaterialsCompanion(
      id: Value(id ?? const Uuid().v4()),
      clinicId: Value(clinicId),
      name: Value(name),
      unit: Value(unit),
      packagePrice: Value(packagePrice),
      packageQty: Value(packageQty),
      active: Value(active ? 1 : 0),
    );
    if (id == null) {
      await db.into(db.materials).insert(row);
    } else {
      await (db.update(db.materials)..where((t) => t.id.equals(id))).write(row);
    }
  }

  Future<void> saveDevice(
    String clinicId, {
    String? id,
    required String name,
    required double watts,
    bool active = true,
  }) async {
    final row = DevicesCompanion(
      id: Value(id ?? const Uuid().v4()),
      clinicId: Value(clinicId),
      name: Value(name),
      watts: Value(watts),
      active: Value(active ? 1 : 0),
    );
    if (id == null) {
      await db.into(db.devices).insert(row);
    } else {
      await (db.update(db.devices)..where((t) => t.id.equals(id))).write(row);
    }
  }

  Future<void> saveProcedure(
    String clinicId, {
    String? id,
    required String name,
    required double price,
    required double otherCost,
    required List<CostLine> lines,
    bool active = true,
  }) async {
    final row = ProceduresCompanion(
      id: Value(id ?? const Uuid().v4()),
      clinicId: Value(clinicId),
      name: Value(name),
      price: Value(price),
      otherCost: Value(otherCost),
      items: Value(encodeLines(lines)),
      active: Value(active ? 1 : 0),
    );
    if (id == null) {
      await db.into(db.procedures).insert(row);
    } else {
      await (db.update(
        db.procedures,
      )..where((t) => t.id.equals(id))).write(row);
    }
  }

  /// يحدّث أسعار الوحدات في القالب حسب الأسعار الحالية للمواد والأجهزة.
  Future<List<CostLine>> currentLines(String items, double kwhPrice) async {
    final materials = {
      for (final m in await db.select(db.materials).get()) m.id: m,
    };
    final devices = {
      for (final d in await db.select(db.devices).get()) d.id: d,
    };
    return [
      for (final l in decodeLines(items))
        CostLine(
          refId: l.refId,
          isDevice: l.isDevice,
          name:
              (l.isDevice
                  ? devices[l.refId]?.name
                  : materials[l.refId]?.name) ??
              l.name,
          qty: l.qty,
          unitCost: l.isDevice
              ? (devices[l.refId] == null
                    ? l.unitCost
                    : deviceMinuteCost(devices[l.refId]!.watts, kwhPrice))
              : (materials[l.refId] == null
                    ? l.unitCost
                    : materialUnitCost(
                        materials[l.refId]!.packagePrice,
                        materials[l.refId]!.packageQty,
                      )),
        ),
    ];
  }

  Future<void> addTreatment({
    required String clinicId,
    required String patientId,
    required String doctorId,
    required String day,
    required String name,
    required bool special,
    required double price,
    required List<CostLine> lines,
    required double otherCost,
  }) {
    final cost = Cost(lines, otherCost);
    return db
        .into(db.treatments)
        .insert(
          TreatmentsCompanion(
            id: Value(const Uuid().v4()),
            clinicId: Value(clinicId),
            patientId: Value(patientId),
            doctorId: Value(doctorId),
            day: Value(day),
            name: Value(name),
            mode: Value(special ? 'special' : 'routine'),
            price: Value(price),
            materialCost: Value(cost.material),
            powerCost: Value(cost.power),
            otherCost: Value(cost.other),
            items: Value(encodeLines(lines)),
            createdAt: Value(DateTime.now().toUtc().toIso8601String()),
          ),
        );
  }

  Future<void> deleteTreatment(String id) =>
      (db.delete(db.treatments)..where((t) => t.id.equals(id))).go();

  Future<void> addExpense(
    String clinicId,
    String day,
    String category,
    double amount,
    String note,
  ) => db
      .into(db.expenses)
      .insert(
        ExpensesCompanion(
          id: Value(const Uuid().v4()),
          clinicId: Value(clinicId),
          day: Value(day),
          category: Value(category),
          amount: Value(amount),
          note: Value(note),
        ),
      );

  Future<void> deleteExpense(String id) =>
      (db.delete(db.expenses)..where((t) => t.id.equals(id))).go();

  Future<Report> report(String from, String to) async {
    final query =
        db.select(db.treatments).join([
            leftOuterJoin(
              db.patients,
              db.patients.id.equalsExp(db.treatments.patientId),
            ),
            leftOuterJoin(
              db.staff,
              db.staff.id.equalsExp(db.treatments.doctorId),
            ),
          ])
          ..where(
            db.treatments.day.isBiggerOrEqualValue(from) &
                db.treatments.day.isSmallerOrEqualValue(to),
          )
          ..orderBy([OrderingTerm(expression: db.treatments.day)]);
    final treatments = [
      for (final r in await query.get())
        () {
          final t = r.readTable(db.treatments);
          return TreatmentRow(
            t.day,
            r.readTableOrNull(db.patients)?.fullName ?? '',
            r.readTableOrNull(db.staff)?.fullName ?? '',
            t.name,
            t.price,
            t.materialCost,
            t.powerCost,
            t.otherCost,
          );
        }(),
    ];
    final expenses =
        await (db.select(db.expenses)
              ..where(
                (t) =>
                    t.day.isBiggerOrEqualValue(from) &
                    t.day.isSmallerOrEqualValue(to),
              )
              ..orderBy([(t) => OrderingTerm(expression: t.day)]))
            .get();
    return Report(treatments, [
      for (final e in expenses)
        ExpenseRow(e.day, e.category, e.amount, e.note ?? ''),
    ]);
  }

  /// أمثلة قابلة للتعديل (أسعارها توضيحية).
  Future<void> addExamples(String clinicId, double kwhPrice) async {
    Future<CostLine> material(
      String name,
      String unit,
      double price,
      double qty,
      double used,
    ) async {
      final id = const Uuid().v4();
      await db
          .into(db.materials)
          .insert(
            MaterialsCompanion(
              id: Value(id),
              clinicId: Value(clinicId),
              name: Value(name),
              unit: Value(unit),
              packagePrice: Value(price),
              packageQty: Value(qty),
              active: const Value(1),
            ),
          );
      return CostLine(
        refId: id,
        isDevice: false,
        name: name,
        qty: used,
        unitCost: materialUnitCost(price, qty),
      );
    }

    final deviceId = const Uuid().v4();
    await db
        .into(db.devices)
        .insert(
          DevicesCompanion(
            id: Value(deviceId),
            clinicId: Value(clinicId),
            name: const Value('جهاز التعقيم (مثال)'),
            watts: const Value(1500),
            active: const Value(1),
          ),
        );
    final sterilizer = CostLine(
      refId: deviceId,
      isDevice: true,
      name: 'جهاز التعقيم (مثال)',
      qty: 10,
      unitCost: deviceMinuteCost(1500, kwhPrice),
    );

    await saveProcedure(
      clinicId,
      name: 'حشوة عصب (مثال)',
      price: 25,
      otherCost: 1,
      lines: [
        await material('جاتا بيركا (مثال)', 'piece', 15, 100, 6),
        await material('مادة حشو (مثال)', 'g', 50, 50, 0.5),
        sterilizer,
      ],
    );
    await saveProcedure(
      clinicId,
      name: 'غيار جرح (مثال)',
      price: 10,
      otherCost: 0.5,
      lines: [
        await material('شاش معقم (مثال)', 'piece', 8, 100, 4),
        await material('محلول ملحي (مثال)', 'ml', 3, 500, 20),
      ],
    );
  }
}
