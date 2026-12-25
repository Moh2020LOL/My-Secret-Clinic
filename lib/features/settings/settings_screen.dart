import '../../core/i18n.dart';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../core/format.dart';
import '../reports/layouts_screen.dart';
import '../../core/prefs.dart';
import '../../core/text_utils.dart';
import '../../core/config.dart';
import '../../data/app_services.dart';
import '../../data/backup.dart';
import '../../data/local/database.dart';
import '../../data/repositories/clinic_repository.dart';
import 'bot_screen.dart';
import '../../domain/enums.dart';
import '../../domain/scheduling.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.clinic,
    required this.me,
    required this.doctorId,
  });
  final Clinic clinic;
  final StaffMember me;
  final String doctorId;

  bool get _admin => me.role == 'admin';

  Future<void> _number(
    BuildContext context,
    String title,
    int current,
    int min,
    int max,
    ClinicsCompanion Function(int) build,
  ) async {
    final repo = AppScope.of(context).clinic;
    var text = '$current';
    final result = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$title ($min - $max)'),
        content: TextFormField(
          initialValue: text,
          keyboardType: TextInputType.number,
          onChanged: (v) => text = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(
              context,
              int.tryParse(toLatinDigits(text).trim()),
            ),
            child: Text('حفظ'.tr),
          ),
        ],
      ),
    );
    if (result != null && result >= min && result <= max) {
      await repo.updateClinic(clinic.id, build(result));
    }
  }

  Future<void> _text(
    BuildContext context,
    String title,
    String? current,
    ClinicsCompanion Function(String?) build,
  ) async {
    final repo = AppScope.of(context).clinic;
    var text = current ?? '';
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextFormField(initialValue: text, onChanged: (v) => text = v),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, text.trim()),
            child: Text('حفظ'.tr),
          ),
        ],
      ),
    );
    if (result != null) {
      await repo.updateClinic(clinic.id, build(result.isEmpty ? null : result));
    }
  }

  Future<void> _addOverride(BuildContext context) async {
    final repo = AppScope.of(context).clinic;
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
    );
    if (date == null || !context.mounted) return;
    final current = await repo.scheduleFor(doctorId, date, dayKey(date));
    if (!context.mounted) return;
    final result = await showDialog<DaySchedule>(
      context: context,
      builder: (_) => _HoursDialog(title: uiDay(date), initial: current),
    );
    if (result != null) {
      await repo.saveOverride(clinic.id, doctorId, dayKey(date), result);
    }
  }

  Future<void> _addStaff(BuildContext context) async {
    final app = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    var email = '', name = '', role = 'doctor';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('إضافة موظف'.tr),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('أنشئ الحساب أولاً من Supabase > Authentication.'.tr),
            TextField(
              decoration: InputDecoration(labelText: 'البريد'.tr),
              onChanged: (v) => email = v,
            ),
            TextField(
              decoration: InputDecoration(labelText: 'الاسم'.tr),
              onChanged: (v) => name = v,
            ),
            DropdownButtonFormField<String>(
              initialValue: role,
              items: [
                DropdownMenuItem(value: 'doctor', child: Text('طبيب'.tr)),
                DropdownMenuItem(
                  value: 'secretary',
                  child: Text('سكرتارية'.tr),
                ),
                DropdownMenuItem(value: 'admin', child: Text('مدير'.tr)),
              ],
              onChanged: (v) => role = v!,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('إضافة'.tr),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await app.supabase.rpc(
        'add_staff',
        params: {'p_email': email, 'p_full_name': name, 'p_role': role},
      );
      messenger.showSnackBar(SnackBar(content: Text('تمت الإضافة'.tr)));
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('تعذرت الإضافة: {0}'.trp([e]))),
      );
    }
  }

  Future<void> _addDoctor(BuildContext context) async {
    final app = AppScope.of(context);
    var name = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('إضافة طبيب'.tr),
        content: TextField(
          decoration: InputDecoration(labelText: 'اسم الطبيب'.tr),
          onChanged: (v) => name = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('إضافة'.tr),
          ),
        ],
      ),
    );
    if (ok == true && name.trim().isNotEmpty) {
      await app.clinic.addLocalStaff(clinic.id, name.trim(), const Uuid().v4());
    }
  }

  Future<void> _signOut(BuildContext context) async {
    final app = AppScope.of(context);
    if (await app.hasPendingChanges()) {
      if (!context.mounted) return;
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('توجد بيانات لم تُرفع'.tr),
          content: Text('تسجيل الخروج الآن يحذفها نهائياً.'.tr),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text('إلغاء'.tr),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text('حذف والخروج'.tr),
            ),
          ],
        ),
      );
      if (sure != true) return;
    }
    await app.signOut();
  }

  Widget _title(BuildContext context, String t) => _SectionTitle(t);

  /// كل عنوان وما بعده يصير قسماً يُفتح عند الحاجة.
  List<Widget> _sections(List<Widget> items) {
    final titles = <String>[];
    final groups = <List<Widget>>[];
    for (final w in items) {
      if (w is _SectionTitle) {
        titles.add(w.text);
        groups.add([]);
      } else {
        groups.last.add(w);
      }
    }
    return [
      for (var i = 0; i < titles.length; i++)
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            key: PageStorageKey(titles[i]),
            shape: const Border(),
            title: Text(titles[i]),
            childrenPadding: const EdgeInsets.only(bottom: 12),
            children: groups[i],
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: [
        if (me.role != 'secretary')
          ListTile(
            leading: const Icon(Icons.description),
            title: Text('النماذج والاختصاصات'.tr),
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) =>
                    LayoutsScreen(clinic: clinic, doctorId: doctorId),
              ),
            ),
          ),
        ..._sections([
          _title(context, 'المظهر واللغة'.tr),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<ThemeMode>(
              segments: [
                ButtonSegment(value: ThemeMode.light, label: Text('أبيض'.tr)),
                ButtonSegment(value: ThemeMode.dark, label: Text('أسود'.tr)),
                ButtonSegment(
                  value: ThemeMode.system,
                  label: Text('تلقائي'.tr),
                ),
              ],
              selected: {UiPrefs.instance.themeMode},
              onSelectionChanged: (s) => UiPrefs.instance.setTheme(s.first),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.language),
            title: Text('اللغة'.tr),
            trailing: DropdownButton<String>(
              value: I18n.code,
              items: [
                for (final l in I18n.languages)
                  DropdownMenuItem(value: l, child: Text(I18n.nameOf(l))),
              ],
              onChanged: (l) => UiPrefs.instance.setLanguage(l!),
            ),
          ),
          _title(context, 'العيادة'.tr),
          ListTile(
            title: Text('العنوان'.tr),
            subtitle: Text(clinic.address ?? 'غير مسجل'.tr),
            enabled: _admin,
            onTap: () => _text(
              context,
              'العنوان'.tr,
              clinic.address,
              (v) => ClinicsCompanion(address: Value(v)),
            ),
          ),
          ListTile(
            title: Text('هاتف العيادة'.tr),
            subtitle: Text(clinic.phone ?? 'غير مسجل'.tr),
            enabled: _admin,
            onTap: () => _text(
              context,
              'هاتف العيادة'.tr,
              clinic.phone,
              (v) => ClinicsCompanion(phone: Value(v)),
            ),
          ),

          _title(context, 'الجلسات'.tr),
          ListTile(
            title: Text('مدة الجلسة الافتراضية'.tr),
            trailing: Text('{0} دقيقة'.trp([clinic.sessionMin])),
            enabled: _admin,
            onTap: () => _number(
              context,
              'مدة الجلسة'.tr,
              clinic.sessionMin,
              5,
              480,
              (v) => ClinicsCompanion(sessionMin: Value(v)),
            ),
          ),
          ListTile(
            title: Text('الاستراحة بين الجلسات'.tr),
            trailing: Text('{0} دقيقة'.trp([clinic.bufferMin])),
            enabled: _admin,
            onTap: () => _number(
              context,
              'الاستراحة'.tr,
              clinic.bufferMin,
              0,
              120,
              (v) => ClinicsCompanion(bufferMin: Value(v)),
            ),
          ),

          _title(context, 'ساعات العمل الأسبوعية'.tr),
          StreamBuilder<List<WorkingHour>>(
            stream: app.clinic.watchHours(doctorId),
            builder: (context, snap) {
              final rows = {
                for (final r in snap.data ?? const <WorkingHour>[])
                  r.weekday: r,
              };
              return Column(
                children: [
                  for (final wd in weekOrder)
                    Builder(
                      builder: (context) {
                        final r = rows[wd];
                        final s = r == null
                            ? DaySchedule.fallback
                            : ClinicRepository.toSchedule(
                                r.isOff,
                                r.startMin,
                                r.endMin,
                              );
                        return ListTile(
                          dense: true,
                          title: Text(weekdayNames[wd]!.tr),
                          trailing: Text(
                            s.isOff
                                ? 'إجازة'.tr
                                : '${uiTime(s.start)} - ${uiTime(s.end)}',
                          ),
                          onTap: () async {
                            final result = await showDialog<DaySchedule>(
                              context: context,
                              builder: (_) => _HoursDialog(
                                title: weekdayNames[wd]!.tr,
                                initial: s,
                              ),
                            );
                            if (result != null) {
                              await app.clinic.saveWorkingHour(
                                clinic.id,
                                doctorId,
                                wd,
                                result,
                              );
                            }
                          },
                        );
                      },
                    ),
                ],
              );
            },
          ),

          _title(context, 'تعديلات أيام محددة'.tr),
          StreamBuilder<List<DayOverride>>(
            stream: app.clinic.watchOverrides(doctorId),
            builder: (context, snap) {
              final today = dayKey(DateTime.now());
              return Column(
                children: [
                  for (final o in (snap.data ?? const <DayOverride>[]).where(
                    (o) => o.day.compareTo(today) >= 0,
                  ))
                    ListTile(
                      title: Text(uiDay(parseDay(o.day))),
                      subtitle: Text(
                        o.isOff == 1
                            ? 'إجازة'.tr
                            : '${uiTime(o.startMin)} - ${uiTime(o.endMin)}',
                      ),
                      trailing: IconButton(
                        tooltip: 'إلغاء التعديل'.tr,
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => app.clinic.deleteOverride(o.id),
                      ),
                    ),
                ],
              );
            },
          ),
          TextButton.icon(
            onPressed: () => _addOverride(context),
            icon: const Icon(Icons.edit_calendar),
            label: Text('تعديل / تمديد دوام يوم'.tr),
          ),

          _title(context, 'حقول ملف المريض'.tr),
          StreamBuilder<Set<String>>(
            stream: app.clinic.watchDisabledFields(doctorId),
            builder: (context, snap) => Column(
              children: [
                for (final f in optionalFields.entries)
                  SwitchListTile(
                    dense: true,
                    title: Text(f.value.tr),
                    value: !(snap.data?.contains(f.key) ?? false),
                    onChanged: (v) =>
                        app.clinic.setField(clinic.id, doctorId, f.key, v),
                  ),
              ],
            ),
          ),

          if (!AppConfig.isCloud) ...[
            if (_admin)
              ListTile(
                leading: const Icon(Icons.smart_toy),
                title: Text('البوت والربط (اختياري)'.tr),
                subtitle: Text('تيليجرام، Gemini، واتساب'.tr),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => const BotScreen()),
                ),
              ),
            _title(context, 'النسخ الاحتياطي'.tr),
            ListTile(
              dense: true,
              title: Text(
                'البيانات على هذا الجهاز فقط. احفظ نسخة خارجه كل أسبوع على الأقل.'
                    .tr,
              ),
            ),
            if (_admin) ...[
              ListTile(
                leading: const Icon(Icons.backup),
                title: Text('حفظ نسخة احتياطية'.tr),
                subtitle: Text('الملف غير مشفر: احفظه في مكان خاص'.tr),
                onTap: () => exportBackup(app.powersync),
              ),
              ListTile(
                leading: const Icon(Icons.restore),
                title: Text('استعادة نسخة'.tr),
                onTap: () => pickAndRestore(context, app.powersync),
              ),
              ListTile(
                leading: const Icon(Icons.person_add),
                title: Text('إضافة طبيب'.tr),
                onTap: () => _addDoctor(context),
              ),
            ],
          ],
          if (AppConfig.isCloud) ...[
            _title(context, 'الرد التلقائي'.tr),
            ListTile(
              dense: true,
              title: Text(
                'يعمل عند تشغيل سيرفر الرد (مجلد server). وضع AI يلطّف أسلوب البوت فقط.'
                    .tr,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'off', label: Text('متوقف'.tr)),
                  ButtonSegment(value: 'rules', label: Text('بوت تقليدي'.tr)),
                  ButtonSegment(value: 'ai', label: Text('ذكاء اصطناعي'.tr)),
                ],
                selected: {clinic.botMode},
                onSelectionChanged: _admin
                    ? (v) => app.clinic.updateClinic(
                        clinic.id,
                        ClinicsCompanion(botMode: Value(v.first)),
                      )
                    : null,
              ),
            ),
            SwitchListTile(
              title: Text('تذكير المرضى قبل الموعد بيوم'.tr),
              subtitle: Text('لمن راسل البوت فقط'.tr),
              value: clinic.reminders == 1,
              onChanged: _admin
                  ? (v) => app.clinic.updateClinic(
                      clinic.id,
                      ClinicsCompanion(reminders: Value(v ? 1 : 0)),
                    )
                  : null,
            ),

            _title(context, 'الحساب'.tr),
            if (_admin)
              ListTile(
                leading: const Icon(Icons.group_add),
                title: Text('إضافة موظف'.tr),
                onTap: () => _addStaff(context),
              ),
            ListTile(
              leading: const Icon(Icons.sync_problem),
              title: Text('تغييرات رفضها السيرفر'.tr),
              onTap: () async {
                final rows = await app.powersync.getAll(
                  'SELECT * FROM sync_errors ORDER BY created_at DESC',
                );
                if (!context.mounted) return;
                await showDialog<void>(
                  context: context,
                  builder: (_) => SimpleDialog(
                    title: Text('أخطاء المزامنة'.tr),
                    children: [
                      if (rows.isEmpty)
                        Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('لا يوجد'.tr),
                        ),
                      for (final r in rows)
                        ListTile(
                          title: Text('${r['table_name']}: ${r['message']}'),
                          subtitle: Text('${r['payload']}'),
                        ),
                    ],
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.logout),
              title: Text('تسجيل الخروج'.tr),
              onTap: () => _signOut(context),
            ),
          ],
        ]),
      ],
    );
  }
}

