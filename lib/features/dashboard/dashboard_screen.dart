import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../data/repositories/appointment_repository.dart';
import '../../domain/costing.dart';
import '../../domain/enums.dart';
import '../../domain/scheduling.dart';
import '../booking/booking_dialog.dart';
import '../finance/common.dart';
import '../patients/patient_form.dart';
import '../reports/reports.dart';
import '../../core/text_utils.dart';

/// لوحة اليوم: ترحيب، أرقام سريعة، «نبض اليوم»، المواعيد القادمة، آخر 7 أيام.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.clinic,
    required this.me,
    required this.doctorId,
  });
  final Clinic clinic;
  final StaffMember me;
  final String doctorId;
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Stream<List<AppointmentView>>? _week;
  Future<DaySchedule>? _schedule;
  Future<Report>? _month;
  DateTime? _day;

  void _load(AppServices app) {
    final today = dateOnly(DateTime.now());
    if (_day == today) return;
    _day = today;
    _week = app.appointments.watchRange(
      dayKey(addDays(today, -6)),
      dayKey(today),
      doctorId: widget.doctorId,
    );
    _schedule = app.clinic.scheduleFor(widget.doctorId, today, dayKey(today));
    // الإيرادات تخص العيادة كلها، فتظهر للمدير فقط.
    if (widget.me.role == 'admin') {
      _month = app.finance.report(
        dayKey(DateTime(today.year, today.month)),
        dayKey(today),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    _load(AppScope.of(context));
    final today = _day!;
    final theme = Theme.of(context);
    return StreamBuilder<List<AppointmentView>>(
      stream: _week,
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final week = snap.data!
            .where(
              (v) => v.appointment.status != AppointmentStatus.cancelled.db,
            )
            .toList();
        final todays = week
            .where((v) => v.appointment.day == dayKey(today))
            .toList();
        int count(AppointmentStatus s) =>
            todays.where((v) => v.appointment.status == s.db).length;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Appear(
              child: _Hero(
                name: widget.me.fullName,
                date: uiDay(today),
                done: count(AppointmentStatus.completed),
                total: todays.length,
              ),
            ),
            const SizedBox(height: 16),
            Appear(index: 1, child: _actions(context)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Stat(
                  Icons.event_note,
                  'مواعيد اليوم'.tr,
                  todays.length.toDouble(),
                  index: 2,
                ),
                _Stat(
                  Icons.hourglass_top,
                  'في الانتظار'.tr,
                  count(AppointmentStatus.waiting).toDouble(),
                  index: 3,
                ),
                _Stat(
                  Icons.task_alt,
                  'مكتمل'.tr,
                  count(AppointmentStatus.completed).toDouble(),
                  index: 4,
                ),
                if (_month != null)
                  FutureBuilder<Report>(
                    future: _month,
                    builder: (context, r) => _Stat(
                      Icons.payments,
                      'إيراد الشهر'.tr,
                      r.data?.revenue ?? 0,
                      index: 5,
                      format: (v) => money(v, widget.clinic.currency),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            FutureBuilder<DaySchedule>(
              future: _schedule,
              builder: (context, s) => s.hasData
                  ? Appear(
                      index: 2,
                      child: _DayPulse(schedule: s.data!, items: todays),
                    )
                  : const SizedBox.shrink(),
            ),
            const SizedBox(height: 12),
            Appear(index: 3, child: _upcoming(context, todays)),
            const SizedBox(height: 12),
            Appear(index: 4, child: _bars(context, week, today)),
          ],
        );
      },
    );
  }

  /// أهم ثلاث مهام بلمسة واحدة.
  Widget _actions(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      Pressable(
        child: FilledButton.icon(
          onPressed: () => openBooking(
            context,
            clinic: widget.clinic,
            doctorId: widget.doctorId,
          ),
          icon: const Icon(Icons.event),
          label: Text('حجز موعد'.tr),
        ),
      ),
      Pressable(
        child: FilledButton.tonalIcon(
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) =>
                  PatientForm(clinic: widget.clinic, doctorId: widget.doctorId),
            ),
          ),
          icon: const Icon(Icons.person_add),
          label: Text('مريض جديد'.tr),
        ),
      ),
      if (widget.me.role != 'secretary')
        Pressable(
          child: FilledButton.tonalIcon(
            onPressed: () => _newReport(context),
            icon: const Icon(Icons.note_add),
            label: Text('تقرير طبي جديد'.tr),
          ),
        ),
    ],
  );

  Future<void> _newReport(BuildContext context) async {
    final navigator = Navigator.of(context);
    final patient = await showDialog<Patient>(
      context: context,
      builder: (_) => const _PatientPicker(),
    );
    if (patient == null) return;
    await navigator.push<void>(
      MaterialPageRoute(
        builder: (_) => PickLayoutScreen(
          clinic: widget.clinic,
          doctorId: widget.doctorId,
          patient: patient,
        ),
      ),
    );
  }

  Widget _upcoming(BuildContext context, List<AppointmentView> todays) {
    final next = todays
        .where((v) => v.appointment.status != AppointmentStatus.completed.db)
        .take(5)
        .toList();
    return _Panel(
      title: 'المواعيد القادمة'.tr,
      child: next.isEmpty
          ? Text('لا توجد مواعيد'.tr)
          : Column(
              children: [
                for (final v in next)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Chip(label: Text(uiTime(v.appointment.startMin))),
                    title: Text(v.patient.fullName),
                    subtitle: Text(
                      AppointmentStatus.fromDb(v.appointment.status).label.tr,
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _bars(
    BuildContext context,
    List<AppointmentView> week,
    DateTime today,
  ) {
    final days = [for (var i = 6; i >= 0; i--) addDays(today, -i)];
    final counts = [
      for (final d in days)
        week.where((v) => v.appointment.day == dayKey(d)).length,
    ];
    final top = counts.fold(1, (a, b) => b > a ? b : a);
    final color = Theme.of(context).colorScheme.primary;
    return _Panel(
      title: 'آخر 7 أيام'.tr,
      child: SizedBox(
        height: 140,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < days.length; i++)
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text('${counts[i]}'),
                    const SizedBox(height: 4),
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: counts[i] / top),
                      duration: motion(context, 600 + i * 90),
                      curve: Curves.easeOutBack,
                      builder: (context, v, _) => Container(
                        height: math.max(4.0, 4 + 80 * v),
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              color.withValues(alpha: i == 6 ? 0.7 : 0.2),
                              color.withValues(alpha: i == 6 ? 1 : 0.45),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${days[i].day}/${days[i].month}',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(
    this.icon,
    this.label,
    this.value, {
    required this.index,
    this.format = _whole,
  });
  final IconData icon;
  final String label;
  final double value;
  final int index;
  final String Function(double) format;

  static String _whole(double v) => '${v.round()}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Appear(
      index: index,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                backgroundColor: theme.colorScheme.primaryContainer,
                child: Icon(icon, color: theme.colorScheme.onPrimaryContainer),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CountUp(
                    value: value,
                    format: format,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(label, style: theme.textTheme.labelMedium),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ترحيب بخلفية متدرجة وحلقة إنجاز مواعيد اليوم.
class _Hero extends StatelessWidget {
  const _Hero({
    required this.name,
    required this.date,
    required this.done,
    required this.total,
  });
  final String name;
  final String date;
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final greeting = DateTime.now().hour < 12
        ? 'صباح الخير، {0}'
        : 'مساء الخير، {0}';
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xFF0B5F68), clinicTeal, Color(0xFF17A398)],
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  greeting.trp([name]),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(date, style: const TextStyle(color: Colors.white70)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: total == 0 ? 0 : done / total),
            duration: motion(context, 1100),
            curve: Curves.easeInOutCubic,
            builder: (context, v, _) => SizedBox.square(
              dimension: 72,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: v,
                      strokeWidth: 8,
                      strokeCap: StrokeCap.round,
                      color: Colors.white,
                      backgroundColor: Colors.white24,
                    ),
                  ),
                  Text(
                    '$done/$total',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child, this.action});
  final String title;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              ?action,
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    ),
  );
}

/// «نبض اليوم»: شريط ساعات الدوام، والأجزاء الغامقة محجوزة.
class _DayPulse extends StatelessWidget {
  const _DayPulse({required this.schedule, required this.items});
  final DaySchedule schedule;
  final List<AppointmentView> items;

  @override
  Widget build(BuildContext context) {
    final span = schedule.end - schedule.start;
    if (schedule.isOff || span <= 0) {
      return _Panel(title: 'نبض اليوم'.tr, child: Text('اليوم إجازة'.tr));
    }
    final colors = Theme.of(context).colorScheme;
    final time = TimeOfDay.now();
    final now = time.hour * 60 + time.minute;
    return _Panel(
      title: 'نبض اليوم'.tr,
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              height: 28,
              child: LayoutBuilder(
                builder: (context, box) => Stack(
                  children: [
                    Positioned.fill(
                      child: ColoredBox(color: colors.primaryContainer),
                    ),
                    for (final v in items)
                      _block(v, span, box.maxWidth, colors),
                    if (now >= schedule.start && now <= schedule.end)
                      PositionedDirectional(
                        // النقطة عرضها 12.
                        start:
                            ((now - schedule.start) / span * box.maxWidth - 6)
                                .clamp(0.0, math.max(0.0, box.maxWidth - 12)),
                        top: 8,
                        child: PulseDot(color: colors.tertiary),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(uiTime(schedule.start)),
              Text(uiTime(schedule.end)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _block(AppointmentView v, int span, double width, ColorScheme colors) {
    final a = v.appointment;
    final from = ((a.startMin - schedule.start) / span).clamp(0.0, 1.0);
    final to = ((a.startMin + a.durationMin - schedule.start) / span).clamp(
      0.0,
      1.0,
    );
    // start يتبع اتجاه اللغة: يمين للعربية ويسار للإنجليزية.
    return PositionedDirectional(
      start: from * width,
      width: (to - from) * width,
      top: 0,
      bottom: 0,
      child: Tooltip(
        message: '${uiTime(a.startMin)} ${v.patient.fullName}',
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 1),
          color: colors.primary,
        ),
      ),
    );
  }
}

class _PatientPicker extends StatefulWidget {
  const _PatientPicker();
  @override
  State<_PatientPicker> createState() => _PatientPickerState();
}

class _PatientPickerState extends State<_PatientPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) => Dialog(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420, maxHeight: 520),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'ابحث بالاسم أو رقم الجوال'.tr,
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            Expanded(
              child: StreamBuilder<List<Patient>>(
                stream: AppScope.of(context).patients.watchAll(),
                builder: (context, snap) => ListView(
                  children: [
                    for (final p in snap.data ?? const <Patient>[])
                      if (matchesPatient(_query, p.fullName, p.phone))
                        ListTile(
                          title: Text(p.fullName),
                          subtitle: Text(p.phone),
                          onTap: () => Navigator.pop(context, p),
                        ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
