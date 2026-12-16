import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n/translations.dart';
import 'l10n/extra_translations.dart';
import 'l10n/ai_chat_translations.dart';

class AppLanguage {
  const AppLanguage({required this.code, required this.name, required this.nativeName});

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
      context.dependOnInheritedWidgetOfExactType<AppLanguageScope>()?.languageCode;

  static String? read(BuildContext context) {
    final element = context.getElementForInheritedWidgetOfExactType<AppLanguageScope>();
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
    } catch (_) {}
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
    } catch (_) {}
  }
}

final AppLanguageController appLanguageController = AppLanguageController();

String appText(String key, [BuildContext? context]) {
  var languageCode = appLanguageController.value.code;
  if (context != null) {
    try {
      languageCode = AppLanguageScope.watch(context) ?? languageCode;
    } catch (_) {
      // appText também é usado em callbacks; fora da fase de build, faz
      // apenas uma leitura do inherited scope sem registar dependência.
      languageCode = AppLanguageScope.read(context) ?? languageCode;
    }
  }
  final ai = aiChatTranslations[languageCode]?[key];
  if (ai != null && ai.trim().isNotEmpty) return ai;
  final extra = appExtraTranslations[languageCode]?[key];
  if (extra != null && extra.trim().isNotEmpty) return extra;
  final language = appTranslations[languageCode] ?? appTranslations['pt']!;
  final localized = language[key];
  if (localized != null && localized.trim().isNotEmpty) return localized;
  final fallback = appTranslations['en']?[key];
  return (fallback != null && fallback.trim().isNotEmpty) ? fallback : key;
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
