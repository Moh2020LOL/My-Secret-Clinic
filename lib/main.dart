import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config.dart';
import 'core/prefs.dart';
import 'data/app_services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // بدون مفاتيح: يعمل التطبيق على هذا الجهاز فقط، دون أي إعداد.
  if (AppConfig.isCloud) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabaseKey,
    );
  }
  await UiPrefs.instance.load();
  final services = await AppServices.open();
  runApp(IyadatiApp(services: services));
}
