import '../../core/i18n.dart';

import 'package:flutter/material.dart';

import '../../core/motion.dart';

import '../../core/format.dart';
import '../../core/text_utils.dart';
import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../data/repositories/appointment_repository.dart';
import '../../domain/enums.dart';
import '../booking/booking_dialog.dart';
import '../patients/patient_details.dart';
import 'appointment_menu.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key, required this.clinic, required this.doctorId});
  final Clinic clinic;
  final String doctorId;
  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  String _query = '';
  AppointmentStatus? _status;
  AppointmentKind? _kind;
  bool? _automatic;
  bool _showFilters = false;

  Widget _chips<T>(
    List<(T, String)> options,
    T? value,
    ValueChanged<T?> onChanged,
  ) => Wrap(
    spacing: 6,
    children: [
      for (final (v, label) in options)
        FilterChip(
          label: Text(label),
          selected: value == v,
          onSelected: (on) => setState(() => onChanged(on ? v : null)),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final today = dayKey(DateTime.now());
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openBooking(
          context,
          clinic: widget.clinic,
          doctorId: widget.doctorId,
        ),
        icon: const Icon(Icons.add),
        label: Text('حجز'.tr),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  uiDay(DateTime.now()),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                TextField(
                  decoration: InputDecoration(
                    labelText: 'بحث بالاسم أو الجوال'.tr,
                    prefixIcon: Icon(Icons.search),
                    suffixIcon: IconButton(
                      tooltip: 'تصفية'.tr,
                      icon: Icon(
                        _showFilters
                            ? Icons.filter_list_off
                            : Icons.filter_list,
                      ),
                      // الإخفاء يلغي التصفية حتى لا تختفي مواعيد دون سبب ظاهر.
                      onPressed: () => setState(() {
                        _showFilters = !_showFilters;
                        if (!_showFilters) {
                          _status = null;
                          _kind = null;
                          _automatic = null;
                        }
                      }),
                    ),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
                const SizedBox(height: 8),
                if (_showFilters) ...[
                  _chips<AppointmentStatus>(
                    [for (final s in AppointmentStatus.values) (s, s.label.tr)],
                    _status,
                    (v) => _status = v,
                  ),
                  Wrap(
                    spacing: 16,
                    children: [
                      _chips<AppointmentKind>(
                        [
                          for (final k in AppointmentKind.values)
                            (k, k.label.tr),
                        ],
                        _kind,
                        (v) => _kind = v,
                      ),
                      _chips<bool>(
                        [(false, 'يدوي'.tr), (true, 'تلقائي'.tr)],
                        _automatic,
                        (v) => _automatic = v,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<List<AppointmentView>>(
              stream: app.appointments.watchRange(
                today,
                today,
                doctorId: widget.doctorId,
              ),
              builder: (context, snap) {
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final items = snap.data!.where((v) {
                  final a = v.appointment;
                  return (_status == null || a.status == _status!.db) &&
                      (_kind == null || a.kind == _kind!.db) &&
                      (_automatic == null ||
                          (a.source != BookingSource.manual.db) ==
                              _automatic) &&
                      matchesPatient(
                        _query,
                        v.patient.fullName,
                        v.patient.phone,
                      );
                }).toList();
                if (items.isEmpty) {
                  return Center(child: Text('لا توجد مواعيد'.tr));
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: items.length,
                  itemBuilder: (context, i) =>
                      Appear(index: i, child: _tile(context, items[i])),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, AppointmentView v) {
    final a = v.appointment;
    final status = AppointmentStatus.fromDb(a.status);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      color: a.needsReview == 1
          ? Theme.of(context).colorScheme.errorContainer
          : null,
      child: ListTile(
        leading: Text(
          uiTime(a.startMin),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        title: Text(v.patient.fullName),
        subtitle: Text(
          [
            '{0} د'.trp([a.durationMin]),
            status.label.tr,
            if (a.kind == AppointmentKind.exception.db) 'استثناء'.tr,
            if (a.needsReview == 1) 'يحتاج مراجعة: تضارب'.tr,
            if (a.chiefComplaint != null) a.chiefComplaint!,
          ].join(' • '),
        ),
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => PatientDetails(
              clinic: widget.clinic,
              doctorId: widget.doctorId,
              patientId: v.patient.id,
            ),
          ),
        ),
        trailing: AppointmentMenu(clinic: widget.clinic, appointment: a),
      ),
    );
  }
}
