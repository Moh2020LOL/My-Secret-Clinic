import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../data/repositories/appointment_repository.dart';
import '../../domain/costing.dart';
import '../../domain/enums.dart';
import '../../domain/scheduling.dart';
import '../booking/booking_dialog.dart';
import '../finance/common.dart';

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
            Text(
              'أهلاً، {0}'.trp([widget.me.fullName]),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(uiDay(today), style: theme.textTheme.bodyMedium),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Stat(Icons.event_note, 'مواعيد اليوم'.tr, '${todays.length}'),
                _Stat(
                  Icons.hourglass_top,
                  'في الانتظار'.tr,
                  '${count(AppointmentStatus.waiting)}',
                ),
                _Stat(
                  Icons.task_alt,
                  'مكتمل'.tr,
                  '${count(AppointmentStatus.completed)}',
                ),
                if (_month != null)
                  FutureBuilder<Report>(
                    future: _month,
                    builder: (context, r) => _Stat(
                      Icons.payments,
                      'إيراد الشهر'.tr,
                      r.hasData
                          ? money(r.data!.revenue, widget.clinic.currency)
                          : '…',
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            FutureBuilder<DaySchedule>(
              future: _schedule,
              builder: (context, s) => s.hasData
                  ? _DayPulse(schedule: s.data!, items: todays)
                  : const SizedBox.shrink(),
            ),
            const SizedBox(height: 12),
            _upcoming(context, todays),
            const SizedBox(height: 12),
            _bars(context, week, today),
          ],
        );
      },
    );
  }

  Widget _upcoming(BuildContext context, List<AppointmentView> todays) {
    final next = todays
        .where((v) => v.appointment.status != AppointmentStatus.completed.db)
        .take(5)
        .toList();
    return _Panel(
      title: 'المواعيد القادمة'.tr,
      action: FilledButton.icon(
        onPressed: () => openBooking(
          context,
          clinic: widget.clinic,
          doctorId: widget.doctorId,
        ),
        icon: const Icon(Icons.add),
        label: Text('حجز'.tr),
      ),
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
                    Container(
                      height: 4 + 80 * counts[i] / top,
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: i == 6 ? 1 : 0.35),
                        borderRadius: BorderRadius.circular(8),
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
  const _Stat(this.icon, this.label, this.value);
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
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
                Text(
                  value,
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
