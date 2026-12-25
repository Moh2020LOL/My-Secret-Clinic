import '../../core/i18n.dart';

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/text_utils.dart';
import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../domain/enums.dart';
import '../../domain/scheduling.dart';
import '../patients/patient_form.dart';

/// حجز جديد، أو إعادة جدولة عند تمرير [existing].
Future<void> openBooking(
  BuildContext context, {
  required Clinic clinic,
  required String doctorId,
  DateTime? date,
  int? start,
  bool exception = false,
  Appointment? existing,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => BookingScreen(
      clinic: clinic,
      doctorId: doctorId,
      date: date,
      start: start,
      exception: exception,
      existing: existing,
    ),
  ),
);

class BookingScreen extends StatefulWidget {
  const BookingScreen({
    super.key,
    required this.clinic,
    required this.doctorId,
    this.date,
    this.start,
    this.exception = false,
    this.existing,
  });
  final Clinic clinic;
  final String doctorId;
  final DateTime? date;
  final int? start;
  final bool exception;
  final Appointment? existing;

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  late DateTime _date;
  late int _duration;
  late bool _exception;
  int? _start;
  Patient? _patient;
  DaySchedule? _day;
  List<Busy> _busy = const [];
  bool _saving = false;
  final _complaint = TextEditingController();

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _date = e != null
        ? parseDay(e.day)
        : dateOnly(widget.date ?? DateTime.now());
    _duration = e?.durationMin ?? widget.clinic.sessionMin;
    _start = e?.startMin ?? widget.start;
    _exception = e != null
        ? e.kind == AppointmentKind.exception.db
        : widget.exception;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _complaint.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final app = AppScope.of(context);
    final date = _date;
    final day = await app.clinic.scheduleFor(
      widget.doctorId,
      date,
      dayKey(date),
    );
    final busy = await app.appointments.busyOn(widget.doctorId, dayKey(date));
    if (!mounted || date != _date) return;
    setState(() {
      _day = day;
      _busy = busy;
    });
  }

  Set<SlotProblem> _problems(DaySchedule day, List<Busy> busy) => validateSlot(
    day: day,
    busy: busy,
    start: _start!,
    duration: _duration,
    buffer: widget.clinic.bufferMin,
    ignoreId: widget.existing?.id,
  );

  Future<void> _save() async {
    if (_saving || _start == null || (!_isEdit && _patient == null)) return;
    setState(() => _saving = true);
    final app = AppScope.of(context);
    // إعادة القراءة قبل الحفظ: قد تصل حجوزات أثناء فتح الشاشة.
    await _load();
    if (!mounted) return;
    if (!_exception && _problems(_day!, _busy).isNotEmpty) {
      setState(() => _saving = false);
      return;
    }
    final kind = _exception
        ? AppointmentKind.exception
        : AppointmentKind.normal;
    if (_isEdit) {
      await app.appointments.reschedule(
        widget.existing!.id,
        dayKey(_date),
        _start!,
        _duration,
        kind,
      );
    } else {
      await app.appointments.create(
        clinicId: widget.clinic.id,
        doctorId: widget.doctorId,
        patientId: _patient!.id,
        day: dayKey(_date),
        start: _start!,
        duration: _duration,
        kind: kind,
        complaint: _complaint.text.trim().isEmpty
            ? null
            : _complaint.text.trim(),
      );
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      _date = picked;
      _day = null;
      _start = null;
    });
    await _load();
  }

  Future<void> _pickTime() async {
    final initial = _start ?? _day?.start ?? 540;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: (initial ~/ 60) % 24, minute: initial % 60),
    );
    if (t != null) setState(() => _start = t.hour * 60 + t.minute);
  }

  @override
  Widget build(BuildContext context) {
    final day = _day;
    final slots = day == null
        ? const <int>[]
        : availableSlots(
            day: day,
            busy: _busy,
            duration: _duration,
            buffer: widget.clinic.bufferMin,
            ignoreId: widget.existing?.id,
          );
    final problems = day == null || _start == null
        ? <SlotProblem>{}
        : _problems(day, _busy);
    final canSave =
        day != null &&
        _start != null &&
        (_isEdit || _patient != null) &&
        (_exception || problems.isEmpty) &&
        !_saving;

    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'إعادة جدولة'.tr : 'حجز موعد'.tr)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!_isEdit) ...[
            _PatientPicker(
              clinic: widget.clinic,
              doctorId: widget.doctorId,
              selected: _patient,
              onSelected: (p) => setState(() => _patient = p),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _complaint,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: 'الشكوى الأساسية'.tr,
                prefixIcon: Icon(Icons.medical_information),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.event),
                label: Text(uiDay(_date)),
              ),
              DropdownButton<int>(
                value: _duration,
                items: [
                  for (final m in {
                    10,
                    15,
                    20,
                    30,
                    45,
                    60,
                    90,
                    _duration,
                  }.toList()..sort())
                    DropdownMenuItem(
                      value: m,
                      child: Text('{0} دقيقة'.trp([m])),
                    ),
                ],
                onChanged: (v) => setState(() => _duration = v!),
              ),
            ],
          ),
          SwitchListTile(
            title: Text('موعد استثنائي'.tr),
            subtitle: Text(
              'يسمح بالحجز خارج الدوام أو في الاستراحة أو فوق موعد آخر'.tr,
            ),
            value: _exception,
            onChanged: (v) => setState(() => _exception = v),
          ),
          Text('الأوقات المتاحة'.tr),
          const SizedBox(height: 8),
          if (day == null)
            const LinearProgressIndicator()
          else if (slots.isEmpty)
            Text('لا توجد أوقات متاحة في هذا اليوم.'.tr)
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in slots)
                  ChoiceChip(
                    label: Text(uiTime(s)),
                    selected: _start == s,
                    onSelected: (_) => setState(() => _start = s),
                  ),
              ],
            ),
          if (_exception)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: _pickTime,
                icon: const Icon(Icons.more_time),
                label: Text('اختيار أي وقت'.tr),
              ),
            ),
          if (_start != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('الوقت المختار: {0}'.trp([uiTime(_start!)])),
            ),
          if (problems.isNotEmpty)
            Card(
              color: _exception ? Colors.orange.shade50 : Colors.red.shade50,
              child: ListTile(
                leading: const Icon(Icons.warning_amber),
                title: Text(problems.map((p) => p.message.tr).join('، '.tr)),
                subtitle: Text(
                  _exception
                      ? 'سيُحفظ كموعد استثنائي.'.tr
                      : 'فعّل «موعد استثنائي» للمتابعة.'.tr,
                ),
              ),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: canSave ? _save : null,
            child: Text('حفظ'.tr),
          ),
        ],
      ),
    );
  }
}

