/// محرك الجدولة (Dart بحت). كل الأوقات بالدقائق من منتصف الليل.
class DaySchedule {
  const DaySchedule({
    required this.isOff,
    required this.start,
    required this.end,
  });
  final bool isOff;
  final int start;
  final int end;

  static const fallback = DaySchedule(
    isOff: false,
    start: 9 * 60,
    end: 17 * 60,
  );
}

/// التعديل اليومي يغلب الإعداد الأسبوعي.
DaySchedule effectiveSchedule({DaySchedule? weekly, DaySchedule? override}) =>
    override ?? weekly ?? DaySchedule.fallback;

class Busy {
  const Busy(this.start, this.duration, {this.id});
  final String? id;
  final int start;
  final int duration;
  int get end => start + duration;
}

enum SlotProblem {
  dayOff('اليوم إجازة'),
  outsideHours('خارج ساعات الدوام'),
  overlap('يتعارض مع موعد آخر'),
  insideBuffer('يقع داخل وقت الاستراحة');

  const SlotProblem(this.message);
  final String message;
}

Set<SlotProblem> validateSlot({
  required DaySchedule day,
  required List<Busy> busy,
  required int start,
  required int duration,
  required int buffer,
  String? ignoreId,
}) {
  final end = start + duration;
  final problems = <SlotProblem>{};
  if (day.isOff) {
    problems.add(SlotProblem.dayOff);
  } else if (start < day.start || end > day.end) {
    problems.add(SlotProblem.outsideHours);
  }
  for (final b in busy) {
    if (b.id != null && b.id == ignoreId) continue;
    if (start < b.end && b.start < end) {
      problems.add(SlotProblem.overlap);
    } else if (start < b.end + buffer && b.start < end + buffer) {
      problems.add(SlotProblem.insideBuffer);
    }
  }
  return problems;
}

/// أوقات البدء المتاحة، مع خصم الاستراحة قبل وبعد كل موعد.
List<int> availableSlots({
  required DaySchedule day,
  required List<Busy> busy,
  required int duration,
  required int buffer,
  String? ignoreId,
}) {
  if (day.isOff || duration <= 0) return const [];
  final taken = busy.where((b) => b.id == null || b.id != ignoreId).toList()
    ..sort((a, b) => a.start.compareTo(b.start));
  final slots = <int>[];
  var cursor = day.start;
  while (cursor + duration <= day.end) {
    Busy? clash;
    for (final b in taken) {
      if (cursor < b.end + buffer && b.start < cursor + duration + buffer) {
        clash = b;
        break;
      }
    }
    if (clash == null) {
      slots.add(cursor);
      cursor += duration + buffer;
    } else {
      cursor = clash.end + buffer;
    }
  }
  return slots;
}
