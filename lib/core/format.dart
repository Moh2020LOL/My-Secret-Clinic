import 'i18n.dart';

const weekdayNames = <int, String>{
  1: 'الاثنين',
  2: 'الثلاثاء',
  3: 'الأربعاء',
  4: 'الخميس',
  5: 'الجمعة',
  6: 'السبت',
  7: 'الأحد',
};

/// ترتيب العرض: يبدأ الأسبوع بالسبت.
const weekOrder = [6, 7, 1, 2, 3, 4, 5];

String formatMinutes(int m) {
  final h = (m ~/ 60) % 24;
  final mm = (m % 60).toString().padLeft(2, '0');
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:$mm ${h < 12 ? 'ص' : 'م'}';
}

/// yyyy-MM-dd — الصيغة المخزنة في قاعدة البيانات.
String dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseDay(String key) => DateTime.parse(key);

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// إضافة أيام تقويمية (آمنة مع التوقيت الصيفي).
DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

DateTime startOfWeek(DateTime d) =>
    addDays(dateOnly(d), -((d.weekday - DateTime.saturday + 7) % 7));

String formatDay(DateTime d) =>
    '${weekdayNames[d.weekday]} ${d.day}/${d.month}/${d.year}';

/// للواجهة (مترجمة). الدوال أعلاه تبقى بالعربية لرسائل المرضى.
String uiTime(int m) {
  final h = (m ~/ 60) % 24;
  final mm = (m % 60).toString().padLeft(2, '0');
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:$mm ${(h < 12 ? 'ص' : 'م').tr}';
}

String uiDay(DateTime d) =>
    '${weekdayNames[d.weekday]!.tr} ${d.day}/${d.month}/${d.year}';
