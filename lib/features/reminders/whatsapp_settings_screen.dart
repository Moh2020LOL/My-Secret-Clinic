import '../../core/i18n.dart';

import 'package:flutter/material.dart';

import '../../data/whatsapp_api.dart';

class WhatsAppSettingsScreen extends StatefulWidget {
  const WhatsAppSettingsScreen({super.key});
  @override
  State<WhatsAppSettingsScreen> createState() => _State();
}

class _State extends State<WhatsAppSettingsScreen> {
  final _token = TextEditingController();
  final _phoneId = TextEditingController();
  final _version = TextEditingController();
  final _template = TextEditingController();
  final _language = TextEditingController(text: 'ar');
  bool _ready = false;
  bool _on = true;

  @override
  void initState() {
    super.initState();
    WhatsAppSettings.load().then((s) {
      if (!mounted) return;
      setState(() {
        _token.text = s.token;
        _phoneId.text = s.phoneId;
        _version.text = s.version;
        _template.text = s.template;
        _language.text = s.language;
        _on = s.enabled;
        _ready = true;
      });
    });
  }

  @override
  void dispose() {
    for (final c in [_token, _phoneId, _version, _template, _language]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.warning_amber, color: Colors.orange),
        title: Text('تحذير قبل ربط الرقم'.tr),
        content: Text(
          'قد يتوقف رقمك عن العمل في تطبيق واتساب العادي عند تسجيله في الـ API، '
                  'فاستعمل رقماً مخصصاً.\n\n'
                  'وقد تقيّد Meta الرقم أو تحظره إذا أرسلت رسائل لمن لم يوافق '
                  'أو كثرت البلاغات. الرسائل مدفوعة.'
              .tr,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('إلغاء'.tr),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('فهمت، احفظ'.tr),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await WhatsAppSettings(
      token: _token.text.trim(),
      phoneId: _phoneId.text.trim(),
      version: _version.text.trim(),
      template: _template.text.trim(),
      language: _language.text.trim(),
      enabled: _on,
    ).save();
    if (mounted) Navigator.pop(context);
  }

  Widget _field(TextEditingController c, String label, {bool secret = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          obscureText: secret,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(labelText: label),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('ربط واتساب API'.tr)),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'انسخ القيم من Meta for Developers. القالب المعتمد فيه 3 متغيرات: '
                  'الاسم، اليوم، الساعة. تُحفظ على هذا الجهاز فقط وبدون تشفير.'
              .tr,
        ),
        SwitchListTile(
          title: Text('الإرسال عبر الـ API'.tr),
          subtitle: Text('عند الإطفاء يفتح واتساب برسالة جاهزة'.tr),
          value: _on,
          onChanged: (v) => setState(() => _on = v),
        ),
        const SizedBox(height: 16),
        _field(_token, 'Access Token', secret: true),
        _field(_phoneId, 'Phone Number ID'),
        _field(_version, 'Graph API version (مثل v00.0)'.tr),
        _field(_template, 'اسم القالب'.tr),
        _field(_language, 'لغة القالب'.tr),
        FilledButton(onPressed: _ready ? _save : null, child: Text('حفظ'.tr)),
      ],
    ),
  );
}
