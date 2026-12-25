import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config.dart';
import 'bot/telegram_bot.dart';

import 'file_store.dart';
import 'local/connector.dart';
import 'local/database.dart';
import 'local/powersync_schema.dart';
import 'repositories/appointment_repository.dart';
import 'repositories/clinic_repository.dart';
import 'repositories/finance_repository.dart';
import 'repositories/patient_repository.dart';
import 'repositories/report_repository.dart';

class AppServices {
  AppServices._(this.powersync, this.db)
    : files = FileStore(powersync),
      clinic = ClinicRepository(db),
      patients = PatientRepository(db),
      appointments = AppointmentRepository(db),
      finance = FinanceRepository(db),
      reports = ReportRepository(db);

  final PowerSyncDatabase powersync;
  final AppDatabase db;
  final FileStore files;
  final ClinicRepository clinic;
  final PatientRepository patients;
  final AppointmentRepository appointments;
  final FinanceRepository finance;
  final ReportRepository reports;
  late final TelegramBot bot = TelegramBot(this);

  /// للنمط السحابي فقط.
  SupabaseClient get supabase => Supabase.instance.client;

  static const localUserId = 'local';

  String get userId =>
      AppConfig.isCloud ? supabase.auth.currentUser?.id ?? '' : localUserId;

  static Future<AppServices> open() async {
    final path = kIsWeb
        ? 'iyadati.db'
        : p.join((await getApplicationSupportDirectory()).path, 'iyadati.db');
    final powersync = PowerSyncDatabase(schema: powersyncSchema, path: path);
    await powersync.initialize();
    final services = AppServices._(powersync, AppDatabase(powersync));
    if (AppConfig.isCloud) {
      services._watchAuth();
    } else {
      unawaited(services.bot.reload());
    }
    return services;
  }

  bool _connected = false;

  void _watchAuth() {
    void apply() {
      final signedIn = supabase.auth.currentSession != null;
      if (signedIn && !_connected) {
        _connected = true;
        powersync.connect(connector: SupabaseConnector());
        files.start();
      } else if (!signedIn && _connected) {
        _connected = false;
        files.stop();
        unawaited(powersync.disconnect());
      }
    }

    supabase.auth.onAuthStateChange.listen((_) => apply(), onError: (_) {});
    apply();
  }

  /// هل توجد بيانات لم تصل للسيرفر بعد؟
  Future<bool> hasPendingChanges() async {
    final queue = await powersync.getUploadQueueStats();
    return queue.count > 0 || await files.pendingUploads() > 0;
  }

  /// يمسح كل البيانات المحلية ثم يسجل الخروج.
  Future<void> signOut() async {
    files.stop();
    _connected = false;
    await powersync.disconnectAndClear();
    await supabase.auth.signOut();
  }
}

class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.services, required super.child});
  final AppServices services;

  static AppServices of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.services;

  @override
  bool updateShouldNotify(AppScope oldWidget) => services != oldWidget.services;
}
