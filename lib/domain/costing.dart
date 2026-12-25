/// حسابات التكلفة والأرباح (Dart بحت، قابل للاختبار).
import '../core/i18n.dart';

import 'dart:convert';

const unitLabels = <String, String>{
  'piece': 'حبة',
  'g': 'غرام',
  'ml': 'مل',
  'cm': 'سم',
};

/// أحجام العبوات تُحوَّل إلى مل.
const volumeFactors = <String, double>{
  'مل': 1,
  'سنتيلتر': 10,
  'ديسيلتر': 100,
  'لتر': 1000,
};

const expenseLabels = <String, String>{
  'rent': 'إيجار',
  'electricity': 'فاتورة كهرباء',
  'salaries': 'رواتب',
  'maintenance': 'صيانة',
  'purchase': 'شراء مواد (للعلم، لا تُطرح)',
  'other': 'أخرى',
};

/// سطر تكلفة محفوظ كلقطة: الاسم والكمية وسعر الوحدة وقت التنفيذ.
class CostLine {
  const CostLine({
    required this.refId,
    required this.isDevice,
    required this.name,
    required this.qty,
    required this.unitCost,
  });
  final String refId;
  final bool isDevice; // الكمية عندها بالدقائق
  final String name;
  final double qty;
  final double unitCost;
  double get total => qty * unitCost;

  CostLine withQty(double q) => CostLine(
    refId: refId,
    isDevice: isDevice,
    name: name,
    qty: q,
    unitCost: unitCost,
  );

  Map<String, dynamic> toJson() => {
    'ref': refId,
    'device': isDevice,
    'name': name,
    'qty': qty,
    'unit': unitCost,
  };

  static CostLine fromJson(Map<String, dynamic> j) => CostLine(
    refId: j['ref'] as String,
    isDevice: j['device'] as bool,
    name: j['name'] as String,
    qty: (j['qty'] as num).toDouble(),
    unitCost: (j['unit'] as num).toDouble(),
  );
}

String encodeLines(List<CostLine> lines) =>
    jsonEncode([for (final l in lines) l.toJson()]);

List<CostLine> decodeLines(String json) => [
  for (final j in jsonDecode(json) as List)
    CostLine.fromJson(j as Map<String, dynamic>),
];

double materialUnitCost(double packagePrice, double packageQty) =>
    packageQty <= 0 ? 0 : packagePrice / packageQty;

/// تكلفة دقيقة تشغيل جهاز.
double deviceMinuteCost(double watts, double kwhPrice) =>
    watts / 1000 / 60 * kwhPrice;

class Cost {
  Cost(List<CostLine> lines, this.other)
    : material = lines
          .where((l) => !l.isDevice)
          .fold(0.0, (s, l) => s + l.total),
      power = lines.where((l) => l.isDevice).fold(0.0, (s, l) => s + l.total);
  final double material;
  final double power;
  final double other;
  double get total => material + power + other;
}

class TreatmentRow {
  const TreatmentRow(
    this.day,
    this.patient,
    this.doctor,
    this.name,
    this.price,
    this.material,
    this.power,
    this.other,
  );
  final String day, patient, doctor, name;
  final double price, material, power, other;
  double get cost => material + power + other;
  double get profit => price - cost;
}

class ExpenseRow {
  const ExpenseRow(this.day, this.category, this.amount, this.note);
  final String day, category, note;
  final double amount;
}

class ProcedureTotal {
  int count = 0;
  double revenue = 0, cost = 0;
  double get profit => revenue - cost;
}

/// المخزون = الجرد والمشتريات ناقص استهلاك العلاجات بعد بدء التتبع.
/// null يعني أن المادة غير متتبعة.
double? stockLevel(
  List<(DateTime, bool isCount, double qty)> entries,
  List<(DateTime, double qty)> usage,
) {
  if (entries.isEmpty) return null;
  final events = [...entries, for (final (at, q) in usage) (at, false, -q)]
    ..sort((a, b) => a.$1.compareTo(b.$1));
  final start = entries
      .map((e) => e.$1)
      .reduce((a, b) => a.isBefore(b) ? a : b);
  var level = 0.0;
  for (final (at, isCount, q) in events) {
    if (at.isBefore(start)) continue;
    level = isCount ? q : level + q;
  }
  return level;
}

