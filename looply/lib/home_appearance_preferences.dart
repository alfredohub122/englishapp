import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

final ValueNotifier<bool> homeSitesVisible = ValueNotifier<bool>(true);
final ValueNotifier<bool> homeHeaderWallpaperVisible = ValueNotifier<bool>(true);

Future<void> loadHomeAppearancePreferences() async {
  final prefs = await SharedPreferences.getInstance();
  homeSitesVisible.value = prefs.getBool('browseit_home_sites_visible') ?? true;
  homeHeaderWallpaperVisible.value =
      prefs.getBool('browseit_home_header_wallpaper_visible') ?? true;
}

Future<void> setHomeSitesVisible(bool value) async {
  homeSitesVisible.value = value;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool('browseit_home_sites_visible', value);
}

Future<void> setHomeHeaderWallpaperVisible(bool value) async {
  homeHeaderWallpaperVisible.value = value;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool('browseit_home_header_wallpaper_visible', value);
}
