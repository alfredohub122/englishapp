import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../../shared/widgets/app_snackbar.dart';
import '../../../core/models/app_models.dart';
import '../data/browser_library.dart';
import '../../../core/theme/app_theme.dart';
import '../navigation/browser_navigation.dart';
import '../../../app/navigation/page_transitions.dart';
import '../../../app/shell/shell_tab_request.dart';
import '../widgets/search_engine_picker.dart';
import '../../../core/localization/app_localization.dart';
import '../../../shared/widgets/material_symbols.dart';
import '../../../shared/widgets/brand_icon.dart';
import '../../../shared/widgets/app_icon.dart';
import '../../../shared/widgets/category_pill.dart';
import '../../../core/sync/cloud_sync_service.dart';
import '../../ai/presentation/ai_screen.dart';

import 'package:flutter/material.dart' as flutter_material show SnackBar;
class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    this.isIncognito = false,
    this.showCurrentPageCard = false,
    this.controller,
    this.autoFocusDelay = Duration.zero,
  });
  final bool isIncognito;
  final bool showCurrentPageCard;
  final TextEditingController? controller;
  final Duration autoFocusDelay;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> with SingleTickerProviderStateMixin {
  late final TextEditingController _controller;
  late final bool _ownsController;
  late final FocusNode _focusNode;
  Timer? _debounce;
  List<String> _suggestions = <String>[];
  final Map<String, String?> _entityPhotoCache = <String, String?>{};
  final Map<String, Future<String?>> _entityPhotoRequests = <String, Future<String?>>{};
  int _requestSequence = 0;
  bool _aiMode = false;
  late final AnimationController _searchEntranceController;
  late final Animation<double> _searchEntranceScale;
  late final Animation<double> _searchEntranceFade;
  static const MethodChannel _nativeUiChannel = MethodChannel('looply/native_ui');

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? TextEditingController();
    _focusNode = FocusNode();
    _searchEntranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    final entranceCurve = CurvedAnimation(
      parent: _searchEntranceController,
      curve: Curves.easeOutCubic,
    );
    _searchEntranceScale = Tween<double>(begin: .94, end: 1).animate(entranceCurve);
    _searchEntranceFade = Tween<double>(begin: 0, end: 1).animate(entranceCurve);
    _controller.addListener(_onQueryChanged);
    if (!_ownsController) _searchEntranceController.value = 1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_ownsController) _searchEntranceController.forward();
      if (widget.autoFocusDelay == Duration.zero) {
        // Não acrescentar outro ciclo de Timer ao toque vindo da Home.
        _focusNode.requestFocus();
      } else {
        Future<void>.delayed(widget.autoFocusDelay, () {
          if (mounted) _focusNode.requestFocus();
        });
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.removeListener(_onQueryChanged);
    if (_ownsController) _controller.dispose();
    _focusNode.dispose();
    _searchEntranceController.dispose();
    super.dispose();
  }


  void _onQueryChanged() {
    if (mounted) setState(() {});
    final query = _controller.text.trim();
    // Invalida respostas de uma consulta anterior assim que o texto muda,
    // inclusive quando o utilizador apaga o campo antes da resposta chegar.
    _requestSequence++;
    _debounce?.cancel();
    if (widget.isIncognito || query.isEmpty) {
      if (_suggestions.isNotEmpty) setState(() => _suggestions = <String>[]);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 220), () => _fetchSuggestions(query));
  }

  Future<void> _fetchSuggestions(String query) async {
    final sequence = ++_requestSequence;
    try {
      final uri = Uri.https('suggestqueries.google.com', '/complete/search', <String, String>{
        'client': 'firefox',
        'q': query,
      });
      final response = await http.get(uri, headers: _apiHeaders).timeout(const Duration(seconds: 4));
      if (response.statusCode != 200 || !mounted || sequence != _requestSequence) return;
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! List || decoded.length < 2 || decoded[1] is! List) return;
      final list = (decoded[1] as List)
          .map((item) => item.toString())
          .where((item) => item.trim().isNotEmpty)
          .take(8)
          .toList(growable: false);
      if (!mounted || sequence != _requestSequence) return;
      setState(() => _suggestions = list);
      _resolveSuggestionPhotos(list);
    } catch (_) {
      if (mounted && sequence == _requestSequence) setState(() => _suggestions = <String>[]);
    }
  }

  static const Map<String, String> _apiHeaders = <String, String>{
    'User-Agent': 'BrowseIt/1.0 (Android mobile browser; search suggestions)',
    'Accept': 'application/json',
  };

  bool _looksLikeUrl(String text) {
    final value = text.trim();
    if (value.contains(RegExp(r'\s'))) return false;
    final uri = Uri.tryParse(value.contains('://') ? value : 'https://$value');
    return uri != null && uri.host.contains('.') && !uri.host.startsWith('.');
  }

  String _normalizeUrl(String text) {
    final value = text.trim();
    return (value.startsWith('http://') || value.startsWith('https://')) ? value : 'https://$value';
  }

  void _fillText(String value) {
    _controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    _focusNode.requestFocus();
  }

  void _submitSearch(String query) {
    final value = query.trim();
    if (value.isEmpty) return;
    FocusScope.of(context).unfocus();
    final isUrl = _looksLikeUrl(value);
    if (!widget.isIncognito && !isUrl) searchHistoryController.add(value);


    final url = isUrl ? _normalizeUrl(value) : activeSearchEngine.value.buildUrl(value);
    if (widget.isIncognito) {
      final tab = tabsController.createBrowserTab(url, title: value, isIncognito: true);
      tabsController.activate(tab.id);
      Navigator.of(context).popUntil((route) => route.isFirst);
      ShellTabRequest.instance.requestBrowser(tab.id);
      return;
    }
    unawaited(BrowserPreconnectHints.preconnect(url));
    openOrbitTab(context, url, title: value);
  }

  void _submitSelectedSearch(String query) {
    final value = query.trim();
    if (value.isEmpty) return;
    if (_aiMode && !widget.isIncognito) {
      FocusScope.of(context).unfocus();
      Navigator.of(context).push<void>(BrowseItSlideUpRoute<void>(
        builder: (_) => BrowseItAiScreen(initialQuery: value),
      ));
      return;
    }
    _submitSearch(value);
  }

  Widget _searchModeTabs(BuildContext context, Color text, Color muted) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
    child: Row(children: [
      Expanded(
        child: BrowseItSlidingTabs(
          labels: <String>[appText('search_action', context), appText('ai_short', context)],
          selectedIndex: _aiMode ? 1 : 0,
          height: 44,
          fontSize: 12.5,
          onSelected: (index) {
            setState(() {
              _aiMode = index == 1;
            });
            _focusNode.requestFocus();
          },
        ),
      ),
    ]),
  );

  Future<void> _copyCurrentPage(BrowserTab tab) async {
    await Clipboard.setData(ClipboardData(text: tab.url));
    if (!mounted) return;
    showBrowseItSnackbar(context, 
      flutter_material.SnackBar(content: Text(appText('copied', context))),
    );
  }

  void _editCurrentPage(BrowserTab tab) {
    _fillText(tab.url);
  }

  bool _isWebTab(BrowserTab? tab) {
    if (tab == null || tab.kind == TabKind.appScreen) return false;
    return tab.url.startsWith('https://') || tab.url.startsWith('http://');
  }

  Widget _pageFavicon(String url, Color muted) {
    unawaited(browserFaviconCache.fetchForUrl(url));
    final host = Uri.tryParse(url)?.host ?? '';
    final fallbackUrl = host.isEmpty
        ? null
        : 'https://www.google.com/s2/favicons?domain=${Uri.encodeComponent(host)}&sz=64';
    return AnimatedBuilder(
      animation: browserFaviconCache,
      builder: (context, _) {
        final cached = browserFaviconCache.forUrl(url);
        Widget image;
        if (cached != null && cached.isNotEmpty) {
          try {
            image = Image.memory(
              base64Decode(cached),
              width: 26,
              height: 26,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) => AppMaterialIcon(AppIcons.globe, color: muted),
            );
          } catch (_) {
            image = AppMaterialIcon(AppIcons.globe, color: muted);
          }
        } else if (fallbackUrl != null) {
          image = Image.network(
            fallbackUrl,
            width: 26,
            height: 26,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => AppMaterialIcon(AppIcons.globe, color: muted),
          );
        } else {
          image = AppMaterialIcon(AppIcons.globe, color: muted);
        }
        return SizedBox(width: 28, height: 28, child: Center(child: image));
      },
    );
  }

  Future<void> _shareCurrentPage(BrowserTab tab) async {
    final title = (tab.title?.trim().isNotEmpty ?? false) ? tab.title!.trim() : tab.url;
    try {
      await _nativeUiChannel.invokeMethod<bool>('shareText', <String, Object?>{
        'text': tab.url,
        'subject': title,
      });
    } on PlatformException {
      await Clipboard.setData(ClipboardData(text: tab.url));
      if (mounted) {
        showBrowseItSnackbar(context, 
          flutter_material.SnackBar(content: Text(appText('copied', context))),
        );
      }
    } on MissingPluginException {
      await Clipboard.setData(ClipboardData(text: tab.url));
    }
  }

  Widget _currentPageCard(BrowserTab tab, Color text, Color muted) {
    final host = Uri.tryParse(tab.url)?.host.replaceFirst(RegExp(r'^www\.'), '') ?? tab.url;
    final title = (tab.title?.trim().isNotEmpty ?? false) ? tab.title!.trim() : host;
    return Container(
      margin: const EdgeInsets.fromLTRB(2, 2, 2, 12),
      padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
      decoration: BoxDecoration(
        color: settingsCardColor(context),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          _pageFavicon(tab.url, muted),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: text, fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  tab.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: accentColor(context), fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 5),
          _pageAction(
            tooltip: appText('copy_address', context),
            icon: AppIcons.copy,
            onPressed: () => _copyCurrentPage(tab),
            color: muted,
          ),
          _pageAction(
            tooltip: appText('edit_link', context),
            icon: AppIcons.pencilSimple,
            onPressed: () => _editCurrentPage(tab),
            color: muted,
          ),
        ],
      ),
    );
  }

  Widget _pageAction({
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
    required Color color,
  }) => IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints.tightFor(width: 40, height: 40),
        icon: AppMaterialIcon(icon, size: 21, color: color),
      );

  Widget _searchEngineButton(Color muted) => Builder(
        builder: (buttonContext) => IconButton(
          tooltip: appText('search_engine', context),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 34, height: 38),
          onPressed: () {
            final box = buttonContext.findRenderObject() as RenderBox?;
            final rect = box == null ? null : (box.localToGlobal(Offset.zero) & box.size);
            showSearchEnginePicker(buttonContext, anchorRect: rect);
          },
          icon: ValueListenableBuilder<SearchEngine>(
            valueListenable: activeSearchEngine,
            builder: (context, engine, _) => BrandSvgIcon(
              folder: 'search-engines',
              name: engine.name.toLowerCase().replaceAll(' ', '-'),
              size: 21,
              fallback: 'search-engine',
            ),
          ),
        ),
      );

  // Só aceita a imagem se a entidade for "ser humano" (P31=Q5) e o label
  // devolvido pelo Wikidata corresponder exactamente ao texto da sugestão.
  void _resolveSuggestionPhotos(List<String> suggestions) {
    final candidates = suggestions.where((value) {
      final trimmed = value.trim();
      return !_looksLikeUrl(trimmed) && trimmed.length >= 3;
    }).take(6).toList(growable: false);
    for (final candidate in candidates) {
      if (_entityPhotoCache.containsKey(candidate) || _entityPhotoRequests.containsKey(candidate)) continue;
      final request = _lookupWikidataEntityPhoto(candidate);
      _entityPhotoRequests[candidate] = request;
      request.then((photoUrl) {
        _entityPhotoRequests.remove(candidate);
        _entityPhotoCache[candidate] = photoUrl;
        if (mounted && _suggestions.contains(candidate)) setState(() {});
      });
    }
  }

  static const Set<String> _humanInstanceIds = <String>{'Q5'};

  String _normalizeLabel(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), '')
      .replaceAll(RegExp(r'\s+'), ' ');

  Future<String?> _lookupWikidataEntityPhoto(String name) async {
    try {
      final searchUri = Uri.https('www.wikidata.org', '/w/api.php', <String, String>{
        'action': 'wbsearchentities',
        'search': name,
        'language': 'pt',
        'uselang': 'pt',
        'format': 'json',
        'limit': '8',
      });
      final searchResponse = await http.get(searchUri, headers: _apiHeaders).timeout(const Duration(seconds: 4));
      if (searchResponse.statusCode != 200) return null;
      final searchJson = jsonDecode(utf8.decode(searchResponse.bodyBytes));
      final results = searchJson is Map ? searchJson['search'] : null;
      if (results is! List || results.isEmpty) return null;

      final normalizedQuery = _normalizeLabel(name);
      final exactMatches = results.whereType<Map>().where((item) {
        final label = item['label']?.toString();
        if (label != null && _normalizeLabel(label) == normalizedQuery) return true;
        final aliases = item['aliases'];
        if (aliases is List) {
          for (final alias in aliases) {
            if (_normalizeLabel(alias.toString()) == normalizedQuery) return true;
          }
        }
        return false;
      }).toList(growable: false);
      if (exactMatches.isEmpty) return null;

      final ids = exactMatches
          .map((item) => item['id']?.toString() ?? '')
          .where((id) => RegExp(r'^Q\d+$').hasMatch(id))
          .take(5)
          .toList(growable: false);
      if (ids.isEmpty) return null;

      final entityUri = Uri.https('www.wikidata.org', '/w/api.php', <String, String>{
        'action': 'wbgetentities',
        'ids': ids.join('|'),
        'props': 'claims|labels',
        'format': 'json',
      });
      final entityResponse = await http.get(entityUri, headers: _apiHeaders).timeout(const Duration(seconds: 4));
      if (entityResponse.statusCode != 200) return null;
      final entityJson = jsonDecode(utf8.decode(entityResponse.bodyBytes));
      final entities = entityJson is Map ? entityJson['entities'] : null;
      if (entities is! Map) return null;

      String? imageTitle;
      for (final id in ids) {
        final entity = entities[id];
        if (entity is! Map) continue;
        final claims = entity['claims'];
        if (claims is! Map) continue;
        final instanceClaims = claims['P31'];
        final isHuman = instanceClaims is List && instanceClaims.any((claim) {
          final mainsnak = claim is Map ? claim['mainsnak'] : null;
          final data = mainsnak is Map ? mainsnak['datavalue'] : null;
          final value = data is Map ? data['value'] : null;
          final entityId = value is Map ? value['id']?.toString() : null;
          return entityId != null && _humanInstanceIds.contains(entityId);
        });
        if (!isHuman) continue;
        final imageClaims = claims['P18'];
        if (imageClaims is List && imageClaims.isNotEmpty) {
          final first = imageClaims.first;
          final mainsnak = first is Map ? first['mainsnak'] : null;
          final data = mainsnak is Map ? mainsnak['datavalue'] : null;
          final value = data is Map ? data['value'] : null;
          if (value is String && value.trim().isNotEmpty) {
            imageTitle = value;
            break;
          }
        }
      }
      if (imageTitle == null) return null;

      final commonsUri = Uri.https('commons.wikimedia.org', '/w/api.php', <String, String>{
        'action': 'query',
        'format': 'json',
        'prop': 'imageinfo',
        'iiprop': 'url',
        'iiurlwidth': '96',
        'titles': 'File:$imageTitle',
      });
      final imageResponse = await http.get(commonsUri, headers: _apiHeaders).timeout(const Duration(seconds: 4));
      if (imageResponse.statusCode != 200) return null;
      final imageJson = jsonDecode(utf8.decode(imageResponse.bodyBytes));
      final pages = ((imageJson is Map ? imageJson['query'] : null) as Map?)?['pages'];
      if (pages is! Map || pages.isEmpty) return null;
      final page = pages.values.first;
      if (page is! Map) return null;
      final imageInfo = page['imageinfo'];
      if (imageInfo is! List || imageInfo.isEmpty || imageInfo.first is! Map) return null;
      final firstInfo = imageInfo.first as Map;
      final thumb = firstInfo['thumburl']?.toString();
      final original = firstInfo['url']?.toString();
      return (thumb != null && thumb.startsWith('https://'))
          ? thumb
          : ((original != null && original.startsWith('https://')) ? original : null);
    } catch (_) {
      return null;
    }
  }

  Widget _suggestionLeading(String suggestion, Color muted) {
    if (_looksLikeUrl(suggestion)) {
      final uri = Uri.tryParse(_normalizeUrl(suggestion));
      if (uri != null && uri.host.isNotEmpty) {
        final favicon = 'https://www.google.com/s2/favicons?domain=${Uri.encodeComponent(uri.host)}&sz=64';
        return _FaviconIcon(url: favicon, fallback: AppIcons.globe, muted: muted);
      }
    }
    return AppMaterialIcon(AppIcons.magnifyingGlass, color: muted, size: 20);
  }

  Widget? _suggestionTrailingPhoto(String suggestion) {
    final photo = _entityPhotoCache[suggestion];
    if (photo == null) return null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        photo,
        width: 40,
        height: 40,
        fit: BoxFit.cover,
        cacheWidth: 120,
        cacheHeight: 120,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      ),
    );
  }

  Widget _clearButton(Color muted) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 2, end: 4),
      child: Tooltip(
        message: appText('clear', context),
        child: Material(
          color: settingsCardColor(context),
          borderRadius: BorderRadius.circular(8),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () {
              _controller.clear();
              _suggestions = <String>[];
              _debounce?.cancel();
              _focusNode.requestFocus();
            },
            child: SizedBox(
              width: 36,
              height: 36,
              child: Center(child: AppSvgIcon('close-circle', size: 18, color: muted)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _recentSites(Color text) {
    final recent = <ActivityEntry>[];
    final hosts = <String>{};
    for (final entry in activityController.entries) {
      if (entry.kind != ActivityKind.site) continue;
      final host = Uri.tryParse(entry.url)?.host.toLowerCase() ?? '';
      if (host.isEmpty || !hosts.add(host)) continue;
      recent.add(entry);
      if (recent.length >= 10) break;
    }
    if (recent.isEmpty) return const SizedBox.shrink();

    final muted = mutedText(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 5, 6, 11),
            child: Text(
              appText('visited_sites', context),
              style: TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
          SizedBox(
            height: 84,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 3),
              itemCount: recent.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final entry = recent[index];
                final host = (Uri.tryParse(entry.url)?.host ?? entry.url)
                    .replaceFirst(RegExp(r'^www\.'), '');
                final label = host.isNotEmpty ? host : entry.title;
                return SizedBox(
                  width: 62,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => openOrbitTab(context, entry.url, title: entry.title),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(
                            color: settingsCardColor(context),
                            shape: BoxShape.circle,
                            border: Border.all(color: lineColor(context), width: .8),
                          ),
                          alignment: Alignment.center,
                          child: ClipOval(
                            child: SizedBox(
                              width: 28,
                              height: 28,
                              child: Center(child: _pageFavicon(entry.url, muted)),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: text, fontSize: 10.5, fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _recentSearches(List<String> queries, Color text, Color muted) {
    if (queries.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _searchSectionLabel(appText('recent_searches', context)),
        _settingsStyleSearchCard(
          itemCount: queries.length,
          itemBuilder: (index) {
            final query = queries[index];
            return _settingsStyleSearchRow(
              leading: AppMaterialIcon(
                AppIcons.clockCounterClockwise,
                color: muted,
                size: 20,
              ),
              title: Text(
                query,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: text, fontSize: 14),
              ),
              onTap: () => _submitSelectedSearch(query),
              trailing: IconButton(
                tooltip: appText('fill_search', context),
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(width: 38, height: 38),
                padding: EdgeInsets.zero,
                icon: AppSvgIcon('suggestion-arrow', color: muted, size: 20),
                onPressed: () => _fillText(query),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _suggestionList(Color text, Color muted) {
    if (_suggestions.isEmpty) return const SizedBox.shrink();
    return _settingsStyleSearchCard(
      itemCount: _suggestions.length,
      itemBuilder: (index) {
        final suggestion = _suggestions[index];
        final photo = _suggestionTrailingPhoto(suggestion);
        return _settingsStyleSearchRow(
          leading: _suggestionLeading(suggestion, muted),
          title: Text(
            suggestion,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: text, fontSize: 14, height: 1.25),
          ),
          onTap: () => _submitSelectedSearch(suggestion),
          trailing: photo ?? IconButton(
            tooltip: appText('fill_search', context),
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 38, height: 38),
            padding: EdgeInsets.zero,
            icon: AppSvgIcon('suggestion-arrow', color: muted, size: 20),
            onPressed: () => _fillText(suggestion),
          ),
          minHeight: 60,
        );
      },
    );
  }

  Widget _searchSectionLabel(String label) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 9),
        child: Text(
          label,
          style: TextStyle(
            color: mutedText(context),
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            letterSpacing: .15,
          ),
        ),
      );

  Widget _settingsStyleSearchCard({
    required int itemCount,
    required Widget Function(int index) itemBuilder,
  }) {
    final radius = itemCount == 1 ? 30.0 : 22.0;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: settingsCardColor(context),
        borderRadius: BorderRadius.circular(radius),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < itemCount; index++) ...[
            if (index > 0)
              Container(
                height: 3,
                color: pageBg(context),
              ),
            itemBuilder(index),
          ],
        ],
      ),
    );
  }

  Widget _settingsStyleSearchRow({
    required Widget leading,
    required Widget title,
    required VoidCallback onTap,
    Widget? trailing,
    double minHeight = 56,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                SizedBox(
                  width: 28,
                  child: Center(child: leading),
                ),
                const SizedBox(width: 12),
                Expanded(child: title),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  trailing,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = pageBg(context);
    final text = mainText(context);
    final muted = mutedText(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isDark
          ? SystemUiOverlayStyle.light.copyWith(statusBarColor: pageBg(context), statusBarIconBrightness: Brightness.light, systemNavigationBarColor: Colors.transparent, systemNavigationBarIconBrightness: Brightness.light, systemNavigationBarDividerColor: Colors.transparent, systemNavigationBarContrastEnforced: false)
          : SystemUiOverlayStyle.dark.copyWith(statusBarColor: pageBg(context), statusBarIconBrightness: Brightness.dark, systemNavigationBarColor: Colors.transparent, systemNavigationBarIconBrightness: Brightness.dark, systemNavigationBarDividerColor: Colors.transparent, systemNavigationBarContrastEnforced: false),
      child: Scaffold(
        backgroundColor: bg,
        body: SafeArea(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => FocusScope.of(context).unfocus(),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                  child: FadeTransition(
                    opacity: _searchEntranceFade,
                    child: ScaleTransition(
                      scale: _searchEntranceScale,
                      child: Hero(
                        tag: 'browseit-home-search-field',
                        child: Material(
                          color: pillColor(context),
                          borderRadius: BorderRadius.circular(22),
                          clipBehavior: Clip.antiAlias,
                          child: SizedBox(
                            height: 44,
                            child: Row(
                              children: [
                                const SizedBox(width: 2),
                                _searchEngineButton(muted),
                                Expanded(
                                  child: TextField(
                                    controller: _controller,
                                    focusNode: _focusNode,
                                    textInputAction: TextInputAction.search,
                                    textAlignVertical: TextAlignVertical.center,
                                    style: TextStyle(color: text, fontSize: 14),
                                    cursorColor: accentColor(context),
                                    onSubmitted: _submitSelectedSearch,
                                    decoration: InputDecoration(
                                      hintText: appText('search_hint', context),
                                      hintStyle: TextStyle(color: muted, fontSize: 14),
                                      contentPadding: EdgeInsets.zero,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      isDense: true,
                                      isCollapsed: true,
                                    ),
                                  ),
                                ),
                                if (_controller.text.isNotEmpty) _clearButton(muted),
                                const SizedBox(width: 5),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (!widget.isIncognito) _searchModeTabs(context, text, muted),
                Expanded(
                  child: AnimatedBuilder(
                    animation: Listenable.merge([
                      tabsController,
                      searchHistoryController,
                      activityController,
                      browserFaviconCache,
                    ]),
                    builder: (context, _) {
                      final activeTab = tabsController.activeTab;
                      final showPageCard = widget.showCurrentPageCard && _isWebTab(activeTab);
                      final isEmpty = _controller.text.trim().isEmpty;
                      final queries = widget.isIncognito ? const <String>[] : searchHistoryController.queries;
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        children: [
                          if (showPageCard) _currentPageCard(activeTab!, text, muted),
                          if (isEmpty && !_aiMode) _recentSites(text),
                          if (isEmpty && !_aiMode) _recentSearches(queries, text, muted),
                          if (!isEmpty) _suggestionList(text, muted),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FaviconIcon extends StatelessWidget {
  const _FaviconIcon({required this.url, required this.fallback, required this.muted});
  final String url;
  final IconData fallback;
  final Color muted;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.network(
          url,
          width: 24,
          height: 24,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => AppMaterialIcon(fallback, color: muted),
        ),
      );
}