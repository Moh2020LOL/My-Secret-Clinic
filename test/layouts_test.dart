import 'package:flutter_test/flutter_test.dart';
import 'package:iyadati/domain/layouts.dart';

void main() {
  test('مفاتيح النماذج الجاهزة فريدة', () {
    final keys = {for (final l in builtInLayouts) l.key};
    expect(keys.length, builtInLayouts.length);
  });

  test('التعديل والحذف والإضافة', () {
    final all = mergeLayouts(const [
      SavedLayout('dental.exam', 'طب الأسنان', 'كشفي', 'أ\n\n ب ', true),
      SavedLayout('heart.exam', 'أمراض القلب', 'x', 'y', false),
      SavedLayout('mine', 'تغذية', 'متابعة', 'الوزن', true),
    ]);
    final dental = all.firstWhere((l) => l.key == 'dental.exam');
    expect(dental.title, 'كشفي');
    expect(dental.fields, ['أ', 'ب']);
    expect(all.where((l) => l.key == 'heart.exam'), isEmpty);
    expect(specialtiesOf(all).contains('تغذية'), isTrue);
  });

  test('نص المشاركة يتجاهل الحقول الفارغة', () {
    final text = reportText(
      clinic: 'ع',
      doctor: 'د',
      patient: 'م',
      day: '2027-01-01',
      title: 'كشف',
      content: const [('الشكوى', 'ألم'), ('الأشعة', '  ')],
    );
    expect(text.contains('ألم'), isTrue);
    expect(text.contains('الأشعة'), isFalse);
  });
}
