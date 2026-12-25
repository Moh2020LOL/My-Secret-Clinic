import '../../core/i18n.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/format.dart';
import '../../core/text_utils.dart';
import '../../domain/bot_engine.dart';
import '../../domain/enums.dart';
import '../app_services.dart';
import 'clinic_bot_data.dart';
import 'stylist.dart';

/// بوت تيليجرام داخل التطبيق: يعمل ما دام التطبيق مفتوحاً (long polling).
class TelegramBot extends ChangeNotifier {
  TelegramBot(this.app);
  final AppServices app;

  String status = 'متوقف'.tr;
  int _run = 0;
  http.Client? _client;

  final _chats = <String, ChatState>{};
  final _recent = <String, List<DateTime>>{};
  late SharedPreferences _prefs;
  Stylist? _stylist;
  String _token = '';

  void _setStatus(String s) {
    status = s;
    notifyListeners();
  }

  Future<void> _wake(bool on) async {
    try {
      await WakelockPlus.toggle(enable: on);
    } catch (_) {}
  }

  /// يقرأ الإعدادات ويشغّل أو يوقف.
  Future<void> reload() async {
    final run = ++_run;
    _client?.close();
    _prefs = await SharedPreferences.getInstance();
    if (run != _run) return;
    _token = _prefs.getString('tg_token') ?? '';
    final key = _prefs.getString('gemini_key') ?? '';
    final model = _prefs.getString('gemini_model') ?? 'gemini-3.8-flash';
    _stylist = (_prefs.getBool('gemini_on') ?? false) && key.isNotEmpty
        ? Stylist(key, model)
        : null;
    if (!(_prefs.getBool('tg_on') ?? false) || _token.isEmpty) {
      await _wake(false);
      _setStatus('متوقف'.tr);
      return;
    }
    await _wake(true);
    _setStatus('جارٍ الاتصال…'.tr);
    unawaited(_loop(run, _client = http.Client()));
  }

