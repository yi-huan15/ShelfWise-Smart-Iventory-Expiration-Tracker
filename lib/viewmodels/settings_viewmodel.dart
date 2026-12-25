import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config.dart';

class SettingsViewModel extends ChangeNotifier {
  int alertDays = AppConfig.defaultAlertDays;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    alertDays = prefs.getInt('alert_days') ?? AppConfig.defaultAlertDays;
    notifyListeners();
  }

  Future<void> setAlertDays(int days) async {
    alertDays = days;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('alert_days', days);
  }
}