class _HoursDialog extends StatefulWidget {
  const _HoursDialog({required this.title, required this.initial});
  final String title;
  final DaySchedule initial;
  @override
  State<_HoursDialog> createState() => _HoursDialogState();
}

class _HoursDialogState extends State<_HoursDialog> {
  late bool _off = widget.initial.isOff;
  late int _start = widget.initial.start;
  late int _end = widget.initial.end;

  Widget _time(String label, int value, ValueChanged<int> onPicked) => ListTile(
    title: Text(label),
    trailing: Text(uiTime(value)),
    enabled: !_off,
    onTap: () async {
      final t = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: (value ~/ 60) % 24, minute: value % 60),
      );
      if (t != null) setState(() => onPicked(t.hour * 60 + t.minute));
    },
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SwitchListTile(
          title: Text('إجازة'.tr),
          value: _off,
          onChanged: (v) => setState(() => _off = v),
        ),
        _time('من'.tr, _start, (v) => _start = v),
        _time('إلى'.tr, _end, (v) => _end = v),
        if (_end <= _start)
          Text(
            'وقت النهاية يجب أن يكون بعد البداية'.tr,
            style: TextStyle(color: Colors.red),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text('إلغاء'.tr),
      ),
      FilledButton(
        onPressed: _end <= _start
            ? null
            : () => Navigator.pop(
                context,
                DaySchedule(isOff: _off, start: _start, end: _end),
              ),
        child: Text('حفظ'.tr),
      ),
    ],
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