  Future<Map<String, dynamic>> _call(
    http.Client client,
    String method, [
    Map<String, Object?> body = const {},
  ]) async {
    final response = await client
        .post(
          Uri.https('api.telegram.org', '/bot$_token/$method'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 40));
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  Future<void> _loop(int run, http.Client client) async {
    while (run == _run) {
      try {
        final r = await _call(client, 'getUpdates', {
          'offset': _prefs.getInt('tg_offset') ?? 0,
          'timeout': 25,
          'allowed_updates': ['message'],
        });
        if (run != _run) return;
        if (r['ok'] != true) {
          if (r['error_code'] == 401) {
            _setStatus('التوكن غير صحيح'.tr);
            await _wake(false);
            return;
          }
          // webhook قديم يمنع getUpdates.
          if (r['error_code'] == 409) await _call(client, 'deleteWebhook');
          _setStatus('تيليجرام: {0}'.trp([r['description']]));
          await Future<void>.delayed(const Duration(seconds: 10));
          continue;
        }
        _setStatus(
          _stylist?.error == null ? 'يعمل'.tr : 'يعمل (Gemini متعذر)'.tr,
        );
        // قبل إنشاء العيادة لا نستهلك الرسائل.
        if (await app.clinic.watchClinic().first == null) {
          await Future<void>.delayed(const Duration(seconds: 10));
          continue;
        }
        for (final update in r['result'] as List) {
          if (run != _run) return;
          // نحفظ الموضع أولاً: رسالة معطوبة لا تتكرر بلا نهاية.
          await _prefs.setInt('tg_offset', (update['update_id'] as int) + 1);
          try {
            await _handle(client, update['message'] as Map<String, dynamic>?);
          } catch (e) {
            debugPrint('bot message failed: ${e.runtimeType}');
          }
        }
        await _remind(client);
      } catch (e) {
        if (run != _run) return;
        // لا نعرض الخطأ نفسه: رابطه يحوي التوكن.
        _setStatus('لا يوجد اتصال، ستعاد المحاولة'.tr);
        await Future<void>.delayed(const Duration(seconds: 5));
      }
    }
  }

  Map<String, String> get _phones => Map<String, String>.from(
    jsonDecode(_prefs.getString('tg_phones') ?? '{}') as Map,
  );

  Future<void> _send(
    http.Client client,
    String chatId,
    String text, {
    bool askContact = false,
  }) => _call(client, 'sendMessage', {
    'chat_id': chatId,
    'text': text,
    'reply_markup': askContact
        ? {
            'keyboard': [
              [
                {'text': '📱 مشاركة رقمي', 'request_contact': true},
              ],
            ],
            'resize_keyboard': true,
            'one_time_keyboard': true,
          }
        : {'remove_keyboard': true},
  });

  Future<void> _handle(http.Client client, Map<String, dynamic>? m) async {
    if (m == null || m['chat']['type'] != 'private') return;
    final chatId = '${m['chat']['id']}';

    final now = DateTime.now();
    final recent = _recent.putIfAbsent(chatId, () => [])
      ..removeWhere((t) => now.difference(t).inSeconds > 60)
      ..add(now);
    if (recent.length > 30) return;

    final state = _chats.putIfAbsent(
      chatId,
      () => ChatState()..phone = _phones[chatId],
    );
    var text = (m['text'] ?? m['caption'] ?? '') as String;
    final contact = m['contact'];
    // نقبل رقم المرسل نفسه فقط، لا جهة اتصال يشاركها عن غيره.
    if (contact != null && contact['user_id'] == m['from']?['id']) {
      state.phone = contact['phone_number'] as String;
      await _prefs.setString(
        'tg_phones',
        jsonEncode({..._phones, chatId: state.phone}),
      );
      text = 'شاركت رقمي';
    }
    if (m['photo'] != null) {
      await _send(client, chatId, await _saveImage(client, state, m));
      return;
    }
    if (text.isEmpty) return;
    final reply = await BotEngine(ClinicBotData(app)).handle(state, text);
    final styled = await _stylist?.style(reply.text) ?? reply.text;
    await _send(client, chatId, styled, askContact: reply.askContact);
  }

  Future<String> _saveImage(
    http.Client client,
    ChatState state,
    Map<String, dynamic> m,
  ) async {
    const later = 'احجز موعداً أولاً ثم أرسل الصورة.';
    final phone = state.phone;
    if (phone == null) return later;
    final known = await ClinicBotData(app).patients(phone);
    final patient =
        state.lastPatientId ?? (known.length == 1 ? known.first.$1 : null);
    if (patient == null) return later;
    final photo = (m['photo'] as List).last;
    if ((photo['file_size'] ?? 0) > 10 * 1024 * 1024)
      return 'الصورة كبيرة جداً.';
    final info = await _call(client, 'getFile', {'file_id': photo['file_id']});
    final file = await client.get(
      Uri.https(
        'api.telegram.org',
        '/file/bot$_token/${info['result']['file_path']}',
      ),
    );
    if (file.statusCode != 200) return 'تعذر حفظ الصورة.';
    final clinic = (await app.clinic.watchClinic().first)!;
    await app.files.add(
      clinicId: clinic.id,
      patientId: patient,
      category: FileCategory.exam.db,
      original: file.bodyBytes,
    );
    return 'تم حفظ الصورة في الملف.';
  }

  /// تذكير قبل يوم (10:00–20:00) لمن شارك رقمه مع البوت.
  Future<void> _remind(http.Client client) async {
    final now = DateTime.now();
    if (!(_prefs.getBool('tg_reminders') ?? false) ||
        now.hour < 10 ||
        now.hour >= 20) {
      return;
    }
    final chats = {for (final e in _phones.entries) phoneKey(e.value): e.key};
    if (chats.isEmpty) return;
    final tomorrow = dayKey(addDays(dateOnly(now), 1));
    final list = await app.appointments.watchRange(tomorrow, tomorrow).first;
    final done = (_prefs.getStringList('tg_reminded') ?? []).toSet();
    final clinic = (await app.clinic.watchClinic().first)!;
    for (final v in list) {
      final a = v.appointment;
      final chat = chats[v.patient.phoneKey];
      final key = '${a.id}|${a.day}|${a.startMin}';
      if (chat == null ||
          a.status != AppointmentStatus.upcoming.db ||
          a.needsReview == 1 ||
          done.contains(key)) {
        continue;
      }
      done.add(key);
      final keys = done.toList();
      await _prefs.setStringList(
        'tg_reminded',
        keys.length > 500 ? keys.sublist(keys.length - 500) : keys,
      );
      await _send(
        client,
        chat,
        'تذكير: موعد ${v.patient.fullName} غداً ${formatDay(parseDay(a.day))} '
        'الساعة ${formatMinutes(a.startMin)} في ${clinic.name}.',
      );
    }
  }
}
