import '../../domain/packs.dart';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/costing.dart';
import '../local/database.dart';

class Debt {
  const Debt(this.patientId, this.name, this.phone, this.due);
  final String patientId, name, phone;
  final double due;
}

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

  Stream<List<Payment>> watchPayments(String patientId) =>
      (db.select(db.payments)
            ..where((t) => t.patientId.equals(patientId))
            ..orderBy([(t) => OrderingTerm.desc(t.day)]))
          .watch();

  Future<void> addPayment(
    String clinicId,
    String patientId,
    String day,
    double amount,
    String note,
  ) => db
      .into(db.payments)
      .insert(
        PaymentsCompanion(
          id: Value(const Uuid().v4()),
          clinicId: Value(clinicId),
          patientId: Value(patientId),
          day: Value(day),
          amount: Value(amount),
          note: Value(note),
          createdAt: Value(DateTime.now().toUtc().toIso8601String()),
        ),
      );

  Future<void> deletePayment(String id) =>
      (db.delete(db.payments)..where((t) => t.id.equals(id))).go();

  Stream<List<Debt>> watchDebts() => db
      .customSelect(
        'SELECT p.id, p.full_name, p.phone, t.total - COALESCE(y.total, 0) AS due '
        'FROM patients p '
        'JOIN (SELECT patient_id, SUM(price) AS total FROM treatments GROUP BY patient_id) t '
        'ON t.patient_id = p.id '
        'LEFT JOIN (SELECT patient_id, SUM(amount) AS total FROM payments GROUP BY patient_id) y '
        'ON y.patient_id = p.id '
        'WHERE t.total - COALESCE(y.total, 0) > 0.005 ORDER BY due DESC',
        readsFrom: {db.patients, db.treatments, db.payments},
      )
      .watch()
      .map(
        (rows) => [
          for (final r in rows)
            Debt(
              r.read<String>('id'),
              r.read<String>('full_name'),
              r.read<String>('phone'),
              r.read<double>('due'),
            ),
        ],
      );

  /// الكمية المتبقية للمواد المتتبعة فقط.
  Stream<Map<String, double>> watchStock() => db
      .customSelect(
        'SELECT 1',
        readsFrom: {db.materials, db.stockEntries, db.treatments},
      )
      .watch()
      .asyncMap((_) async {
        final entries = <String, List<(DateTime, bool, double)>>{};
        for (final e in await db.select(db.stockEntries).get()) {
          entries.putIfAbsent(e.materialId, () => []).add((
            e.createdAt == null ? DateTime.now() : DateTime.parse(e.createdAt!),
            e.kind == 'count',
            e.qty,
          ));
        }
        if (entries.isEmpty) return <String, double>{};
        final usage = <String, List<(DateTime, double)>>{};
        for (final t in await db.select(db.treatments).get()) {
          if (t.createdAt == null) continue;
          final at = DateTime.parse(t.createdAt!);
          for (final l in decodeLines(t.items)) {
            if (!l.isDevice)
              usage.putIfAbsent(l.refId, () => []).add((at, l.qty));
          }
        }
        return {
          for (final e in entries.entries)
            e.key: stockLevel(e.value, usage[e.key] ?? const [])!,
        };
      });

  Future<void> addStock(
    String clinicId,
    String materialId,
    bool isCount,
    double qty,
  ) => db
      .into(db.stockEntries)
      .insert(
        StockEntriesCompanion(
          id: Value(const Uuid().v4()),
          clinicId: Value(clinicId),
          materialId: Value(materialId),
          kind: Value(isCount ? 'count' : 'add'),
          qty: Value(qty),
          createdAt: Value(DateTime.now().toUtc().toIso8601String()),
        ),
      );

  Future<void> saveMaterial(
    String clinicId, {
    String? id,
    required String name,
    required String unit,
    required double packagePrice,
    required double packageQty,
    double lowStock = 0,
    bool active = true,
  }) async {
    final row = MaterialsCompanion(
      id: Value(id ?? const Uuid().v4()),
      clinicId: Value(clinicId),
      name: Value(name),
      unit: Value(unit),
      packagePrice: Value(packagePrice),
      packageQty: Value(packageQty),
      lowStock: Value(lowStock),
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
    final payments =
        await (db.select(db.payments)..where(
              (t) =>
                  t.day.isBiggerOrEqualValue(from) &
                  t.day.isSmallerOrEqualValue(to),
            ))
            .get();
    return Report(treatments, [
      for (final e in expenses)
        ExpenseRow(e.day, e.category, e.amount, e.note ?? ''),
    ], collected: payments.fold(0.0, (s, p) => s + p.amount));
  }

  /// يضيف علاجات الاختصاص وموادها بأسعار صفر. الموجود بنفس الاسم لا يتكرر،
  /// وما أخفاه المستخدم لا يعود. يعيد عدد العلاجات المضافة.
  Future<int> addPack(String clinicId, String specialty) =>
      db.transaction(() async {
        final pack = specialtyPacks[specialty];
        if (pack == null) return 0;
        final materials = {
          for (final m in await db.select(db.materials).get()) m.name: m,
        };
        final have = {
          for (final p in await db.select(db.procedures).get()) p.name,
        };
        var added = 0;
        for (final MapEntry(key: name, value: used) in pack.entries) {
          if (have.contains(name)) continue;
          final lines = <CostLine>[];
          for (final MapEntry(key: material, value: qty) in used.entries) {
            var row = materials[material];
            if (row == null) {
              final (unit, packageQty) = packMaterials[material]!;
              final id = const Uuid().v4();
              await saveMaterialRow(clinicId, id, material, unit, packageQty);
              row = materials[material] = await (db.select(
                db.materials,
              )..where((t) => t.id.equals(id))).getSingle();
            }
            lines.add(
              CostLine(
                refId: row.id,
                isDevice: false,
                name: material,
                qty: qty,
                unitCost: materialUnitCost(row.packagePrice, row.packageQty),
              ),
            );
          }
          await saveProcedure(
            clinicId,
            name: name,
            price: 0,
            otherCost: 0,
            lines: lines,
          );
          added++;
        }
        return added;
      });

  Future<void> saveMaterialRow(
    String clinicId,
    String id,
    String name,
    String unit,
    double packageQty,
  ) => db
      .into(db.materials)
      .insert(
        MaterialsCompanion(
          id: Value(id),
          clinicId: Value(clinicId),
          name: Value(name),
          unit: Value(unit),
          packagePrice: const Value(0),
          packageQty: Value(packageQty),
          lowStock: const Value(0),
          active: const Value(1),
        ),
      );

  /// أسعار العلاجات وعبوات المواد، بالعملة الأساسية.
  Future<void> setPrices({
    required Map<String, double> procedures,
    required Map<String, double> materials,
  }) => db.transaction(() async {
    for (final e in procedures.entries) {
      await (db.update(db.procedures)..where((t) => t.id.equals(e.key))).write(
        ProceduresCompanion(price: Value(e.value)),
      );
    }
    for (final e in materials.entries) {
      await (db.update(db.materials)..where((t) => t.id.equals(e.key))).write(
        MaterialsCompanion(packagePrice: Value(e.value)),
      );
    }
  });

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
              lowStock: const Value(0),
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
