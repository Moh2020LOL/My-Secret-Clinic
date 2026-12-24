import re

_DIGITS = str.maketrans("٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹", "01234567890123456789")
WEEKDAYS = ["الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت", "الأحد"]


def latin_digits(s: str) -> str:
    return s.translate(_DIGITS)


def phone_key(phone: str) -> str:
    return re.sub(r"\D", "", latin_digits(phone))[-9:]


def is_triple_name(name: str) -> bool:
    return len(name.split()) >= 3


def format_minutes(m: int) -> str:
    h, mm = divmod(m, 60)
    return f"{h % 12 or 12}:{mm:02d} {'ص' if h % 24 < 12 else 'م'}"


def format_day(d) -> str:
    return f"{WEEKDAYS[d.weekday()]} {d.day}/{d.month}"
