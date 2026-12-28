import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' as flutter_widgets show LocalizationsDelegate;
import 'package:flutter_localizations/flutter_localizations.dart' as flutter_localizations;

import '../../core/diagnostics/diagnostics_service.dart';
import '../../core/localization/app_localization.dart';
import '../../core/models/app_models.dart';
import '../../core/notifications/notification_service.dart';
import '../../core/platform/system_ui_mode.dart';
import '../../core/theme/app_theme.dart';
import '../../features/auth/data/auth_service.dart';
import '../../features/browser/data/browser_library.dart';
import '../../features/settings/presentation/error_reports_screen.dart';
import '../../shared/widgets/material_symbols.dart';
import '../navigation/page_transitions.dart';
import '../shell/browseit_shell.dart';

/// Navigator raiz da aplicação, partilhado por rotas globais do BrowseIt.
final GlobalKey<NavigatorState> browseItNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  DiagnosticsService.installFlutterHandlers();
  await applyBrowseItSystemUiMode();

  DiagnosticReport? startupCrash = await DiagnosticsService.consumePendingStartupCrash();

  // Apenas os dados necessários para a primeira composição são aguardados.
  // Histórico, favoritos, downloads e caches são restaurados após o primeiro
  // frame para que nenhum armazenamento secundário prolongue o splash.
  try {
    await themeController.restore();
  } catch (error, stackTrace) {
    await DiagnosticsService.record(
      area: 'startup',
      title: 'Falha ao restaurar o tema no arranque',
      error: error,
      stackTrace: stackTrace,
      isCrash: false,
    );
    startupCrash ??= await DiagnosticsService.consumePendingStartupCrash();
  }
  await Future.wait<void>(<Future<void>>[
    appLanguageController.restore(),
    tabsController.restore(),
    authController.restore(),
  ].map(_safeStartupRestore));

  runApp(LooplyApp(startupCrash: startupCrash));
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(BrowseItNotifications.requestPermission());
  });

  // Restaura os restantes dados em paralelo sem bloquear a apresentação.
  unawaited(Future.wait<void>(<Future<void>>[
    activityController.restore(),
    searchHistoryController.restore(),
    customSitesController.restore(),
    activeSearchEngine.restore(),
    restoreRuntimeSettings(),
    AdBlockStats.instance.restore(),
    browserFaviconCache.restore(),
    bookmarksController.restore(),
    downloadsController.restore(),
  ].map(_safeStartupRestore)));
}

Future<void> _safeStartupRestore(Future<void> restore) async {
  try {
    await restore;
  } catch (error, stackTrace) {
    // Uma preferência danificada não bloqueia o arranque, mas deixa um
    // registo consultável no ecrã de diagnóstico.
    await DiagnosticsService.record(
      area: 'startup',
      title: 'Falha ao restaurar dados do BrowseIt',
      error: error,
      stackTrace: stackTrace,
    );
  }
}


class LooplyApp extends StatelessWidget {
  const LooplyApp({super.key, this.startupCrash});

  final DiagnosticReport? startupCrash;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppLanguage>(
      valueListenable: appLanguageController,
      builder: (context, language, _) => ValueListenableBuilder<ThemeMode>(
        valueListenable: themeController,
        builder: (context, mode, __) => ValueListenableBuilder<bool>(
          valueListenable: themeController.pureDark,
          builder: (context, pureBlack, ___) => MaterialApp(
            navigatorKey: browseItNavigatorKey,
            title: 'BrowseIt',
            debugShowCheckedModeBanner: false,
            builder: (context, child) => M3ETheme(
              // Converte o ColorScheme ativo do Looply (claro, escuro ou AMOLED)
              // para os tokens próprios dos componentes Material 3 Expressive.
              data: buildM3EThemeDefaults(
                colorScheme: M3EColorScheme.fromColorScheme(
                  Theme.of(context).colorScheme,
                ),
              ),
              child: MaterialUiCompatibilityBridge(
                // Compatibilidade para dependências antigas que ainda
                // importam package:flutter/material.dart.
                child: Directionality(
                  textDirection: language.code == 'ar' ? TextDirection.rtl : TextDirection.ltr,
                  child: Builder(
                    builder: (overlayContext) {
                      final activeTheme = Theme.of(overlayContext);
                      final dark = activeTheme.brightness == Brightness.dark;
                      final systemBackground = pageBg(overlayContext);
                      final systemOverlay = (dark
                              ? SystemUiOverlayStyle.light
                              : SystemUiOverlayStyle.dark)
                          .copyWith(
                        statusBarColor: systemBackground,
                        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
                        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
                        systemNavigationBarColor: Colors.transparent,
                        systemNavigationBarDividerColor: Colors.transparent,
                        systemNavigationBarContrastEnforced: false,
                        systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
                      );

                      return AnnotatedRegion<SystemUiOverlayStyle>(
                        value: systemOverlay,
                        child: ColoredBox(
                          color: systemBackground,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              // Cada rota controla a sua própria SafeArea e pinta
                              // o fundo até à barra de navegação do Android.
                              MediaQuery.removePadding(
                                context: overlayContext,
                                removeBottom: true,
                                child: AppLanguageScope(
                                  languageCode: language.code,
                                  child: child ?? const SizedBox.shrink(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
            locale: language.locale,
            supportedLocales: supportedAppLanguages.map((item) => item.locale).toList(growable: false),
            localizationsDelegates: const <flutter_widgets.LocalizationsDelegate<dynamic>>[
              flutter_localizations.GlobalMaterialLocalizations.delegate,
              flutter_localizations.GlobalWidgetsLocalizations.delegate,
              flutter_localizations.GlobalCupertinoLocalizations.delegate,
            ],
            themeMode: mode,
            themeAnimationDuration: Duration.zero,
            theme: buildLooplyTheme(Brightness.light).copyWith(
              pageTransitionsTheme: const PageTransitionsTheme(
                builders: <TargetPlatform, PageTransitionsBuilder>{
                  TargetPlatform.android: BrowseItPushPageTransitionsBuilder(),
                  TargetPlatform.iOS: BrowseItPushPageTransitionsBuilder(),
                  TargetPlatform.windows: BrowseItPushPageTransitionsBuilder(),
                  TargetPlatform.macOS: BrowseItPushPageTransitionsBuilder(),
                  TargetPlatform.linux: BrowseItPushPageTransitionsBuilder(),
                  TargetPlatform.fuchsia: BrowseItPushPageTransitionsBuilder(),
                },
              ),
            ),
            darkTheme: buildLooplyTheme(Brightness.dark, pureBlack: pureBlack).copyWith(
              pageTransitionsTheme: const PageTransitionsTheme(
                builders: <TargetPlatform, PageTransitionsBuilder>{
                  TargetPlatform.android: BrowseItPushPageTransitionsBuilder(),
                  TargetPlatform.iOS: BrowseItPushPageTransitionsBuilder(),
                  TargetPlatform.windows: BrowseItPushPageTransitionsBuilder(),
                  TargetPlatform.macOS: BrowseItPushPageTransitionsBuilder(),
                  TargetPlatform.linux: BrowseItPushPageTransitionsBuilder(),
                  TargetPlatform.fuchsia: BrowseItPushPageTransitionsBuilder(),
                },
              ),
            ),
            home: StartupCrashGate(report: startupCrash, child: const LooplyShell()),
          ),
        ),
      ),
    );
  }
}

