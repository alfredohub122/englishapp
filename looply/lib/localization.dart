import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n/translations.dart';

class AppLanguage {
  const AppLanguage({
    required this.code,
    required this.name,
    required this.nativeName,
  });

  final String code;
  final String name;
  final String nativeName;

  Locale get locale => Locale(code);
}

const List<AppLanguage> supportedAppLanguages = <AppLanguage>[
  AppLanguage(code: 'pt', name: 'Portuguese', nativeName: 'Português'),
  AppLanguage(code: 'en', name: 'English', nativeName: 'English'),
  AppLanguage(code: 'es', name: 'Spanish', nativeName: 'Español'),
  AppLanguage(code: 'fr', name: 'French', nativeName: 'Français'),
  AppLanguage(code: 'de', name: 'German', nativeName: 'Deutsch'),
  AppLanguage(code: 'it', name: 'Italian', nativeName: 'Italiano'),
  AppLanguage(code: 'ar', name: 'Arabic', nativeName: 'العربية'),
  AppLanguage(code: 'zh', name: 'Chinese', nativeName: '简体中文'),
  AppLanguage(code: 'ja', name: 'Japanese', nativeName: '日本語'),
  AppLanguage(code: 'ru', name: 'Russian', nativeName: 'Русский'),
  AppLanguage(code: 'hi', name: 'Hindi', nativeName: 'हिन्दी'),
  AppLanguage(code: 'tr', name: 'Turkish', nativeName: 'Türkçe'),
];

class AppLanguageScope extends InheritedWidget {
  const AppLanguageScope({
    super.key,
    required this.languageCode,
    required super.child,
  });

  final String languageCode;

  static String? watch(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppLanguageScope>()
          ?.languageCode;

  static String? read(BuildContext context) {
    final element =
        context.getElementForInheritedWidgetOfExactType<AppLanguageScope>();
    final inherited = element?.widget;
    return inherited is AppLanguageScope ? inherited.languageCode : null;
  }

  @override
  bool updateShouldNotify(AppLanguageScope oldWidget) =>
      languageCode != oldWidget.languageCode;
}

class AppLanguageController extends ValueNotifier<AppLanguage> {
  AppLanguageController() : super(supportedAppLanguages.first);

  Future<void> restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('browseit_language') ?? 'pt';
      value = supportedAppLanguages.firstWhere(
        (language) => language.code == saved,
        orElse: () => supportedAppLanguages.first,
      );
    } catch (_) {
      // Retains the current language if preferences are unavailable.
    }
  }

  void select(AppLanguage language) {
    if (value.code == language.code) return;
    value = language;
    unawaited(_persist());
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('browseit_language', value.code);
    } catch (_) {
      // The language remains active for the current session.
    }
  }
}

final AppLanguageController appLanguageController = AppLanguageController();

/// Returns a translated string from the complete locale catalog.
///
/// Pass [context] from a widget build method so the widget registers an
/// inherited dependency and rebuilds when the selected language changes.
/// Calls made outside build methods use the current controller value.
String appText(String key, [BuildContext? context]) {
  var languageCode = appLanguageController.value.code;

  if (context != null) {
    try {
      languageCode = AppLanguageScope.watch(context) ?? languageCode;
    } catch (_) {
      languageCode = AppLanguageScope.read(context) ?? languageCode;
    }
  }

  final localized = appTranslations[languageCode]?[key];
  if (localized != null && localized.trim().isNotEmpty) return localized;

  final english = appTranslations['en']?[key];
  if (english != null && english.trim().isNotEmpty) return english;

  return key;
}

String newsCategoryText(String category, BuildContext context) {
  final key = switch (category) {
    'Para si' => 'for_you',
    'África' => 'africa',
    'Europa' => 'europe',
    'Ásia' => 'asia',
    'Tecnologia' => 'technology',
    'Futebol' => 'football',
    'Política' => 'politics',
    'Sociedade' => 'society',
    _ => category,
  };
  return appText(key, context);
}
