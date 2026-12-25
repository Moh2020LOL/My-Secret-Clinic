import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/i18n.dart';
import 'core/prefs.dart';
import 'core/theme.dart';
import 'data/app_services.dart';
import 'features/auth/auth_gate.dart';

Widget _baseApp(Widget home) => ListenableBuilder(
  listenable: UiPrefs.instance,
  builder: (context, _) {
    final code = I18n.code;
    final material = kMaterialSupportedLanguages.contains(code) ? code : 'en';
    return MaterialApp(
      // مفتاح اللغة يعيد بناء كل الشاشات عند تغييرها.
      key: ValueKey(code),
      title: 'My Secret Clinic',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: UiPrefs.instance.themeMode,
      locale: Locale(material),
      supportedLocales: [Locale(material)],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => Directionality(
        textDirection: I18n.isRtl ? TextDirection.rtl : TextDirection.ltr,
        child: child!,
      ),
      home: home,
    );
  },
);

class IyadatiApp extends StatelessWidget {
  const IyadatiApp({super.key, required this.services});
  final AppServices services;

  @override
  Widget build(BuildContext context) =>
      AppScope(services: services, child: _baseApp(const AuthGate()));
}
