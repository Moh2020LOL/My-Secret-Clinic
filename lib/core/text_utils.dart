/// أدوات نصية بحتة (بدون Flutter) — قابلة للاختبار.
String toLatinDigits(String input) {
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  final out = StringBuffer();
  for (final ch in input.split('')) {
    var i = arabic.indexOf(ch);
    if (i < 0) i = persian.indexOf(ch);
    out.write(i < 0 ? ch : '$i');
  }
  return out.toString();
}

/// توحيد الكتابة العربية للبحث: أحمد = احمد، فاطمة = فاطمه.
String normalizeArabic(String input) =>
    toLatinDigits(input)
        .toLowerCase()
        .replaceAll(RegExp('[\u064B-\u0652\u0640]'), '')
        .replaceAll(RegExp('[أإآ]'), 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

String digitsOnly(String input) =>
    toLatinDigits(input).replaceAll(RegExp(r'\D'), '');

/// آخر 9 أرقام: تطابق 059..، ‎+97059..، ‎+97259..
String phoneKey(String input) {
  final d = digitsOnly(input);
  return d.length <= 9 ? d : d.substring(d.length - 9);
}

bool isTripleName(String name) =>
    name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).length >= 3;

bool matchesPatient(String query, String name, String phone) {
  final q = normalizeArabic(query);
  if (q.isEmpty) return true;
  if (normalizeArabic(name).contains(q)) return true;
  final qd = digitsOnly(q);
  if (qd.length < 3) return false;
  final local = qd.startsWith('0') ? qd.substring(1) : qd;
  return digitsOnly(phone).contains(local) || phoneKey(phone).contains(local);
}

/// رقم بصيغة wa.me (دولي بدون +).
String waNumber(String phone, String countryCode) {
  final latin = toLatinDigits(phone).trim();
  var digits = latin.replaceAll(RegExp(r'\D'), '');
  if (latin.startsWith('+')) return digits;
  if (digits.startsWith('00')) return digits.substring(2);
  if (digits.startsWith('0')) return '$countryCode${digits.substring(1)}';
  if (digits.startsWith(countryCode)) return digits;
  return '$countryCode$digits';
}
