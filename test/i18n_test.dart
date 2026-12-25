import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:iyadati/core/i18n.dart';

void main() {
  tearDown(() => I18n.code = 'ar');

  test('العربية هي الافتراضية، والإنجليزية من الملف', () {
    I18n.load(File('assets/i18n/strings.csv').readAsStringSync());
    expect('حفظ'.tr, 'حفظ');
    I18n.code = 'en';
    expect('حفظ'.tr, 'Save');
    expect('{0} دقيقة'.trp([30]), '30 minutes');
    expect(I18n.isRtl, false);
    expect('نص غير مترجم'.tr, 'نص غير مترجم');
  });

  test('كل ترجمة تحافظ على نفس المتغيرات', () {
    final rows = I18n.parseCsv(
      File('assets/i18n/strings.csv').readAsStringSync(),
    );
    final slot = RegExp(r'\{\d+\}');
    List<String> slots(String s) =>
        slot.allMatches(s).map((m) => m[0]!).toList()..sort();
    for (final r in rows.skip(1).where((r) => !r[0].startsWith('@'))) {
      for (final cell in r.skip(1).where((c) => c.isNotEmpty)) {
        expect(slots(cell), slots(r[0]), reason: r[0]);
      }
    }
  });
}
