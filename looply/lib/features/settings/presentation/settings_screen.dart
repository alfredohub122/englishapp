import 'package:material_ui/material_ui.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../../../app/navigation/page_transitions.dart';
import 'package:flutter/services.dart';

import '../../../core/models/app_models.dart';
import '../../browser/data/browser_library.dart';
import '../../browser/presentation/bookmarks_screen.dart';
import '../../files/presentation/downloads_screen.dart';
import '../../browser/presentation/history_screen.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_bar_surface.dart';
import '../../../core/localization/app_localization.dart';
import 'language_screen.dart';
import '../../../shared/dialogs/app_dialog.dart';
import '../../ai/widgets/ai_drawer_menu.dart' as drawer_menu;
import '../../../shared/widgets/material_switch.dart';
import '../../browser/widgets/search_engine_picker.dart';
import '../../../core/backup/data_transfer_service.dart';
import '../../auth/data/auth_service.dart';
import '../../../core/notifications/notification_service.dart';
import 'app_info_screen.dart';
import 'theme_screen.dart';
import 'appearance_screen.dart';
import 'notification_settings_screen.dart';
import '../../auth/presentation/auth_screen.dart';
import '../../profile/presentation/profile_screen.dart';
import 'security_screen.dart';
import '../../browser/presentation/extensions_screen.dart';
import '../../ai/presentation/ai_models_screen.dart';
import '../../../shared/widgets/material_symbols.dart';

