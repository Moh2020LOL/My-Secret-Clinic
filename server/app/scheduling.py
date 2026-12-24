"""نفس منطق lib/domain/scheduling.dart — أي تعديل هناك يُنقل هنا."""


def available_slots(is_off, start, end, busy, duration, buffer):
    """busy: قائمة (start, duration). يعيد أوقات البدء بالدقائق."""
    if is_off or duration <= 0:
        return []
    taken = sorted(busy)
    slots, cursor = [], start
    while cursor + duration <= end:
        clash = next(((s, d) for s, d in taken
                      if cursor < s + d + buffer and s < cursor + duration + buffer), None)
        if clash is None:
            slots.append(cursor)
            cursor += duration + buffer
        else:
            cursor = clash[0] + clash[1] + buffer
    return slots
