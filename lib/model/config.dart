import 'package:flutter/cupertino.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Config {
  static String baseUrl = '';

  static Future<void> loadBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    baseUrl = prefs.getString('baseUrl') ?? 'http://192.168.1.10:3000';
    debugPrint('🔄 Base URL updated: $baseUrl');
  }
}

