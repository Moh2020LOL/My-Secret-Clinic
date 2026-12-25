import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n.dart';

/// إعدادات المظهر واللغة، محفوظة على هذا الجهاز.
class UiPrefs extends ChangeNotifier {
  UiPrefs._();
  static final instance = UiPrefs._();

  ThemeMode themeMode = ThemeMode.system;

  Future<void> load() async {
    I18n.load(await rootBundle.loadString('assets/i18n/strings.csv'));
    final p = await SharedPreferences.getInstance();
    themeMode = ThemeMode.values.asNameMap()[p.getString('theme')] ?? themeMode;
    final lang = p.getString('lang');
    if (lang != null && I18n.languages.contains(lang)) I18n.code = lang;
  }

  Future<void> setTheme(ThemeMode mode) async {
    themeMode = mode;
    notifyListeners();
    (await SharedPreferences.getInstance()).setString('theme', mode.name);
  }

  Future<void> setLanguage(String lang) async {
    I18n.code = lang;
    notifyListeners();
    (await SharedPreferences.getInstance()).setString('lang', lang);
  }
}