class _PatientPicker extends StatefulWidget {
  const _PatientPicker({
    required this.clinic,
    required this.doctorId,
    required this.selected,
    required this.onSelected,
  });
  final Clinic clinic;
  final String doctorId;
  final Patient? selected;
  final ValueChanged<Patient?> onSelected;

  @override
  State<_PatientPicker> createState() => _PatientPickerState();
}

class _PatientPickerState extends State<_PatientPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final selected = widget.selected;
    if (selected != null) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.person),
          title: Text(selected.fullName),
          subtitle: Text(selected.phone),
          trailing: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => widget.onSelected(null),
          ),
        ),
      );
    }
    return Column(
      children: [
        TextField(
          decoration: InputDecoration(
            labelText: 'ابحث بالاسم أو رقم الجوال'.tr,
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (v) => setState(() => _query = v),
        ),
        StreamBuilder<List<Patient>>(
          stream: app.patients.watchAll(),
          builder: (context, snap) {
            final matches = _query.trim().isEmpty
                ? const <Patient>[]
                : (snap.data ?? const <Patient>[])
                      .where((p) => matchesPatient(_query, p.fullName, p.phone))
                      .take(6)
                      .toList();
            return Column(
              children: [
                for (final p in matches)
                  ListTile(
                    title: Text(p.fullName),
                    subtitle: Text(p.phone),
                    onTap: () => widget.onSelected(p),
                  ),
              ],
            );
          },
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            icon: const Icon(Icons.person_add),
            label: Text('مريض جديد'.tr),
            onPressed: () async {
              final created = await Navigator.of(context).push<Patient>(
                MaterialPageRoute(
                  builder: (_) => PatientForm(
                    clinic: widget.clinic,
                    doctorId: widget.doctorId,
                  ),
                ),
              );
              if (created != null) widget.onSelected(created);
            },
          ),
        ),
      ],
    );
  }
}