class Report {
  Report(this.treatments, this.expenses, {this.collected = 0}) {
    for (final t in treatments) {
      revenue += t.price;
      material += t.material;
      power += t.power;
      other += t.other;
      final p = byProcedure.putIfAbsent(t.name, ProcedureTotal.new);
      p.count++;
      p.revenue += t.price;
      p.cost += t.cost;
    }
    for (final e in expenses) {
      byCategory[e.category] = (byCategory[e.category] ?? 0) + e.amount;
    }
  }
  final List<TreatmentRow> treatments;
  final List<ExpenseRow> expenses;
  final double collected; // المقبوض فعلاً في الفترة
  double revenue = 0, material = 0, power = 0, other = 0;
  final byProcedure = <String, ProcedureTotal>{};
  final byCategory = <String, double>{};

  /// إن سُجلت فاتورة كهرباء فلا نطرح التقدير مرة ثانية.
  double get powerDeducted => (byCategory['electricity'] ?? 0) > 0 ? 0 : power;

  /// مشتريات المواد لا تُطرح: تكلفة المستهلك منها محسوبة في العلاجات.
  double get generalExpenses => byCategory.entries
      .where((e) => e.key != 'purchase')
      .fold(0.0, (s, e) => s + e.value);

  double get net =>
      revenue - material - other - powerDeducted - generalExpenses;

  List<(String, double)> summary() => [
    ('الإيرادات'.tr, revenue),
    ('المقبوض فعلاً'.tr, collected),
    ('تكلفة المواد'.tr, material),
    ('تكاليف الجلسات الأخرى'.tr, other),
    ('كهرباء الأجهزة (تقدير)'.tr, power),
    ('كهرباء مطروحة من التقدير'.tr, powerDeducted),
    ('المصاريف العامة'.tr, generalExpenses),
    (net >= 0 ? 'صافي الربح'.tr : 'صافي الخسارة'.tr, net),
  ];

  /// CSV مع BOM ليقرأ Excel العربية.
  String toCsv() {
    // النصوص قد تأتي من البوت: نمنع تنفيذها كمعادلات في Excel.
    String text(String v) {
      final safe = v.startsWith(RegExp(r'[=+\-@\t\r]')) ? "'$v" : v;
      return '"${safe.replaceAll('"', '""')}"';
    }

    String n(double v) => v.toStringAsFixed(2);
    final out = StringBuffer('\uFEFF');
    void row(List<String> cells) => out.write('${cells.join(',')}\r\n');
    row([text('البند'.tr), text('المبلغ'.tr)]);
    for (final (label, value) in summary()) {
      row([text(label), n(value)]);
    }
    row([]);
    row(
      [
        'التاريخ'.tr,
        'المريض'.tr,
        'الطبيب'.tr,
        'العلاج'.tr,
        'السعر'.tr,
        'التكلفة'.tr,
        'الربح'.tr,
      ].map(text).toList(),
    );
    for (final t in treatments) {
      row([
        t.day,
        text(t.patient),
        text(t.doctor),
        text(t.name),
        n(t.price),
        n(t.cost),
        n(t.profit),
      ]);
    }
    row([]);
    row(
      ['التاريخ'.tr, 'المصروف'.tr, 'المبلغ'.tr, 'ملاحظة'.tr].map(text).toList(),
    );
    for (final e in expenses) {
      row([
        e.day,
        text(expenseLabels[e.category]?.tr ?? e.category),
        n(e.amount),
        text(e.note),
      ]);
    }
    return out.toString();
  }
}
