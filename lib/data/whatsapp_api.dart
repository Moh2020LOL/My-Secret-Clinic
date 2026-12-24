import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// إعدادات WhatsApp Cloud API. تُحفظ على هذا الجهاز فقط (ليست في النسخة الاحتياطية).
class WhatsAppSettings {
  const WhatsAppSettings({
    this.token = '',
    this.phoneId = '',
    this.version = '',
    this.template = '',
    this.language = 'ar',
    this.enabled = true,
  });
  final String token, phoneId, version, template, language;

  bool get hasKeys =>
      [token, phoneId, version, template, language].every((v) => v.isNotEmpty);

  final bool enabled;
  bool get isComplete => enabled && hasKeys;

  static Future<WhatsAppSettings> load() async {
    final p = await SharedPreferences.getInstance();
    return WhatsAppSettings(
      token: p.getString('wa_token') ?? '',
      phoneId: p.getString('wa_phone_id') ?? '',
      version: p.getString('wa_version') ?? '',
      template: p.getString('wa_template') ?? '',
      language: p.getString('wa_language') ?? 'ar',
      enabled: p.getBool('wa_on') ?? true,
    );
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('wa_token', token);
    await p.setString('wa_phone_id', phoneId);
    await p.setString('wa_version', version);
    await p.setString('wa_template', template);
    await p.setString('wa_language', language);
    await p.setBool('wa_on', enabled);
  }

  /// قالب بثلاثة متغيرات: الاسم، اليوم، الساعة. يرمي رسالة الخطأ من Meta.
  Future<void> sendReminder(String to, List<String> values) async {
    final response = await http
        .post(
          Uri.https('graph.facebook.com', '/$version/$phoneId/messages'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'messaging_product': 'whatsapp',
            'to': to,
            'type': 'template',
            'template': {
              'name': template,
              'language': {'code': language},
              'components': [
                {
                  'type': 'body',
                  'parameters': [
                    for (final v in values) {'type': 'text', 'text': v},
                  ],
                },
              ],
            },
          }),
        )
        .timeout(const Duration(seconds: 30));
    if (response.statusCode >= 300) {
      var message = 'HTTP ${response.statusCode}';
      try {
        message = (jsonDecode(response.body) as Map)['error']['message'];
      } catch (_) {}
      throw Exception(message);
    }
  }
}
