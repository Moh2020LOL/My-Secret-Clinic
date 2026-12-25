import '../../core/i18n.dart';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/text_utils.dart';

import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../domain/enums.dart';
import '../booking/booking_dialog.dart';

class AppointmentMenu extends StatelessWidget {
  const AppointmentMenu({
    super.key,
    required this.clinic,
    required this.appointment,
    this.child,
  });
  final Clinic clinic;
  final Appointment appointment;
  final Widget? child;

  Future<void> _remind(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final patient = await AppScope.of(context).patients
        .watchOne(appointment.patientId)
        .first;
    if (patient == null) return;
    final text =
        'تذكير: موعد ${patient.fullName} يوم '
        '${formatDay(parseDay(appointment.day))} الساعة '
        '${formatMinutes(appointment.startMin)} في ${clinic.name}.';
    final opened = await launchUrl(
      Uri.https('wa.me', '/${waNumber(patient.phone, clinic.countryCode)}', {
        'text': text,
      }),
      mode: LaunchMode.externalApplication,
    );
    if (!opened) {
      messenger.showSnackBar(SnackBar(content: Text('تعذر فتح واتساب'.tr)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context).appointments;
    return PopupMenuButton<Object>(
      tooltip: 'خيارات الموعد'.tr,
      onSelected: (v) {
        if (v is AppointmentStatus) {
          repo.setStatus(appointment.id, v);
        } else if (v == 'remind') {
          _remind(context);
        } else if (v == 'accept') {
          repo.acceptAsException(appointment.id);
        } else {
          openBooking(
            context,
            clinic: clinic,
            doctorId: appointment.doctorId,
            existing: appointment,
          );
        }
      },
      itemBuilder: (_) => [
        for (final s in AppointmentStatus.values)
          CheckedPopupMenuItem<Object>(
            value: s,
            checked: appointment.status == s.db,
            child: Text(s.label.tr),
          ),
        const PopupMenuDivider(),
        PopupMenuItem<Object>(value: 'move', child: Text('إعادة جدولة'.tr)),
        if (appointment.status == AppointmentStatus.upcoming.db)
          PopupMenuItem<Object>(
            value: 'remind',
            child: Text('تذكير واتساب'.tr),
          ),
        if (appointment.needsReview == 1)
          PopupMenuItem<Object>(
            value: 'accept',
            child: Text('اعتماد كاستثناء'.tr),
          ),
      ],
      child: child,
    );
  }
}
