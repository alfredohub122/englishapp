import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show Rect, Offset;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../data/browser_library.dart';
import '../../../core/localization/app_localization.dart';
import '../../../core/models/app_models.dart';
import '../../../app/shell/shell_tab_request.dart';
import '../../../app/navigation/page_transitions.dart';
import 'bookmarks_screen.dart';
import '../../files/presentation/downloads_screen.dart';
import 'extensions_screen.dart';
import 'history_screen.dart';
import 'search_screen.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../../shared/widgets/app_snackbar.dart' as browseit_toast;

const MethodChannel _nativeBrowserChannel = MethodChannel('looply/native_ui');

/// Host de navegação e ponte de ciclo de vida. Não desenha páginas web em Flutter.
/// O conteúdo dos sites é sempre renderizado pelo android.webkit.WebView dentro
/// de OrbitBrowserActivity.kt; a rota Flutter é mantida apenas para coordenar
/// abas, estado, transições e a abertura/fecho da Activity nativa.
class OrbitBrowserScreen extends StatefulWidget {
  const OrbitBrowserScreen({
    super.key,
    required this.tabId,
    required this.initialUrl,
    required this.isActive,
    required this.viewportKey,
    this.firstLoadCompleter,
    this.browserReadyCompleter,
    this.isIncognito = false,
    this.previewOnly = false,
    this.skipNativeEnterAnimation = false,
  });

  final String tabId;
  final String initialUrl;
  final bool isActive;
  final GlobalKey viewportKey;
  final Completer<void>? firstLoadCompleter;
  final Completer<void>? browserReadyCompleter;
  final bool isIncognito;
  final bool previewOnly;
  final bool skipNativeEnterAnimation;

  @override
  State<OrbitBrowserScreen> createState() => _OrbitBrowserScreenState();
}

class _OrbitBrowserScreenState extends State<OrbitBrowserScreen> {
  bool _opening = false;
  bool _disposed = false;
  String _lastUrl = '';

