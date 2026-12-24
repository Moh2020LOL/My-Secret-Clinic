import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/theme.dart';
import 'data/app_services.dart';
import 'features/auth/auth_gate.dart';

MaterialApp _baseApp(Widget home) => MaterialApp(
  title: 'My Secret Clinic',
  debugShowCheckedModeBanner: false,
  theme: buildTheme(),
  locale: const Locale('ar'), // يفعّل RTL تلقائياً
  supportedLocales: const [Locale('ar')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: home,
);

class IyadatiApp extends StatelessWidget {
  const IyadatiApp({super.key, required this.services});
  final AppServices services;

  @override
  Widget build(BuildContext context) =>
      AppScope(services: services, child: _baseApp(const AuthGate()));
}
