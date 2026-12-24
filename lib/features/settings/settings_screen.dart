import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../core/format.dart';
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
            child: const Text('حفظ'),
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
            child: const Text('حفظ'),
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
      builder: (_) => _HoursDialog(title: formatDay(date), initial: current),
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
        title: const Text('إضافة موظف'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('أنشئ الحساب أولاً من Supabase > Authentication.'),
            TextField(
              decoration: const InputDecoration(labelText: 'البريد'),
              onChanged: (v) => email = v,
            ),
            TextField(
              decoration: const InputDecoration(labelText: 'الاسم'),
              onChanged: (v) => name = v,
            ),
            DropdownButtonFormField<String>(
              initialValue: role,
              items: const [
                DropdownMenuItem(value: 'doctor', child: Text('طبيب')),
                DropdownMenuItem(value: 'secretary', child: Text('سكرتارية')),
                DropdownMenuItem(value: 'admin', child: Text('مدير')),
              ],
              onChanged: (v) => role = v!,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('إضافة'),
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
      messenger.showSnackBar(const SnackBar(content: Text('تمت الإضافة')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('تعذرت الإضافة: $e')));
    }
  }

  Future<void> _addDoctor(BuildContext context) async {
    final app = AppScope.of(context);
    var name = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إضافة طبيب'),
        content: TextField(
          decoration: const InputDecoration(labelText: 'اسم الطبيب'),
          onChanged: (v) => name = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('إضافة'),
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
          title: const Text('توجد بيانات لم تُرفع'),
          content: const Text('تسجيل الخروج الآن يحذفها نهائياً.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('حذف والخروج'),
            ),
          ],
        ),
      );
      if (sure != true) return;
    }
    await app.signOut();
  }

  Widget _title(BuildContext context, String t) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
    child: Text(t, style: Theme.of(context).textTheme.titleLarge),
  );

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListView(
      children: [
        _title(context, 'العيادة'),
        ListTile(
          title: const Text('العنوان'),
          subtitle: Text(clinic.address ?? 'غير مسجل'),
          enabled: _admin,
          onTap: () => _text(
            context,
            'العنوان',
            clinic.address,
            (v) => ClinicsCompanion(address: Value(v)),
          ),
        ),
        ListTile(
          title: const Text('هاتف العيادة'),
          subtitle: Text(clinic.phone ?? 'غير مسجل'),
          enabled: _admin,
          onTap: () => _text(
            context,
            'هاتف العيادة',
            clinic.phone,
            (v) => ClinicsCompanion(phone: Value(v)),
          ),
        ),

        _title(context, 'الجلسات'),
        ListTile(
          title: const Text('مدة الجلسة الافتراضية'),
          trailing: Text('${clinic.sessionMin} دقيقة'),
          enabled: _admin,
          onTap: () => _number(
            context,
            'مدة الجلسة',
            clinic.sessionMin,
            5,
            480,
            (v) => ClinicsCompanion(sessionMin: Value(v)),
          ),
        ),
        ListTile(
          title: const Text('الاستراحة بين الجلسات'),
          trailing: Text('${clinic.bufferMin} دقيقة'),
          enabled: _admin,
          onTap: () => _number(
            context,
            'الاستراحة',
            clinic.bufferMin,
            0,
            120,
            (v) => ClinicsCompanion(bufferMin: Value(v)),
          ),
        ),

        _title(context, 'ساعات العمل الأسبوعية'),
        StreamBuilder<List<WorkingHour>>(
          stream: app.clinic.watchHours(doctorId),
          builder: (context, snap) {
            final rows = {
              for (final r in snap.data ?? const <WorkingHour>[]) r.weekday: r,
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
                        title: Text(weekdayNames[wd]!),
                        trailing: Text(
                          s.isOff
                              ? 'إجازة'
                              : '${formatMinutes(s.start)} - ${formatMinutes(s.end)}',
                        ),
                        onTap: () async {
                          final result = await showDialog<DaySchedule>(
                            context: context,
                            builder: (_) => _HoursDialog(
                              title: weekdayNames[wd]!,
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

        _title(context, 'تعديلات أيام محددة'),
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
                    title: Text(formatDay(parseDay(o.day))),
                    subtitle: Text(
                      o.isOff == 1
                          ? 'إجازة'
                          : '${formatMinutes(o.startMin)} - ${formatMinutes(o.endMin)}',
                    ),
                    trailing: IconButton(
                      tooltip: 'إلغاء التعديل',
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
          label: const Text('تعديل / تمديد دوام يوم'),
        ),

        _title(context, 'حقول ملف المريض'),
        StreamBuilder<Set<String>>(
          stream: app.clinic.watchDisabledFields(doctorId),
          builder: (context, snap) => Column(
            children: [
              for (final f in optionalFields.entries)
                SwitchListTile(
                  dense: true,
                  title: Text(f.value),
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
              title: const Text('البوت والربط (اختياري)'),
              subtitle: const Text('تيليجرام، Gemini، واتساب'),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => const BotScreen()),
              ),
            ),
          _title(context, 'النسخ الاحتياطي'),
          const ListTile(
            dense: true,
            title: Text(
              'البيانات على هذا الجهاز فقط. احفظ نسخة خارجه كل أسبوع على الأقل.',
            ),
          ),
          if (_admin) ...[
            ListTile(
              leading: const Icon(Icons.backup),
              title: const Text('حفظ نسخة احتياطية'),
              subtitle: const Text('الملف غير مشفر: احفظه في مكان خاص'),
              onTap: () => exportBackup(app.powersync),
            ),
            ListTile(
              leading: const Icon(Icons.restore),
              title: const Text('استعادة نسخة'),
              onTap: () => pickAndRestore(context, app.powersync),
            ),
            ListTile(
              leading: const Icon(Icons.person_add),
              title: const Text('إضافة طبيب'),
              onTap: () => _addDoctor(context),
            ),
          ],
        ],
        if (AppConfig.isCloud) ...[
          _title(context, 'الرد التلقائي'),
          const ListTile(
            dense: true,
            title: Text(
              'يعمل عند تشغيل سيرفر الرد (مجلد server). وضع AI يلطّف أسلوب البوت فقط.',
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'off', label: Text('متوقف')),
                ButtonSegment(value: 'rules', label: Text('بوت تقليدي')),
                ButtonSegment(value: 'ai', label: Text('ذكاء اصطناعي')),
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
            title: const Text('تذكير المرضى قبل الموعد بيوم'),
            subtitle: const Text('لمن راسل البوت فقط'),
            value: clinic.reminders == 1,
            onChanged: _admin
                ? (v) => app.clinic.updateClinic(
                    clinic.id,
                    ClinicsCompanion(reminders: Value(v ? 1 : 0)),
                  )
                : null,
          ),

          _title(context, 'الحساب'),
          if (_admin)
            ListTile(
              leading: const Icon(Icons.group_add),
              title: const Text('إضافة موظف'),
              onTap: () => _addStaff(context),
            ),
          ListTile(
            leading: const Icon(Icons.sync_problem),
            title: const Text('تغييرات رفضها السيرفر'),
            onTap: () async {
              final rows = await app.powersync.getAll(
                'SELECT * FROM sync_errors ORDER BY created_at DESC',
              );
              if (!context.mounted) return;
              await showDialog<void>(
                context: context,
                builder: (_) => SimpleDialog(
                  title: const Text('أخطاء المزامنة'),
                  children: [
                    if (rows.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('لا يوجد'),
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
            title: const Text('تسجيل الخروج'),
            onTap: () => _signOut(context),
          ),
        ],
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
    trailing: Text(formatMinutes(value)),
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
          title: const Text('إجازة'),
          value: _off,
          onChanged: (v) => setState(() => _off = v),
        ),
        _time('من', _start, (v) => _start = v),
        _time('إلى', _end, (v) => _end = v),
        if (_end <= _start)
          const Text(
            'وقت النهاية يجب أن يكون بعد البداية',
            style: TextStyle(color: Colors.red),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      FilledButton(
        onPressed: _end <= _start
            ? null
            : () => Navigator.pop(
                context,
                DaySchedule(isOff: _off, start: _start, end: _end),
              ),
        child: const Text('حفظ'),
      ),
    ],
  );
}
