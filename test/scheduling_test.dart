import 'package:flutter_test/flutter_test.dart';
import 'package:iyadati/core/format.dart';
import 'package:iyadati/core/text_utils.dart';
import 'package:iyadati/domain/scheduling.dart';

void main() {
  const day = DaySchedule(isOff: false, start: 540, end: 660);

  test('الأوقات المتاحة تخصم الاستراحة', () {
    expect(availableSlots(day: day, busy: const [], duration: 20, buffer: 10), [
      540,
      570,
      600,
      630,
    ]);
    expect(
      availableSlots(
        day: day,
        busy: const [Busy(570, 30)],
        duration: 20,
        buffer: 10,
      ),
      [540, 610, 640],
    );
  });

  test('كشف التضارب والاستراحة والدوام', () {
    Set<SlotProblem> check(int s) => validateSlot(
      day: day,
      busy: const [Busy(540, 20)],
      start: s,
      duration: 20,
      buffer: 10,
    );
    expect(check(550), {SlotProblem.overlap});
    expect(check(565), {SlotProblem.insideBuffer});
    expect(check(570), isEmpty);
    expect(check(650), {SlotProblem.outsideHours});
  });

  test('التعديل اليومي يغلب الأسبوعي', () {
    const off = DaySchedule(isOff: true, start: 540, end: 660);
    expect(effectiveSchedule(weekly: day, override: off).isOff, isTrue);
  });

  test('البحث العربي ورقم الجوال', () {
    expect(matchesPatient('احمد', 'أحمد علي حسن', '0591234567'), isTrue);
    expect(matchesPatient('٠٥٩١٢٣', 'x', '+970591234567'), isTrue);
    expect(phoneKey('+972 59-123-4567'), phoneKey('0591234567'));
    expect(isTripleName('أحمد علي'), isFalse);
  });

  test('الأسبوع يبدأ السبت', () {
    expect(dayKey(startOfWeek(DateTime(2026, 12, 23))), '2026-12-19');
  });
}
