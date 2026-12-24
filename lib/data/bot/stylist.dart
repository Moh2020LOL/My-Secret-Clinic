import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../../domain/bot_engine.dart';

/// Gemini للأسلوب فقط: لا يُرسل إليه أي شيء من رسائل المرضى أو بياناتهم.
class Stylist {
  Stylist(this.apiKey, this.model);
  final String apiKey, model;
  final _variants = <String, List<String>>{};
  final _random = Random();
  int _failures = 0;
  String? error;

  static const _prompt =
      'أعد صياغة كل جملة بثلاث صيغ عربية ودودة وبسيطة كأنها من موظف استقبال لطيف. '
      'حافظ على المعنى تماماً، وعلى أي رقم كما هو، ولا تضف معلومات أو نصائح. '
      'سطر واحد لكل صيغة. أعد JSON فقط: مصفوفة بنفس ترتيب الجمل، كل عنصر مصفوفة من ثلاث صيغ.\n'
      'الجمل:\n';

  Future<void> _load() async {
    final response = await http
        .post(
          Uri.https(
            'generativelanguage.googleapis.com',
            '/v1beta/models/$model:generateContent',
          ),
          headers: {'x-goog-api-key': apiKey},
          body: jsonEncode({
            'contents': [
              {
                'role': 'user',
                'parts': [
                  {'text': _prompt + jsonEncode(stylablePhrases)},
                ],
              },
            ],
            'generationConfig': {'responseMimeType': 'application/json'},
          }),
        )
        .timeout(const Duration(seconds: 45));
    if (response.statusCode >= 300) {
      throw Exception('Gemini HTTP ${response.statusCode}');
    }
    final parts =
        (jsonDecode(
              utf8.decode(response.bodyBytes),
            )['candidates'][0]['content']['parts']
            as List);
    final rows = jsonDecode(
      parts
          .where((p) => p['thought'] != true)
          .map((p) => p['text'] ?? '')
          .join(),
    ) as List;
    for (var i = 0; i < rows.length && i < stylablePhrases.length; i++) {
      final original = stylablePhrases[i];
      final good = [
        for (final v in rows[i] as List)
          if (v is String &&
              v.trim().isNotEmpty &&
              v.length <= original.length * 2 + 40 &&
              !v.contains('\n') &&
              !v.contains(RegExp(r'\d')))
            v.trim(),
      ];
      if (good.isNotEmpty) _variants[original] = good;
    }
  }

  /// عند أي خطأ يبقى النص الأصلي.
  Future<String> style(String text) async {
    if (_variants.isEmpty && _failures < 3) {
      try {
        await _load();
        error = null;
      } catch (e) {
        _failures++;
        error = '$e';
      }
    }
    if (_variants.isEmpty) return text;
    final pattern = _variants.keys.map(RegExp.escape).join('|');
    return text.replaceAllMapped(RegExp(pattern), (m) {
      final options = _variants[m[0]]!;
      return options[_random.nextInt(options.length)];
    });
  }
}
