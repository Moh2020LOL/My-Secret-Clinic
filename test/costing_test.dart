import 'package:flutter_test/flutter_test.dart';
import 'package:iyadati/domain/costing.dart';

void main() {
  test('تكلفة الوحدة من العبوة والجهاز', () {
    expect(materialUnitCost(15, 100), closeTo(0.15, 1e-9)); // علبة 100 حبة
    expect(
      materialUnitCost(50, 50) * 0.5,
      closeTo(0.5, 1e-9),
    ); // 50 غرام، نصف غرام
    expect(deviceMinuteCost(1500, 0.2) * 30, closeTo(0.15, 1e-9));
  });

  test('الأرباح لا تطرح الكهرباء أو المواد مرتين', () {
    const t = TreatmentRow('2027-01-01', 'م', 'د', 'حشوة', 25, 2, 1, 1);
    expect(Report(const [t], const []).net, closeTo(21, 1e-9));
    final billed = Report(
      const [t],
      const [
        ExpenseRow('2027-01-02', 'electricity', 5, ''),
        ExpenseRow('2027-01-03', 'purchase', 100, ''),
      ],
    );
    expect(billed.net, closeTo(17, 1e-9));
  });

  test('CSV يحيّد المعادلات', () {
    const t = TreatmentRow('2027-01-01', '=1+1', 'د', 'حشوة', 25, 0, 0, 0);
    expect(Report(const [t], const []).toCsv(), contains("\"'=1+1\""));
  });

  test('حفظ واسترجاع سطور التكلفة', () {
    const l = CostLine(
      refId: 'a',
      isDevice: false,
      name: 'x',
      qty: 2,
      unitCost: 3,
    );
    expect(Cost(decodeLines(encodeLines(const [l])), 1).total, 7);
  });

  test('المخزون يبدأ من أول جرد ويتأثر بالشراء والاستهلاك', () {
    DateTime d(int i) => DateTime.utc(2027, 1, i);
    expect(stockLevel(const [], [(d(1), 5)]), null);
    expect(
      stockLevel(
        [(d(2), true, 50), (d(4), false, 100)],
        [(d(1), 5), (d(3), 0.5), (d(5), 1)],
      ),
      closeTo(148.5, 1e-9),
    );
  });
}
