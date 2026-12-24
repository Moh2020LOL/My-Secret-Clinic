import 'package:flutter/material.dart';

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

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context).appointments;
    return PopupMenuButton<Object>(
      tooltip: 'خيارات الموعد',
      onSelected: (v) {
        if (v is AppointmentStatus) {
          repo.setStatus(appointment.id, v);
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
            child: Text(s.label),
          ),
        const PopupMenuDivider(),
        const PopupMenuItem<Object>(value: 'move', child: Text('إعادة جدولة')),
        if (appointment.needsReview == 1)
          const PopupMenuItem<Object>(
            value: 'accept',
            child: Text('اعتماد كاستثناء'),
          ),
      ],
      child: child,
    );
  }
}
