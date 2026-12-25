import 'package:flutter_test/flutter_test.dart';
import 'package:iyadati/domain/currency.dart';
import 'package:iyadati/domain/layouts.dart';
import 'package:iyadati/domain/packs.dart';

void main() {
  test('لكل اختصاص حزمة، وكل مادة فيها معرّفة', () {
    for (final layout in builtInLayouts) {
      expect(specialtyPacks.containsKey(layout.specialty), isTrue);
    }
    for (final pack in specialtyPacks.values) {
      for (final used in pack.values) {
        for (final name in used.keys) {
          expect(packMaterials.containsKey(name), isTrue, reason: name);
        }
      }
    }
  });

  test('تحويل العملات', () {
    final rates = decodeRates(encodeRates({'USD': 3.5, 'JOD': 5}));
    expect(convert(100, from: rates['USD']!) == 350, isTrue);
    expect(convert(350, to: rates['USD']!) == 100, isTrue);
    expect(decodeRates('خطأ'), isEmpty);
  });
}