import 'package:flutter/material.dart' as flutter_material show SnackBar;
// Cards de Settings usam o tom do inputbar no tema escuro e um
// cinza-branco no tema claro (settingsCardColor), em vez de
// panelColor, para se destacarem mais do fundo.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final bg = pageBg(context);
    final text = mainText(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(
        statusBarColor: pageBg(context),
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
              ),
      child: Scaffold(
        extendBodyBehindAppBar: false,
        backgroundColor: bg,
        appBar: AppBar(
          flexibleSpace: const FrostedAppBarBackground(),
          forceMaterialTransparency: true,
          toolbarHeight: 64,
          automaticallyImplyLeading: false,
          leadingWidth: 56,
          backgroundColor: Colors.transparent,
          foregroundColor: text,
          surfaceTintColor: Colors.transparent,
          shadowColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: AppBackButton(
            tooltip: appText('back', context),
            color: text,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: Text(
            appText('settings', context),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: text, fontSize: 22, fontWeight: FontWeight.w600),
          ),
        ),
        body: FrostedAppBarBody(
            toolbarHeight: 64,
            bottomHeight: 0,
            child: SafeArea(
          top: false,
          bottom: true,
          child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            ValueListenableBuilder<LooplyUser?>(
              valueListenable: authController,
              builder: (context, user, _) => _AccountSummaryCard(user: user),
            ),
            const SizedBox(height: 20),
            _SettingsSection(
              title: appText('general', context),
              children: [
                _SettingsTile(
                  icon: 'settings-theme',
                  label: appText('theme', context),
                  trailing: ValueListenableBuilder<ThemeMode>(
                    valueListenable: themeController,
                    builder: (_, mode, __) => ValueListenableBuilder<bool>(
                      valueListenable: themeController.pureDark,
                      builder: (_, pureBlack, __) => _SettingsValue(_themeLabel(mode, pureBlack, context)),
                    ),
                  ),
                  onTap: () => Navigator.of(context).push(BrowseItSlideUpRoute<void>(builder: (_) => const ThemeScreen())),
                ),
                _SettingsTile(
                  icon: 'settings-theme',
                  label: appText('appearance', context),
                  subtitle: appText('home_appearance_customization', context),
                  onTap: () => Navigator.of(context).push(BrowseItSlideUpRoute<void>(builder: (_) => const AppearanceSettingsScreen())),
                ),
                ValueListenableBuilder<SearchEngine>(
                  valueListenable: activeSearchEngine,
                  builder: (context, engine, _) => _SettingsTile(
                    icon: 'settings-search-engine',
                    label: appText('search_engine', context),
                    trailing: _SettingsValue(engine.name),
                    onTap: () => showSearchEnginePicker(context),
                  ),
                ),
                _SettingsTile(
                  icon: 'settings-language',
                  label: appText('language', context),
                  trailing: ValueListenableBuilder<AppLanguage>(
                    valueListenable: appLanguageController,
                    builder: (_, language, __) => _SettingsValue(language.nativeName),
                  ),
                  onTap: () => Navigator.of(context).push(
                    BrowseItSlideUpRoute<void>(builder: (_) => const LanguageScreen()),
                  ),
                ),
                FutureBuilder<bool>(
                  future: BrowseItNotifications.hasPermission,
                  builder: (context, snapshot) => _SettingsTile(
                    icon: 'settings-notifications',
                    label: appText('notifications', context),
                    subtitle: appText('notification_modules_subtitle', context),
                    trailing: _SettingsValue(snapshot.data == true ? appText('active', context) : appText('enable', context)),
                    onTap: () => Navigator.of(context).push(
                      BrowseItSlideUpRoute<void>(builder: (_) => const NotificationSettingsScreen()),
                    ),
                  ),
                ),
                const _DefaultBrowserSettingsTile(),
              ],
            ),
            const SizedBox(height: 20),
            _SettingsSection(
              title: appText('artificial_intelligence', context),
              children: [
                _SettingsTile(
                  icon: 'settings-ai-models',
                  label: appText('ai_models', context),
                  subtitle: appText('download_local_models_subtitle', context),
                  onTap: () => Navigator.of(context).push(
                    BrowseItSlideUpRoute<void>(builder: (_) => AiModelsScreen()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _SettingsSection(
              title: appText('browser', context),
              children: [
                _SettingsTile(
                  icon: 'settings-extensions',
                  label: appText('extensions', context),
                  subtitle: appText('manage_scripts_subtitle', context),
                  onTap: () => Navigator.of(context).push(
                    BrowseItSlideUpRoute<void>(builder: (_) => const ExtensionsScreen()),
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: browserAutoHideToolbarEnabled,
                  builder: (context, enabled, _) => _SettingsTile(
                    icon: 'browser',
                    label: appText('browser_auto_hide_toolbar', context),
                    subtitle: appText('browser_auto_hide_toolbar_subtitle', context),
                    trailing: AbsorbPointer(
                      child: M3ExpressiveSwitch(
                        value: enabled,
                        onChanged: (value) => browserAutoHideToolbarEnabled.value = value,
                      ),
                    ),
                    showChevron: false,
                    onTap: () => browserAutoHideToolbarEnabled.value = !browserAutoHideToolbarEnabled.value,
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: browserPullToRefreshEnabled,
                  builder: (context, enabled, _) => _SettingsTile(
                    icon: 'refresh',
                    label: appText('browser_pull_to_refresh', context),
                    subtitle: appText('browser_pull_to_refresh_subtitle', context),
                    trailing: AbsorbPointer(
                      child: M3ExpressiveSwitch(
                        value: enabled,
                        onChanged: (value) => browserPullToRefreshEnabled.value = value,
                      ),
                    ),

                    showChevron: false,
                    onTap: () => browserPullToRefreshEnabled.value = !browserPullToRefreshEnabled.value,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _SettingsSection(
              title: appText('navigation_security', context),
              children: [
                ValueListenableBuilder<bool>(
                  valueListenable: adBlockEnabled,
                  builder: (context, enabled, _) => _SettingsTile(
                    icon: 'settings-adblock',
                    label: appText('ad_blocker', context),
                    subtitle: enabled ? appText('enabled', context) : appText('disabled', context),
                    trailing: M3ExpressiveSwitch(
                      value: enabled,
                      onChanged: (value) => adBlockEnabled.value = value,
                    ),
                    showChevron: false,
                    onTap: () => adBlockEnabled.value = !adBlockEnabled.value,
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: navigationAcceleratorEnabled,
                  builder: (context, enabled, _) => _SettingsTile(
                    icon: 'settings-accelerator',
                    label: appText('navigation_accelerator', context),
                    subtitle: enabled ? appText('acceleration_on', context) : appText('acceleration_off', context),
                    trailing: M3ExpressiveSwitch(
                      value: enabled,
                      onChanged: (value) => navigationAcceleratorEnabled.value = value,
                    ),
                    showChevron: false,
                    onTap: () => navigationAcceleratorEnabled.value = !navigationAcceleratorEnabled.value,
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: forceDarkWebsitesEnabled,
                  builder: (context, enabled, _) => _SettingsTile(
                    icon: 'settings-force-dark',
                    label: appText('force_dark', context),
                    subtitle: appText('force_dark_subtitle', context),
                    trailing: M3ExpressiveSwitch(
                      value: enabled,
                      onChanged: (value) => forceDarkWebsitesEnabled.value = value,
                    ),
                    showChevron: false,
                    onTap: () => forceDarkWebsitesEnabled.value = !forceDarkWebsitesEnabled.value,
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: adaptiveToolbarColorEnabled,
                  builder: (context, enabled, _) => _SettingsTile(
                    icon: 'settings-adaptive-toolbar',
                    rainbowRing: true,
                    label: appText('adaptive_toolbar', context),
                    subtitle: appText('adaptive_toolbar_subtitle', context),
                    trailing: M3ExpressiveSwitch(
                      value: enabled,
                      onChanged: (value) => adaptiveToolbarColorEnabled.value = value,
                    ),
                    showChevron: false,
                    onTap: () => adaptiveToolbarColorEnabled.value = !adaptiveToolbarColorEnabled.value,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
                        _SettingsSection(
              title: appText('security', context),
              children: [
                _SettingsTile(
                  icon: 'settings-security',
                  label: appText('security_privacy', context),
                  subtitle: appText('security_features_subtitle', context),
                  onTap: () => Navigator.of(context).push(
                    BrowseItSlideUpRoute<void>(builder: (_) => const SecurityScreen()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _SettingsSection(
              title: appText('library', context),
              children: [
                AnimatedBuilder(
                  animation: activityController,
                  builder: (context, _) => _SettingsTile(
                    icon: 'settings-history',
                    label: appText('history', context),
                    subtitle: appText('history_entries_count', context).replaceAll('{count}', activityController.entries.length.toString()),
                    onTap: () => _openLibraryPage(context, const HistoryScreen()),
                  ),
                ),
                AnimatedBuilder(
                  animation: downloadsController,
                  builder: (context, _) => _SettingsTile(
                    icon: 'settings-downloads',
                    label: appText('downloads', context),
                    subtitle: appText('downloads_count', context).replaceAll('{count}', downloadsController.entries.length.toString()),
                    onTap: () => _openLibraryPage(context, const DownloadsScreen()),
                  ),
                ),
                AnimatedBuilder(
                  animation: bookmarksController,
                  builder: (context, _) => _SettingsTile(
                    icon: 'settings-bookmarks',
                    label: appText('bookmarks', context),
                    subtitle: appText('bookmarks_count', context).replaceAll('{count}', bookmarksController.entries.length.toString()),
                    onTap: () => _openLibraryPage(context, const BookmarksScreen()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _SettingsSection(
              title: appText('data', context),
              children: [
                _SettingsTile(
                  icon: 'settings-export',
                  label: appText('export_data', context),
                  subtitle: appText('export_description', context),
                  onTap: () => _exportData(context),
                ),
                _SettingsTile(
                  icon: 'settings-import',
                  label: appText('import_data', context),
                  subtitle: appText('import_description', context),
                  onTap: () => _importData(context),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _SettingsSection(
              title: appText('app_info', context),
              children: [
                _SettingsTile(
                  icon: 'settings-info',
                  label: appText('app_info', context),
                  subtitle: 'BrowseIt',
                  onTap: () => Navigator.of(context).push(
                    BrowseItSlideUpRoute<void>(builder: (_) => const AppInfoScreen()),
                  ),
                ),
              ],
            ),
          ],
        ),
        )
          ),
      ),
    );
  }

  Future<void> _exportData(BuildContext context) async {
    try {
      final path = await LooplyDataTransfer.exportToFile();
      if (!context.mounted) return;
      final message = path == null ? appText('export_cancelled', context) : appText('export_success', context);
      showBrowseItSnackbar(context, flutter_material.SnackBar(content: Text(message)));
    } catch (error) {
      if (!context.mounted) return;
      showBrowseItSnackbar(context, flutter_material.SnackBar(content: Text(appText('export_failed', context).replaceAll('{error}', error.toString()))));
    }
  }

  Future<void> _importData(BuildContext context) async {
    final confirmed = await showLooplyDialog<bool>(
      context: context,
      title: appText('import_data', context),
      icon: AppIcons.fileArrowUp,
      content: Text(appText('import_confirmation', context)),
      actions: <LooplyDialogAction<bool>>[
        LooplyDialogAction<bool>(label: appText('cancel', context), value: false),
        LooplyDialogAction<bool>(label: appText('continue', context), value: true, isPrimary: true),
      ],
    );
    if (confirmed != true || !context.mounted) return;
    try {
      final imported = await LooplyDataTransfer.importFromFile();
      if (!context.mounted) return;
      if (imported) {
        showBrowseItSnackbar(context, flutter_material.SnackBar(content: Text(appText('import_success', context))));
      }
    } catch (error) {
      if (!context.mounted) return;
      showBrowseItSnackbar(context, flutter_material.SnackBar(content: Text(appText('import_failed', context).replaceAll('{error}', error.toString()))));
    }
  }

  void _openLibraryPage(BuildContext context, Widget page) {
    Navigator.of(context).push(BrowseItSlideUpRoute<void>(builder: (_) => page));
  }

  String _themeLabel(ThemeMode mode, bool pureBlack, BuildContext context) => switch (mode) { ThemeMode.light => appText('light', context), ThemeMode.dark => pureBlack ? appText('deep_dark', context) : appText('dark', context), _ => appText('automatic', context) };


}

// Card de conta no topo da Settings — é o único caminho para o ecrã
// de Perfil (sem sessão, vai para o ecrã de autenticação).
class _AccountSummaryCard extends StatelessWidget {
  const _AccountSummaryCard({required this.user});

  final LooplyUser? user;

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final name = user?.displayName?.trim().isNotEmpty == true ? user!.displayName! : appText('browseit_user', context);
    final subtitle = user?.email ?? appText('tap_to_sign_in', context);

    return Material(
      color: settingsCardColor(context),
      borderRadius: BorderRadius.circular(34),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          final page = user == null ? const AuthScreen() : const ProfileScreen();
          Navigator.of(context).push<void>(
            BrowseItSlideUpRoute<void>(builder: (_) => page),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: pillColor(context),
                foregroundImage: user?.photoUrl != null
                    ? NetworkImage(user!.photoUrl!)
                    : const AssetImage('assets/avatars/default_avatar.png') as ImageProvider,
                child: null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: text, fontSize: 15.5, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AppMaterialIcon(AppIcons.caretRight, color: muted, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

// Secção de Settings: título + card com os itens agrupados e divisores
// que atravessam o card de ponta a ponta, na mesma espessura (3) do
// _ProfileGroup em profile_screen.dart. Cantos maiores (30) quando há
// só um item, menores (22) quando há vários.
class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final radius = children.length == 1 ? 30.0 : 22.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 9),
          child: Text(
            title,
            style: TextStyle(
              color: mutedText(context),
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              letterSpacing: .15,
            ),
          ),
        ),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: settingsCardColor(context),
            borderRadius: BorderRadius.circular(radius),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) Container(height: 3, color: pageBg(context)),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingsValue extends StatelessWidget {
  const _SettingsValue(this.value);
  final String value;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 112),
      child: Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.end,
        style: TextStyle(
          color: mutedText(context),
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.label,
    this.onTap,
    this.trailing,
    this.subtitle,
    this.showChevron = true,
    this.rainbowRing = false,
  });

  final String icon;
  final bool rainbowRing;
  final String label;
  final VoidCallback? onTap;
  final Widget? trailing;
  final String? subtitle;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final iconBadge = pillColor(context);

    return SizedBox(
      width: double.infinity,
      child: InkWell(
        onTap: onTap,
        canRequestFocus: false,
        focusColor: Colors.transparent,
        hoverColor: Colors.transparent,
        overlayColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.focused)) return Colors.transparent;
          return null;
        }),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: subtitle == null ? 52 : 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (rainbowRing) ...[
                  Container(
                    width: 25,
                    height: 25,
                    padding: const EdgeInsets.all(2.1),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: SweepGradient(colors: <Color>[
                        Color(0xFFFF3B30),
                        Color(0xFFFF9500),
                        Color(0xFFFFCC00),
                        Color(0xFF34C759),
                        Color(0xFF00C7BE),
                        Color(0xFF007AFF),
                        Color(0xFFAF52DE),
                        Color(0xFFFF3B30),
                      ]),
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(shape: BoxShape.circle, color: iconBadge),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: text,
                          fontSize: 14,
                          height: 1.15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: muted,
                            fontSize: 11.5,
                            height: 1.1,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    fit: FlexFit.loose,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: trailing!,
                    ),
                  ),
                ],
                if (showChevron) ...[
                  const SizedBox(width: 6),
                  AppMaterialIcon(AppIcons.caretRight, color: muted, size: 18),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DefaultBrowserSettingsTile extends StatefulWidget {
  const _DefaultBrowserSettingsTile();

  @override
  State<_DefaultBrowserSettingsTile> createState() => _DefaultBrowserSettingsTileState();
}

class _DefaultBrowserSettingsTileState extends State<_DefaultBrowserSettingsTile> with WidgetsBindingObserver {
  static const MethodChannel _channel = MethodChannel('looply/native_ui');
  Future<bool> _status = Future<bool>.value(false);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _status = _queryStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<bool> _queryStatus() => _channel
      .invokeMethod<bool>('isDefaultBrowser')
      .then((value) => value ?? false)
      .catchError((_) => false);

  void _refresh() {
    if (!mounted) return;
    setState(() => _status = _queryStatus());
  }

  Future<void> _requestDefaultBrowser() async {
    try {
      final launched = await _channel.invokeMethod<bool>('requestDefaultBrowser') ?? false;
      if (!mounted) return;
      showBrowseItSnackbar(context, flutter_material.SnackBar(
        content: Text(launched
            ? appText('choose_browseit_default', context)
            : appText('default_browser_unavailable', context)),
      ));
      _refresh();
    } on PlatformException catch (error) {
      if (!mounted) return;
      showBrowseItSnackbar(context, flutter_material.SnackBar(content: Text(error.message ?? appText('open_android_settings_failed', context))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _status,
      builder: (context, snapshot) => _SettingsTile(
        icon: 'settings-default-browser',
        label: appText('default_browser', context),
        subtitle: snapshot.data == true ? appText('browser_default_yes', context) : appText('browser_default_no', context),
        trailing: snapshot.data == true
            ? AppMaterialIcon(AppIcons.checkCircle, color: mainText(context), size: 21)
            : null,
        showChevron: true,
        onTap: _requestDefaultBrowser,
      ),
    );
  }
}