  @override
  void initState() {
    super.initState();

    _complete(widget.browserReadyCompleter);

    if (widget.isActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openNativeBrowser());
      });
    }
  }

  @override
  void didUpdateWidget(covariant OrbitBrowserScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (!oldWidget.isActive && widget.isActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openNativeBrowser());
      });
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _complete(Completer<void>? completer) {
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  Rect? _nativeBrowserSourceRect() {
    try {
      final overlay = Overlay.of(context, rootOverlay: true);
      final overlayBox = overlay.context.findRenderObject() as RenderBox?;
      final viewportBox = widget.viewportKey.currentContext?.findRenderObject() as RenderBox?;
      if (overlayBox == null || viewportBox == null || !viewportBox.attached) {
        return null;
      }
      final topLeft = viewportBox.localToGlobal(Offset.zero, ancestor: overlayBox);
      return topLeft & viewportBox.size;
    } catch (_) {
      return null;
    }
  }

  Future<void> _openNativeBrowser({bool fadeTransition = false}) async {
    if (_opening || _disposed || !mounted) return;

    _opening = true;

    final currentTab =
        widget.previewOnly ? null : tabsController.getTab(widget.tabId);

    final startUrl = (currentTab?.url ?? widget.initialUrl).trim();

    var safeStartUrl =
        startUrl.isEmpty ? 'https://www.google.com' : startUrl;

    _lastUrl = safeStartUrl;

    try {
      final result =
          await _nativeBrowserChannel.invokeMapMethod<String, dynamic>(
        'openNativeBrowser',
        <String, Object?>{
          'url': safeStartUrl,
          'tabId': widget.tabId,
          'isIncognito': widget.isIncognito,
          'tabCount': tabsController.count,
          'previewOnly': widget.previewOnly,
          'skipNativeEnterAnimation': widget.skipNativeEnterAnimation,
          'fadeNativeEnterTransition': fadeTransition,
          'menuLabels': <String, String>{
            'bookmark': appText('add_bookmark', context),
            'bookmarks': appText('bookmarks', context),
            'history': appText('history', context),
            'downloads': appText('downloads', context),
            'reload': appText('reload_page', context),
            'find': appText('search_in_page', context),
            'desktop': appText('desktop_site', context),
            'desktopOff': appText('desktop_site_off', context),
            'translate': appText('translate', context),
            'fontSize': appText('font_size', context),
            'pageZoom': appText('page_zoom', context),
            'print': appText('print_page', context),
            'copy': appText('copy_address', context),
            'share': appText('share_page', context),
            'siteInfo': appText('site_info', context),
            'settings': appText('settings', context),
            'home': appText('home', context),
            'back': appText('go_back', context),
            'forward': appText('go_forward', context),
            'newTab': appText('new_tab', context),
            'tabs': appText('tabs', context),
            'options': appText('more_options', context),
            'downloadReceived': appText('download_received', context),
            'close': appText('close', context),
            'closeSearch': appText('close_search', context),
            'searchHint': appText('search_hint', context),
            'validAddress': appText('valid_http_url', context),
            'loadingError': appText('loading_error', context),
            'copied': appText('copied', context),
            'downloadImage': appText('download_image', context),
            'newTabLabel': appText('new_tab', context),
            'downloadFailed': appText('download_failed', context),
            'remove': appText('remove', context),
            'cancel': appText('cancel', context),
            'blockedPageTitle': appText('blocked_page_title', context),
            'blockedPageMessage': appText('blocked_page_message', context),
            'blockedPageUnlock': appText('blocked_page_unlock', context),
            'unlockSiteTitle': appText('unlock_site_title', context),
            'unlockPinMessage': appText('unlock_pin_message', context),
            'unlockPasswordMessage': appText('unlock_password_message', context),
            'unlock': appText('unlock', context),
            'password': appText('password', context),
            'invalidUnlock': appText('invalid_unlock', context),
            'securitySetupRequired': appText('security_setup_required', context),
            'language': appLanguageController.value.code,
            'targetLanguage': appLanguageController.value.code,
          },
        },
      );

      if (!mounted || _disposed) return;

      _complete(widget.firstLoadCompleter);

      if (widget.previewOnly) {
        Navigator.of(context).maybePop();
        return;
      }

      final data = result ?? const <String, dynamic>{};

      final url = (data['url'] as String?)?.trim();
      final title = (data['title'] as String?)?.trim();

      final thumbnailValue = data['thumbnail'];
      final transitionScreenshotValue = data['transitionScreenshot'];

      final Uint8List? thumbnail = thumbnailValue is Uint8List
          ? thumbnailValue
          : thumbnailValue is List<int>
              ? Uint8List.fromList(thumbnailValue)
              : null;
      final Uint8List? transitionScreenshot = transitionScreenshotValue is Uint8List
          ? transitionScreenshotValue
          : transitionScreenshotValue is List<int>
              ? Uint8List.fromList(transitionScreenshotValue)
              : null;

      final currentUrl =
          (url?.isNotEmpty == true) ? url! : _lastUrl;

      final currentTitle =
          (title?.isNotEmpty == true) ? title! : currentUrl;

      tabsController.updateTab(
        widget.tabId,
        url: currentUrl,
        title: currentTitle,
        thumbnail: widget.isIncognito ? null : thumbnail,
      );

      if (!widget.isIncognito &&
          currentUrl.startsWith(RegExp(r'https?://'))) {
        activityController.log(
          ActivityKind.site,
          currentTitle,
          currentUrl,
        );

        unawaited(browserFaviconCache.fetchForUrl(currentUrl));
        unawaited(AdBlockStats.instance.restore());
      }

      final action = (data['action'] as String?) ?? 'home';

      switch (action) {
        case 'tabs':
          ShellTabRequest.instance.requestCloseBrowser(
            tabId: widget.tabId,
            screenshot: transitionScreenshot ?? thumbnail,
            sourceRect: _nativeBrowserSourceRect(),
          );
          return;

        case 'newTab':
          final newUrl = (data['newUrl'] as String?)?.trim();

          final nextTab = tabsController.createBrowserTab(
            newUrl?.isNotEmpty == true
                ? newUrl!
                : 'https://www.google.com',
            isIncognito: widget.isIncognito,
          );

          tabsController.activate(nextTab.id);
          ShellTabRequest.instance.requestBrowser(nextTab.id);
          return;

        case 'bookmark':
          if (!widget.isIncognito) {
            bookmarksController.add(currentTitle, currentUrl);
          }

          await _reopen();
          return;

        case 'bookmarkUrl':
          if (!widget.isIncognito) {
            final link = (data['newUrl'] as String?)?.trim();

            if (link != null && link.isNotEmpty) {
              bookmarksController.add(link, link);
            }
          }

          await _reopen();
          return;

        case 'history':
          await _pushFlutterPage(const HistoryScreen());
          return;

        case 'downloads':
          await _pushFlutterPage(const DownloadsScreen());
          return;

        case 'bookmarks':
          await _pushFlutterPage(const BookmarksScreen());
          return;

        case 'settings':
          await _pushFlutterPage(const SettingsScreen());
          return;

        case 'extensions':
          await _pushFlutterPage(const ExtensionsScreen());
          return;

        case 'search':
          await _pushFlutterPage(
            SearchScreen(isIncognito: widget.isIncognito, showCurrentPageCard: true),
          );
          return;

        case 'previewClosed':
          Navigator.of(context).maybePop();
          return;

        case 'home':
        default:
          if (!widget.isIncognito && thumbnail == null && transitionScreenshot != null) {
            tabsController.updateTab(widget.tabId, thumbnail: transitionScreenshot);
          }
          ShellTabRequest.instance.requestBrowserToHome(
            tabId: widget.tabId,
            screenshot: transitionScreenshot ?? thumbnail,
            sourceRect: _nativeBrowserSourceRect(),
          );
          return;
      }
    } on MissingPluginException {
      _complete(widget.firstLoadCompleter);

      if (!mounted || widget.previewOnly) return;

      _showUnavailable(
        appText('native_browser_missing', context),
      );

      ShellTabRequest.instance.request(0);
    } on PlatformException catch (error) {
      _complete(widget.firstLoadCompleter);

      if (!mounted || widget.previewOnly) return;

      _showUnavailable(
        error.message ?? appText('native_browser_open_failed', context),
      );

      ShellTabRequest.instance.request(0);
    } catch (error) {
      _complete(widget.firstLoadCompleter);

      if (!mounted || widget.previewOnly) return;

      _showUnavailable(appText('native_browser_open_error', context).replaceAll('{error}', error.toString()));

      ShellTabRequest.instance.request(0);
    } finally {
      _opening = false;
    }
  }

  Future<void> _pushFlutterPage(Widget page) async {
    if (!mounted) return;

    final routeTabId = widget.tabId;
    final isSearchPage = page is SearchScreen;
    final isSettingsPage = page is SettingsScreen;

    // Search keeps the normal Flutter slide used from Home. Settings is shown
    // by sliding the retained native Activity as one surface; a second Flutter
    // slide here used to stack two animations and made the browser stutter.
    final PageRoute<void> route;
    if (isSearchPage) {
      route = BrowseItSlideUpRoute<void>(builder: (_) => page);
    } else if (isSettingsPage) {
      route = PageRouteBuilder<void>(
        pageBuilder: (context, animation, secondaryAnimation) => page,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        transitionsBuilder: (context, animation, secondaryAnimation, child) => child,
      );
    } else {
      route = MaterialPageRoute<void>(builder: (_) => page);
    }
    await Navigator.of(context).push<void>(route);

    // A SearchScreen pode ter ativado outra aba. Não reabra a antiga por cima
    // dela: isso provocava um segundo carregamento após escolher um resultado.
    if (mounted &&
        widget.isActive &&
        tabsController.activeTabId == routeTabId &&
        tabsController.getTab(routeTabId) != null) {
      await _reopen(
        fadeTransition: isSearchPage,
        delay: isSettingsPage ? Duration.zero : const Duration(milliseconds: 120),
      );
    }
  }

  Future<void> _reopen({
    bool fadeTransition = false,
    Duration delay = const Duration(milliseconds: 120),
  }) async {
    _opening = false;

    if (!mounted || _disposed) return;

    if (delay > Duration.zero) await Future<void>.delayed(delay);

    if (mounted) {
      await _openNativeBrowser(fadeTransition: fadeTransition);
    }
  }

  void _showUnavailable(String message) {
    if (!mounted) return;

    browseit_toast.showBrowseItToast(context, Text(message));
  }

  @override
  Widget build(BuildContext context) {
    final activeUrl = tabsController.getTab(widget.tabId)?.url ?? widget.initialUrl;
    final internalUri = Uri.tryParse(activeUrl);
    // Superfície neutra atrás da Activity Android. Não é um browser Flutter.
    final isDark =
        Theme.of(context).brightness == Brightness.dark ||
            widget.isIncognito;

    return ColoredBox(
      color: isDark
          ? const Color(0xFF191A1C)
          : Colors.white,
      child: const SizedBox.expand(),
    );
  }
}
