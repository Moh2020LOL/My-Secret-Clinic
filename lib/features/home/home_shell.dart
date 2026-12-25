import '../../core/i18n.dart';

import 'package:flutter/material.dart';
import 'package:powersync/powersync.dart' show SyncStatus;

import '../../core/config.dart';
import '../../core/motion.dart';
import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../dashboard/dashboard_screen.dart';
import '../finance/finance_screen.dart';
import '../patients/patients_screen.dart';
import '../reminders/reminders_screen.dart';
import '../settings/settings_screen.dart';
import '../today/today_screen.dart';
import '../week/week_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.me});
  final StaffMember me;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  String? _doctorId;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return StreamBuilder<Clinic?>(
      stream: app.clinic.watchClinic(),
      builder: (context, clinicSnap) => StreamBuilder<List<StaffMember>>(
        stream: app.clinic.watchDoctors(),
        builder: (context, doctorsSnap) {
          final clinic = clinicSnap.data;
          final doctors = doctorsSnap.data ?? const <StaffMember>[];
          if (clinic == null || doctors.isEmpty) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          final ids = doctors.map((d) => d.id).toSet();
          final doctorId = ids.contains(_doctorId)
              ? _doctorId!
              : (ids.contains(widget.me.id) ? widget.me.id : doctors.first.id);

          final entries = <(String, IconData, Widget)>[
            (
              'الرئيسية'.tr,
              Icons.space_dashboard,
              DashboardScreen(
                key: ValueKey('home-$doctorId'),
                clinic: clinic,
                me: widget.me,
                doctorId: doctorId,
              ),
            ),
            (
              'المواعيد'.tr,
              Icons.calendar_month,
              DefaultTabController(
                key: ValueKey('appointments-$doctorId'),
                length: 2,
                child: Column(
                  children: [
                    TabBar(
                      tabs: [
                        Tab(text: 'اليوم'.tr),
                        Tab(text: 'الأسبوع'.tr),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        physics: const NeverScrollableScrollPhysics(),
                        children: [
                          TodayScreen(clinic: clinic, doctorId: doctorId),
                          WeekScreen(clinic: clinic, doctorId: doctorId),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            (
              'المرضى'.tr,
              Icons.people_alt,
              PatientsScreen(clinic: clinic, doctorId: doctorId),
            ),
            if (widget.me.role != 'secretary')
              (
                'المالية'.tr,
                Icons.payments,
                FinanceScreen(
                  clinic: clinic,
                  admin: widget.me.role == 'admin',
                  doctorId: doctorId,
                ),
              ),
            (
              'الإعدادات'.tr,
              Icons.settings,
              SettingsScreen(clinic: clinic, me: widget.me, doctorId: doctorId),
            ),
          ];
          final index = _index < entries.length ? _index : 0;
          final wide = MediaQuery.sizeOf(context).width >= 800;

          return Scaffold(
            appBar: AppBar(
              title: Text(entries[index].$1),
              actions: [
                IconButton(
                  tooltip: 'تذكيرات الغد'.tr,
                  icon: const Icon(Icons.notifications_active),
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => RemindersScreen(
                        clinic: clinic,
                        admin: widget.me.role == 'admin',
                      ),
                    ),
                  ),
                ),
                if (AppConfig.isCloud) const _SyncBadge(),
                if (doctors.length > 1)
                  DropdownButton<String>(
                    value: doctorId,
                    underline: const SizedBox.shrink(),
                    items: [
                      for (final d in doctors)
                        DropdownMenuItem(value: d.id, child: Text(d.fullName)),
                    ],
                    onChanged: (v) => setState(() => _doctorId = v),
                  ),
                const SizedBox(width: 12),
              ],
            ),
            body: Row(
              children: [
                if (wide)
                  NavigationRail(
                    selectedIndex: index,
                    leading: Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.asset('assets/images/icon.png', width: 44),
                      ),
                    ),
                    onDestinationSelected: (i) => setState(() => _index = i),
                    labelType: NavigationRailLabelType.all,
                    destinations: [
                      for (var i = 0; i < entries.length; i++)
                        NavigationRailDestination(
                          icon: Icon(entries[i].$2),
                          label: Text(entries[i].$1),
                        ),
                    ],
                  ),
                Expanded(
                  child: Appear(key: ValueKey(index), child: entries[index].$3),
                ),
              ],
            ),
            bottomNavigationBar: wide
                ? null
                : NavigationBar(
                    selectedIndex: index,
                    onDestinationSelected: (i) => setState(() => _index = i),
                    destinations: [
                      for (var i = 0; i < entries.length; i++)
                        NavigationDestination(
                          icon: Icon(entries[i].$2),
                          label: entries[i].$1,
                        ),
                    ],
                  ),
          );
        },
      ),
    );
  }
}

class _SyncBadge extends StatelessWidget {
  const _SyncBadge();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return StreamBuilder<SyncStatus>(
      stream: app.powersync.statusStream,
      initialData: app.powersync.currentStatus,
      builder: (context, snap) {
        final s = snap.data!;
        final (icon, color, tip) = s.uploadError != null
            ? (
                Icons.sync_problem,
                Colors.orange,
                'تعذر الرفع، ستعاد المحاولة'.tr,
              )
            : s.connected
            ? (Icons.cloud_done, Colors.green, 'متصل ومتزامن'.tr)
            : (
                Icons.cloud_off,
                Colors.grey,
                'بدون اتصال — التغييرات محفوظة محلياً'.tr,
              );
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Tooltip(
            message: tip,
            child: Icon(icon, color: color),
          ),
        );
      },
    );
  }
}
