import '../../core/i18n.dart';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/text_utils.dart';
import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../data/repositories/appointment_repository.dart';
import '../../data/whatsapp_api.dart';
import '../../domain/enums.dart';
import 'whatsapp_settings_screen.dart';

/// مواعيد الغد: إرسال عبر الـ API إن رُبط، وإلا يفتح واتساب برسالة جاهزة.
class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key, required this.clinic, required this.admin});
  final Clinic clinic;
  final bool admin;
  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> {
  final _tomorrow = dayKey(addDays(dateOnly(DateTime.now()), 1));
  Stream<List<AppointmentView>>? _stream;
  WhatsAppSettings _api = const WhatsAppSettings();
  Set<String> _sent = {};
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = await WhatsAppSettings.load();
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _api = api;
      _sent = (prefs.getStringList('wa_sent') ?? []).toSet();
    });
  }

  // إعادة الجدولة تغيّر المفتاح فيُسمح بتذكير جديد.
  String _key(Appointment a) => '${a.id}|${a.day}|${a.startMin}';

  List<String> _values(AppointmentView v) => [
    v.patient.fullName,
    formatDay(parseDay(v.appointment.day)),
    formatMinutes(v.appointment.startMin),
  ];

  Future<void> _markSent(Appointment a) async {
    final prefs = await SharedPreferences.getInstance();
    _sent.add(_key(a));
    final keys = _sent.toList();
    await prefs.setStringList(
      'wa_sent',
      keys.length > 500 ? keys.sublist(keys.length - 500) : keys,
    );
    if (mounted) setState(() {});
  }

  String _number(AppointmentView v) =>
      waNumber(v.patient.phone, widget.clinic.countryCode);

  /// يعيد رسالة الخطأ أو null.
  Future<String?> _sendOne(AppointmentView v) async {
    try {
      if (_api.isComplete) {
        await _api.sendReminder(_number(v), _values(v));
      } else {
        final [name, day, time] = _values(v);
        final opened = await launchUrl(
          Uri.https('wa.me', '/${_number(v)}', {
            'text':
                'تذكير: موعد $name يوم $day الساعة $time في ${widget.clinic.name}.',
          }),
          mode: LaunchMode.externalApplication,
        );
        if (!opened) return 'تعذر فتح واتساب'.tr;
      }
      await _markSent(v.appointment);
      return null;
    } catch (e) {
      return '$e';
    }
  }

  Future<void> _send(List<AppointmentView> list) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sending = true);
    var done = 0;
    String? error;
    for (final v in list) {
      if (!mounted) return;
      error = await _sendOne(v);
      if (error != null) break;
      done++;
    }
    if (mounted) setState(() => _sending = false);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          error == null
              ? 'أُرسل {0}'.trp([done])
              : 'أُرسل {0} ثم توقف: {1}'.trp([done, error]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _stream ??= AppScope.of(context).appointments
        .watchRange(_tomorrow, _tomorrow);
    return Scaffold(
      appBar: AppBar(
        title: Text('تذكيرات الغد'.tr),
        actions: [
          if (widget.admin)
            IconButton(
              tooltip: 'ربط واتساب API'.tr,
              icon: const Icon(Icons.key),
              onPressed: () async {
                await Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => const WhatsAppSettingsScreen(),
                  ),
                );
                await _load();
              },
            ),
        ],
      ),
      body: StreamBuilder<List<AppointmentView>>(
        stream: _stream,
        builder: (context, snap) {
          final list = [
            for (final v in snap.data ?? const <AppointmentView>[])
              if (v.appointment.status == AppointmentStatus.upcoming.db &&
                  v.appointment.needsReview != 1)
                v,
          ];
          final pending = [
            for (final v in list)
              if (!_sent.contains(_key(v.appointment))) v,
          ];
          return ListView(
            children: [
              ListTile(
                title: Text(
                  _api.isComplete
                      ? 'الإرسال عبر WhatsApp API'.tr
                      : 'الإرسال يدوي: يفتح واتساب وتضغط إرسال'.tr,
                ),
                subtitle: Text('{0} موعد غداً'.trp([list.length])),
              ),
              if (_api.isComplete && pending.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: FilledButton.icon(
                    icon: const Icon(Icons.send),
                    label: Text('إرسال للكل ({0})'.trp([pending.length])),
                    onPressed: _sending ? null : () => _send(pending),
                  ),
                ),
              for (final v in list)
                ListTile(
                  title: Text(v.patient.fullName),
                  subtitle: Text(uiTime(v.appointment.startMin)),
                  trailing: _sent.contains(_key(v.appointment))
                      ? const Icon(Icons.check, color: Colors.green)
                      : IconButton(
                          tooltip: 'إرسال'.tr,
                          icon: const Icon(Icons.send),
                          onPressed: _sending ? null : () => _send([v]),
                        ),
                ),
            ],
          );
        },
      ),
    );
  }
}
