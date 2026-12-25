import '../../core/i18n.dart';

import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../data/repositories/appointment_repository.dart';
import '../../data/repositories/clinic_repository.dart';
import '../../domain/enums.dart';
import '../../domain/scheduling.dart';
import '../booking/booking_dialog.dart';
import '../today/appointment_menu.dart';

const _pxPerMin = 2.0;
const _headerHeight = 44.0;
const _axisWidth = 72.0;

class WeekScreen extends StatefulWidget {
  const WeekScreen({super.key, required this.clinic, required this.doctorId});
  final Clinic clinic;
  final String doctorId;
  @override
  State<WeekScreen> createState() => _WeekScreenState();
}

class _WeekScreenState extends State<WeekScreen> {
  DateTime _weekStart = startOfWeek(DateTime.now());

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final days = [for (var i = 0; i < 7; i++) addDays(_weekStart, i)];
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openBooking(
          context,
          clinic: widget.clinic,
          doctorId: widget.doctorId,
          exception: true,
        ),
        icon: const Icon(Icons.priority_high),
        label: Text('موعد استثنائي'.tr),
      ),
      body: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'الأسبوع السابق'.tr,
                icon: const Icon(Icons.arrow_back),
                onPressed: () =>
                    setState(() => _weekStart = addDays(_weekStart, -7)),
              ),
              Text(
                '${uiDay(days.first)} — ${days.last.day}/${days.last.month}',
              ),
              IconButton(
                tooltip: 'الأسبوع التالي'.tr,
                icon: const Icon(Icons.arrow_forward),
                onPressed: () =>
                    setState(() => _weekStart = addDays(_weekStart, 7)),
              ),
            ],
          ),
          Expanded(
            child: StreamBuilder<List<WorkingHour>>(
              stream: app.clinic.watchHours(widget.doctorId),
              builder: (context, hours) => StreamBuilder<List<DayOverride>>(
                stream: app.clinic.watchOverrides(widget.doctorId),
                builder: (context, overrides) =>
                    StreamBuilder<List<AppointmentView>>(
                      stream: app.appointments.watchRange(
                        dayKey(days.first),
                        dayKey(days.last),
                        doctorId: widget.doctorId,
                      ),
                      builder: (context, appts) {
                        if (!hours.hasData ||
                            !overrides.hasData ||
                            !appts.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        return _grid(
                          days,
                          hours.data!,
                          overrides.data!,
                          appts.data!,
                        );
                      },
                    ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  DaySchedule _schedule(
    DateTime d,
    List<WorkingHour> hours,
    List<DayOverride> overrides,
  ) {
    DaySchedule? weekly, override;
    for (final w in hours) {
      if (w.weekday == d.weekday) {
        weekly = ClinicRepository.toSchedule(w.isOff, w.startMin, w.endMin);
      }
    }
    for (final o in overrides) {
      if (o.day == dayKey(d)) {
        override = ClinicRepository.toSchedule(o.isOff, o.startMin, o.endMin);
      }
    }
    return effectiveSchedule(weekly: weekly, override: override);
  }

  Widget _grid(
    List<DateTime> days,
    List<WorkingHour> hours,
    List<DayOverride> overrides,
    List<AppointmentView> all,
  ) {
    final schedules = [for (final d in days) _schedule(d, hours, overrides)];
    final active = all
        .where((v) => v.appointment.status != AppointmentStatus.cancelled.db)
        .toList();

    var first = 9 * 60, last = 17 * 60;
    for (final s in schedules.where((s) => !s.isOff)) {
      first = min(first, s.start);
      last = max(last, s.end);
    }
    for (final v in active) {
      first = min(first, v.appointment.startMin);
      last = max(last, v.appointment.startMin + v.appointment.durationMin);
    }
    first = first ~/ 60 * 60;
    last = min(24 * 60, (last + 59) ~/ 60 * 60);
    final height = (last - first) * _pxPerMin;

    return LayoutBuilder(
      builder: (context, box) {
        final column = max(130.0, (box.maxWidth - _axisWidth) / 7);
        return SingleChildScrollView(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: _axisWidth,
                  height: height + _headerHeight,
                  child: Stack(
                    children: [
                      for (var m = first; m < last; m += 60)
                        Positioned(
                          top: _headerHeight + (m - first) * _pxPerMin,
                          right: 4,
                          child: Text(
                            uiTime(m),
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                    ],
                  ),
                ),
                for (var i = 0; i < 7; i++)
                  _dayColumn(
                    days[i],
                    schedules[i],
                    active
                        .where((v) => v.appointment.day == dayKey(days[i]))
                        .toList(),
                    first,
                    height,
                    column,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _block(int start, int duration, int first, Widget child) => Positioned(
    top: (start - first) * _pxPerMin,
    height: duration * _pxPerMin,
    left: 2,
    right: 2,
    child: child,
  );

  Widget _dayColumn(
    DateTime date,
    DaySchedule s,
    List<AppointmentView> appts,
    int first,
    double height,
    double width,
  ) {
    final buffer = widget.clinic.bufferMin;
    final slots = availableSlots(
      day: s,
      busy: [
        for (final v in appts)
          Busy(v.appointment.startMin, v.appointment.durationMin),
      ],
      duration: widget.clinic.sessionMin,
      buffer: buffer,
    );
    return SizedBox(
      width: width,
      child: Column(
        children: [
          SizedBox(
            height: _headerHeight,
            child: Center(
              child: Text(
                '${weekdayNames[date.weekday]!.tr} ${date.day}/${date.month}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          Container(
            height: height,
            decoration: BoxDecoration(
              color: Colors.grey.shade300, // خارج الدوام
              border: Border.all(color: Colors.white),
            ),
            child: Stack(
              children: [
                if (!s.isOff)
                  _block(
                    s.start,
                    s.end - s.start,
                    first,
                    const ColoredBox(color: Colors.white),
                  ),
                // الأوقات المتاحة
                for (final m in slots)
                  _block(
                    m,
                    widget.clinic.sessionMin,
                    first,
                    InkWell(
                      onTap: () => openBooking(
                        context,
                        clinic: widget.clinic,
                        doctorId: widget.doctorId,
                        date: date,
                        start: m,
                      ),
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.teal.shade100),
                        ),
                        child: Text(
                          uiTime(m),
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.teal.shade700,
                          ),
                        ),
                      ),
                    ),
                  ),
                // الاستراحة بعد كل موعد
                if (buffer > 0)
                  for (final v in appts)
                    _block(
                      v.appointment.startMin + v.appointment.durationMin,
                      buffer,
                      first,
                      ColoredBox(
                        color: Colors.amber.shade100,
                        child: Center(
                          child: Text(
                            'استراحة'.tr,
                            style: TextStyle(fontSize: 9),
                          ),
                        ),
                      ),
                    ),
                for (final v in appts)
                  _block(
                    v.appointment.startMin,
                    v.appointment.durationMin,
                    first,
                    AppointmentMenu(
                      clinic: widget.clinic,
                      appointment: v.appointment,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        color: v.appointment.needsReview == 1
                            ? Colors.red.shade200
                            : v.appointment.kind == AppointmentKind.exception.db
                            ? Colors.orange.shade200
                            : Colors.teal.shade200,
                        child: Text(
                          '${uiTime(v.appointment.startMin)} ${v.patient.fullName}',
                          overflow: TextOverflow.fade,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
