import 'package:shared_preferences/shared_preferences.dart';

class Config {
  static String baseUrl = "http://10.230.26.136:3000/api/phuhuynh-mobile"; // mặc định

  static Future<void> loadBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    baseUrl = prefs.getString('baseUrl') ?? baseUrl;
  }

  static Future<void> saveBaseUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('baseUrl', url);
    baseUrl = url;
  }
}

