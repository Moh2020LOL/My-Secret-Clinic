import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/app_services.dart';
import '../reminders/whatsapp_settings_screen.dart';

/// تيليجرام وGemini وواتساب: كلها اختيارية ومطفأة افتراضياً.
class BotScreen extends StatefulWidget {
  const BotScreen({super.key});
  @override
  State<BotScreen> createState() => _BotScreenState();
}

class _BotScreenState extends State<BotScreen> {
  final _token = TextEditingController();
  final _key = TextEditingController();
  final _model = TextEditingController(text: 'gemini-3.8-flash');
  bool _telegram = false, _reminders = false, _gemini = false, _ready = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      setState(() {
        _token.text = p.getString('tg_token') ?? '';
        _key.text = p.getString('gemini_key') ?? '';
        _model.text = p.getString('gemini_model') ?? _model.text;
        _telegram = p.getBool('tg_on') ?? false;
        _reminders = p.getBool('tg_reminders') ?? false;
        _gemini = p.getBool('gemini_on') ?? false;
        _ready = true;
      });
    });
  }

  @override
  void dispose() {
    _token.dispose();
    _key.dispose();
    _model.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final bot = AppScope.of(context).bot;
    final messenger = ScaffoldMessenger.of(context);
    final p = await SharedPreferences.getInstance();
    await p.setString('tg_token', _token.text.trim());
    await p.setString('gemini_key', _key.text.trim());
    await p.setString('gemini_model', _model.text.trim());
    await p.setBool('tg_on', _telegram);
    await p.setBool('tg_reminders', _reminders);
    await p.setBool('gemini_on', _gemini);
    await bot.reload();
    messenger.showSnackBar(const SnackBar(content: Text('تم الحفظ')));
  }

  Widget _field(TextEditingController c, String label, {bool secret = false}) =>
      TextField(
        controller: c,
        obscureText: secret,
        textDirection: TextDirection.ltr,
        decoration: InputDecoration(labelText: label),
      );

  @override
  Widget build(BuildContext context) {
    final bot = AppScope.of(context).bot;
    final title = Theme.of(context).textTheme.titleLarge;
    return Scaffold(
      appBar: AppBar(title: const Text('البوت والربط (اختياري)')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('بوت تيليجرام', style: title),
          SwitchListTile(
            title: const Text('تشغيل البوت على هذا الجهاز'),
            subtitle: ListenableBuilder(
              listenable: bot,
              builder: (_, _) => Text('الحالة: ${bot.status}'),
            ),
            value: _telegram,
            onChanged: (v) => setState(() => _telegram = v),
          ),
          _field(_token, 'توكن البوت من @BotFather', secret: true),
          SwitchListTile(
            title: const Text('تذكير المرضى قبل الموعد بيوم'),
            value: _reminders,
            onChanged: (v) => setState(() => _reminders = v),
          ),
          const Text(
            'يرد ما دام التطبيق مفتوحاً والجهاز متصلاً. شغّله على جهاز واحد فقط.',
          ),
          const Divider(height: 32),
          Text('Gemini', style: title),
          SwitchListTile(
            title: const Text('أسلوب ألطف لردود البوت'),
            value: _gemini,
            onChanged: (v) => setState(() => _gemini = v),
          ),
          _field(_key, 'Gemini API Key', secret: true),
          _field(_model, 'اسم النموذج'),
          const SizedBox(height: 8),
          const Text(
            'لا تُرسل إليه بيانات المرضى. شروط Gemini تمنع استعماله في خدمة '
            'يُرجح أن يصلها من هم دون 18 عاماً.',
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _ready ? _save : null,
            child: const Text('حفظ وتطبيق'),
          ),
          const Divider(height: 32),
          ListTile(
            leading: const Icon(Icons.chat),
            title: const Text('واتساب API (تذكيرات)'),
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute(builder: (_) => const WhatsAppSettingsScreen()),
            ),
          ),
          const Text('المفاتيح تُحفظ على هذا الجهاز فقط وبدون تشفير.'),
        ],
      ),
    );
  }
}
