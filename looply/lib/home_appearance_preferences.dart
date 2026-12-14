import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

final ValueNotifier<bool> homeSitesVisible = ValueNotifier<bool>(true);

Future<void> loadHomeAppearancePreferences() async {
  final prefs = await SharedPreferences.getInstance();
  homeSitesVisible.value = prefs.getBool('browseit_home_sites_visible') ?? true;
}

Future<void> setHomeSitesVisible(bool value) async {
  homeSitesVisible.value = value;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool('browseit_home_sites_visible', value);
}
