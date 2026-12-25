/// ترجمة الواجهة من ملف CSV واحد (assets/i18n/strings.csv).
/// المفتاح هو النص العربي نفسه؛ ما لا ترجمة له يظهر بالعربية.
class I18n {
  static final _langs = <String, Map<String, String>>{};

  /// رمز اللغة الحالية (اسم العمود في الملف).
  static String code = 'ar';

  static void load(String csv) {
    final rows = parseCsv(csv);
    _langs.clear();
    if (rows.isEmpty) return;
    final header = rows.first;
    for (var c = 1; c < header.length; c++) {
      _langs[header[c].trim()] = {
        for (final r in rows.skip(1))
          if (r.length > c && r[c].isNotEmpty) r[0]: r[c],
      };
    }
  }

  static List<String> get languages =>
      _langs.isEmpty ? const ['ar'] : _langs.keys.toList();

  static String nameOf(String lang) => _langs[lang]?['@name'] ?? lang;

  static bool get isRtl => (_langs[code]?['@dir'] ?? 'rtl') == 'rtl';

  static String lookup(String key) => _langs[code]?[key] ?? key;

  /// RFC 4180: خلايا بين علامتي اقتباس، و"" تعني اقتباساً، وأسطر داخل الخلية.
  static List<List<String>> parseCsv(String text) {
    final rows = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var quoted = false;
    void endCell() {
      row.add(cell.toString());
      cell.clear();
    }

    void endRow() {
      endCell();
      if (row.any((c) => c.isNotEmpty)) rows.add(row);
      row = [];
    }

    final s = text.startsWith('\uFEFF') ? text.substring(1) : text;
    for (var i = 0; i < s.length; i++) {
      final ch = s[i];
      if (quoted) {
        if (ch != '"') {
          if (ch != '\r') cell.write(ch);
        } else if (i + 1 < s.length && s[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else if (ch == '"') {
        quoted = true;
      } else if (ch == ',') {
        endCell();
      } else if (ch == '\n') {
        endRow();
      } else if (ch != '\r') {
        cell.write(ch);
      }
    }
    if (cell.isNotEmpty || row.isNotEmpty) endRow();
    return rows;
  }
}

extension Translate on String {
  String get tr => I18n.lookup(this);

  /// مثل tr مع تعويض {0} و{1}…
  String trp(List<Object?> args) =>
      tr.replaceAllMapped(RegExp(r'\{(\d+)\}'), (m) {
        final i = int.parse(m[1]!);
        return i < args.length ? '${args[i]}' : m[0]!;
      });
}
