import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show Rect;
import 'dart:convert';

import '../shell/slide_up_push_route.dart';

import 'package:material_ui/material_ui.dart';

import '../auth_service.dart';
import '../localization.dart';
import '../models.dart';
import '../shell/browser_navigation.dart';
import '../shell/shell_tab_request.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/looply_dialog.dart';
import 'browseit_ai_screen.dart';
import 'news_feed_section.dart';
import 'profile_screen.dart';
import 'search_screen.dart';
import 'tools_screen.dart';
import 'all_sites_screen.dart';
import 'media_library_screen.dart';
import '../widgets/brand_svg_icon.dart';
import '../widgets/search_engine_picker.dart';
import '../widgets/category_pill.dart';
import '../widgets/looply_loader.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.onOpenTabs,
    this.onNewTab,
    this.onOpenUtilities,
    this.onHome,
    this.newTabButtonKey,
    required this.recentTabPreviewKeys,
  });

  // A navegação principal está limitada a Início, Tools e Profile.
  final VoidCallback? onOpenTabs;
  final VoidCallback? onNewTab;
  final VoidCallback? onOpenUtilities;
  final VoidCallback? onHome;
  final GlobalKey? newTabButtonKey;
  final Map<String, GlobalKey> recentTabPreviewKeys;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _section = 0;

  void _selectSection(int index) {
    if (_section == index) return;
    setState(() => _section = index);
  }

  @override
  Widget build(BuildContext context) {
    final bg = pageBg(context);
    return Scaffold(
      backgroundColor: bg,
      body: IndexedStack(
        index: _section,
        children: [
          _HomeLanding(
            previewKeys: widget.recentTabPreviewKeys,
            tabCounterKey: widget.newTabButtonKey,
            onOpenTabs: widget.onOpenTabs,
          ),
          const ToolsScreen(),
          const ProfileScreen(),
        ],
      ),
      bottomNavigationBar: _PrimaryBottomBar(
        selectedIndex: _section,
        onSelected: _selectSection,
      ),
    );
  }
}

class _HomeLanding extends StatefulWidget {
  const _HomeLanding({
    required this.previewKeys,
    this.tabCounterKey,
    this.onOpenTabs,
  });
  final Map<String, GlobalKey> previewKeys;
  final GlobalKey? tabCounterKey;
  final VoidCallback? onOpenTabs;

  @override
  State<_HomeLanding> createState() => _HomeLandingState();
}

class _HomeLandingState extends State<_HomeLanding> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _homeScroll = ScrollController();
  final GlobalKey<NewsFeedSectionState> _newsFeedKey = GlobalKey<NewsFeedSectionState>();
  bool _hasScrolled = false;
  bool _refreshing = false;
  bool _pullStartedAtTop = false;
  double _pullDistance = 0;
  String _newsCategory = 'Para si';
  static const List<String> _newsCategories = <String>['Para si', 'Vídeo curto', 'Futebol', 'Política', 'Sociedade'];

  @override
  void initState() {
    super.initState();
    _homeScroll.addListener(_onHomeScroll);
  }

  void _onHomeScroll() {
    if (!_homeScroll.hasClients) return;
    final next = _homeScroll.offset > 2;
    if (next != _hasScrolled && mounted) setState(() => _hasScrolled = next);
    if (_homeScroll.position.extentAfter < 620) {
      _newsFeedKey.currentState?.loadMoreIfNeeded();
    }
  }

  bool _handleHomeScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;

    if (notification is ScrollStartNotification) {
      _pullStartedAtTop =
          notification.metrics.pixels <= notification.metrics.minScrollExtent + .5;
      _pullDistance = 0;
    }

    if (!_refreshing && notification is ScrollUpdateNotification &&
        notification.dragDetails != null &&
        notification.metrics.axisDirection == AxisDirection.down) {
      final distance = notification.metrics.minScrollExtent -
          notification.metrics.pixels;
      if (distance > 0) {
        _pullStartedAtTop = true;
        _setPullDistance(distance);
      }
    }

    if (!_refreshing && notification is OverscrollNotification &&
        notification.dragDetails != null &&
        notification.metrics.axisDirection == AxisDirection.down &&
        notification.overscroll < 0) {
      _pullStartedAtTop = true;
      _setPullDistance(_pullDistance + notification.overscroll.abs());
    }

    if (notification is ScrollEndNotification && _pullStartedAtTop) {
      final shouldRefresh = _pullDistance >= 68 && !_refreshing;
      _pullStartedAtTop = false;
      if (shouldRefresh) {
        unawaited(_refreshHomeFeed());
      } else if (_pullDistance > 0 && mounted) {
        setState(() => _pullDistance = 0);
      }
    }
    return false;
  }

  void _setPullDistance(double value) {
    final next = value.clamp(0.0, 120.0).toDouble();
    if ((next - _pullDistance).abs() < 1 || !mounted) return;
    setState(() => _pullDistance = next);
  }

  Future<void> _refreshHomeFeed() async {
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
      _pullDistance = 0;
    });
    try {
      await _newsFeedKey.currentState?.refresh();
    } finally {
      if (mounted) {
        setState(() {
          _refreshing = false;
          _pullDistance = 0;
        });
      }
    }
  }

  @override
  void dispose() {
    _homeScroll.removeListener(_onHomeScroll);
    _homeScroll.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _openSearch() {
    Navigator.of(context, rootNavigator: true).push<void>(
      BrowseItSlideUpRoute<void>(
        builder: (_) => SearchScreen(
          controller: _searchController,
          autoFocusDelay: Duration.zero,
        ),
      ),
    );
  }

  Widget _searchEngineIcon(BuildContext context) => Builder(
        builder: (buttonContext) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            final box = buttonContext.findRenderObject() as RenderBox?;
            final rect = box == null ? null : (box.localToGlobal(Offset.zero) & box.size);
            showSearchEnginePicker(buttonContext, anchorRect: rect);
          },
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: ValueListenableBuilder<SearchEngine>(
              valueListenable: activeSearchEngine,
              builder: (context, engine, _) => BrandSvgIcon(
                folder: 'search-engines',
                name: engine.name.toLowerCase().replaceAll(' ', '-'),
                size: 24,
                fallback: 'search-engine',
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final bg = pageBg(context);
    final text = mainText(context);
    final muted = mutedText(context);
    final line = lineColor(context);
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              border: _hasScrolled
                  ? Border(bottom: BorderSide(color: line.withOpacity(.7), width: .7))
                  : null,
            ),
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: _openSearch,
                    child: Container(
                      height: 44,
                      decoration: BoxDecoration(
                        color: settingsCardColor(context),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 11),
                      child: Row(
                        children: [
                          _searchEngineIcon(context),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              appText('search_hint'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: muted, fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedBuilder(
                  animation: tabsController,
                  builder: (context, _) {
                    final count = tabsController.count;
                    return GestureDetector(
                      key: widget.tabCounterKey,
                      onTap: widget.onOpenTabs,
                      behavior: HitTestBehavior.opaque,
                      child: SizedBox(
                        width: 30,
                        height: 34,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            AppSvgIcon('tabs-counter', size: 27, color: text),
                            Padding(
                              padding: const EdgeInsets.only(top: 1),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  count > 99 ? '99+' : '$count',
                                  style: TextStyle(
                                    color: text,
                                    fontSize: count > 99 ? 8.5 : 11,
                                    fontWeight: FontWeight.w700,
                                    height: 1,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: _handleHomeScrollNotification,
              child: CustomScrollView(
                controller: _homeScroll,
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(18, 2, 18, 0),
                    sliver: SliverToBoxAdapter(
                      child: _HomeSitesSection(
                        onOpenSite: (site) {
                          if (site.url == 'browseit://ai') {
                            Navigator.of(context).push<void>(
                              BrowseItSlideUpRoute<void>(
                                builder: (_) => const BrowseItAiScreen(),
                              ),
                            );
                          } else {
                            openOrbitTab(context, site.url, title: site.name);
                          }
                        },
                        onOpenAll: () => _showAllSitesSheet(context),
                        onOpenMusic: () => Navigator.of(context).push<void>(
                          BrowseItSlideUpRoute<void>(
                            builder: (_) => const MediaLibraryScreen(
                              kind: 'audio',
                              title: 'Biblioteca',
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 170),
                      curve: Curves.easeOutCubic,
                      height: _refreshing || _pullDistance > 1 ? 58 : 0,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 140),
                        opacity: _refreshing
                            ? 1.0
                            : (_pullDistance / 68).clamp(0.0, 1.0).toDouble(),
                        child: const Center(
                          child: BrowseItLoader(size: 48, strokeWidth: 5),
                        ),
                      ),
                    ),
                  ),
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: _NewsCategoryHeaderDelegate(
                      height: 52,
                      backgroundColor: bg,
                      dividerColor: line.withOpacity(_hasScrolled ? .65 : .18),
                      child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 13),
                          itemCount: _newsCategories.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 3),
                          itemBuilder: (context, index) {
                            final category = _newsCategories[index];
                            return BrowseItCategoryPill(
                              label: category,
                              selected: _newsCategory == category,
                              onTap: () => setState(() => _newsCategory = category),
                            );
                          },
                        ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 15, 18, 0),
                      child: RecentTabPreviewsCard(
                        previewKeys: widget.previewKeys,
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: AnimatedPadding(
                      duration: const Duration(milliseconds: 420),
                      curve: Curves.easeInOutCubic,
                      padding: EdgeInsets.fromLTRB(
                        _hasScrolled ? 0 : 18,
                        18,
                        _hasScrolled ? 0 : 18,
                        0,
                      ),
                      child: NewsFeedSection(
                        key: _newsFeedKey,
                        isScrolled: _hasScrolled,
                        category: _newsCategory,
                        showCategoryBar: false,
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 30)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

}


class _NewsCategoryHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _NewsCategoryHeaderDelegate({
    required this.height,
    required this.backgroundColor,
    required this.dividerColor,
    required this.child,
  });

  final double height;
  final Color backgroundColor;
  final Color dividerColor;
  final Widget child;

  @override
  double get minExtent => height - 8;

  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    final extent = (maxExtent - shrinkOffset).clamp(minExtent, maxExtent);
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border(bottom: BorderSide(color: dividerColor, width: .7)),
      ),
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(
        vertical: math.max(0.0, (extent - 38) / 2).toDouble(),
      ),
      child: SizedBox(height: 38, child: child),
    );
  }

  @override
  bool shouldRebuild(covariant _NewsCategoryHeaderDelegate oldDelegate) =>
      height != oldDelegate.height ||
      backgroundColor != oldDelegate.backgroundColor ||
      dividerColor != oldDelegate.dividerColor ||
      child != oldDelegate.child;
}


Future<void> _showAllSitesSheet(BuildContext context) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withOpacity(.54),
    showDragHandle: false,
    builder: (sheetContext) => LooplyModalSystemBar(
      navigationBarColor: pageBg(sheetContext),
      child: FractionallySizedBox(
        heightFactor: .94,
        child: Container(
          decoration: BoxDecoration(
            color: pageBg(sheetContext),
            border: Border.all(color: lineColor(sheetContext).withOpacity(.65), width: .8),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(13)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 9, bottom: 5),
                child: Container(
                  width: 34,
                  height: 4,
                  decoration: BoxDecoration(
                    color: mutedText(sheetContext).withOpacity(.45),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const Expanded(child: AllSitesScreen()),
            ],
          ),
        ),
      ),
    ),
  );
}

class _PrimaryBottomBar extends StatelessWidget {
  const _PrimaryBottomBar({required this.selectedIndex, required this.onSelected});
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final bg = pageBg(context);
    final text = mainText(context);
    final line = lineColor(context);
    const items = <(String, String)>[
      ('home', 'home-bold'),
      ('tools', 'tools-bold'),
      ('profile', 'profile-bold'),
    ];
    return SafeArea(top: false, child: Container(
      decoration: BoxDecoration(color: bg, border: Border(top: BorderSide(color: line.withOpacity(.7), width: .7))),
      padding: const EdgeInsets.fromLTRB(13, 5, 13, 4),
      child: Row(children: [
        for (var i = 0; i < items.length; i++) Expanded(child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onSelected(i),
          child: SizedBox(height: 48, child: Center(child: AnimatedContainer(
            duration: const Duration(milliseconds: 230),
            curve: Curves.easeOutCubic,
            width: i == selectedIndex ? 68 : 48,
            height: 40,
            decoration: BoxDecoration(color: i == selectedIndex ? pillColor(context) : Colors.transparent, borderRadius: BorderRadius.circular(22)),
            child: Center(child: AppSvgIcon(i == selectedIndex ? items[i].$2 : items[i].$1, size: 25, color: text)),
          ))),
        )),
      ]),
    ));
  }
}

class _HomeSitesSection extends StatelessWidget {
  const _HomeSitesSection({required this.onOpenSite, required this.onOpenAll, required this.onOpenMusic});
  final ValueChanged<QuickSite> onOpenSite;
  final VoidCallback onOpenAll;
  final VoidCallback onOpenMusic;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: customSitesController,
        builder: (context, _) {
          const featuredHosts = <String>[
            'facebook.com', 'x.com', 'vimeo.com', 'google.com', 'wikipedia.org', 'bbc.com', 'browseit://ai',
          ];
          final available = <QuickSite>[...allSites, ...customSitesController.sites];
          final unique = <QuickSite>[];
          for (final host in featuredHosts) {
            QuickSite? match;
            for (final site in available) {
              final siteHost = Uri.tryParse(site.url)?.host.toLowerCase() ?? '';
              if ((host == 'browseit://ai' && site.url == host) || (host != 'browseit://ai' && (siteHost == host || siteHost.endsWith('.$host')))) {
                match = site;
                break;
              }
            }
            if (match != null) unique.add(match);
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 1, 4, 8),
              child: Row(children: [
                Expanded(child: Text('Sites', style: TextStyle(color: mainText(context), fontSize: 16, fontWeight: FontWeight.w700))),
                GestureDetector(onTap: onOpenAll, child: Row(children: [Text('Mais', style: TextStyle(color: mutedText(context), fontSize: 12)), const SizedBox(width: 3), AppSvgIcon('chevron-right', size: 16, color: mutedText(context))])),
              ]),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(5, 10, 5, 8),
              decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(20)),
              child: GridView.count(
                crossAxisCount: 5,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 2,
                childAspectRatio: .82,
                children: [
                  for (final site in unique) _HomeSiteTile(site: site, onTap: () => onOpenSite(site)),
                  _HomeActionTile(title: 'Música', icon: 'music', color: const Color(0xFFE84F78), onTap: onOpenMusic),
                  _HomeActionTile(title: 'Mais', icon: 'more', color: const Color(0xFF64748B), onTap: onOpenAll),
                ],
              ),
            ),
          ]);
        },
      );
}

class _HomeSiteTile extends StatelessWidget {
  const _HomeSiteTile({required this.site, required this.onTap});
  final QuickSite site;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(site.url);
    final host = uri?.host ?? '';
    final fav = site.faviconUrl ?? (host.isEmpty ? '' : 'https://www.google.com/s2/favicons?domain=${Uri.encodeComponent(host)}&sz=128');
    Widget logo;
    if (site.url == 'browseit://ai') {
      logo = AppSvgIcon('ai-models', size: 34, color: accentColor(context));
    } else if (site.iconBase64 != null && site.iconBase64!.isNotEmpty) {
      try { logo = Image.memory(base64Decode(site.iconBase64!), width: 34, height: 34, fit: BoxFit.contain); }
      catch (_) { logo = AppSvgIcon('search-engine', size: 30, color: mutedText(context)); }
    } else if (site.assetPath != null && site.assetPath!.isNotEmpty) {
      logo = Image.asset(site.assetPath!, width: 34, height: 34, fit: BoxFit.contain, errorBuilder: (_, __, ___) => AppSvgIcon('search-engine', size: 30, color: mutedText(context)));
    } else {
      logo = Image.asset(faviconAssetForUrl(site.url), width: 34, height: 34, fit: BoxFit.contain, errorBuilder: (_, __, ___) => Image.network(fav, width: 34, height: 34, fit: BoxFit.contain, errorBuilder: (_, __, ___) => AppSvgIcon('search-engine', size: 30, color: mutedText(context))));
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(mainAxisAlignment: MainAxisAlignment.start, children: [
        Container(width: 43, height: 43, decoration: BoxDecoration(color: settingsCardColor(context), shape: BoxShape.circle), alignment: Alignment.center, child: ClipOval(child: SizedBox(width: 34, height: 34, child: logo))),
        const SizedBox(height: 3),
        Text(site.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(color: mainText(context), fontSize: 10.5)),
      ]),
    );
  }
}

class _HomeActionTile extends StatelessWidget {
  const _HomeActionTile({required this.title, required this.icon, required this.color, required this.onTap});
  final String title, icon;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Column(children: [
          Container(width: 43, height: 43, decoration: BoxDecoration(color: color, shape: BoxShape.circle), alignment: Alignment.center, child: AppSvgIcon(icon, size: 24, color: Colors.white)),
          const SizedBox(height: 3),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 10.5)),
        ]),
      );
}

class RecentTabPreviewsCard extends StatefulWidget {
  const RecentTabPreviewsCard({
    super.key,
    required this.previewKeys,
  });

  final Map<String, GlobalKey> previewKeys;

  @override
  State<RecentTabPreviewsCard> createState() => _RecentTabPreviewsCardState();
}

class _RecentTabPreviewsCardState extends State<RecentTabPreviewsCard> {

  Rect? _rectFor(String id) {
    try {
      final box = widget.previewKeys[id]?.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached || !box.hasSize) return null;
      final origin = box.localToGlobal(Offset.zero);
      return origin & box.size;
    } catch (_) {
      return null;
    }
  }

  void _open(BrowserTab tab) {
    final image = tab.thumbnail;
    if (image == null || image.isEmpty) return;
    tabsController.activate(tab.id);
    ShellTabRequest.instance.requestBrowserFromPreview(
      tabId: tab.id,
      screenshot: image,
      sourceRect: _rectFor(tab.id),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: tabsController,
        builder: (context, _) {
          final visible = tabsController.tabs
              .where((tab) =>
                  tab.kind != TabKind.appScreen &&
                  !tab.isIncognito &&
                  tab.thumbnail != null &&
                  tab.thumbnail!.isNotEmpty)
              .toList()
            ..sort((a, b) => b.lastActivity.compareTo(a.lastActivity));
          final tabs = visible.take(10).toList(growable: false);
          widget.previewKeys.removeWhere((id, _) => !tabs.any((tab) => tab.id == id));
          if (tabs.isEmpty) return const SizedBox.shrink();

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(5, 1, 5, 9),
                child: Text(
                  'Recentes',
                  style: TextStyle(
                    color: mainText(context),
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: settingsCardColor(context),
                  borderRadius: BorderRadius.circular(29),
                ),
                child: SizedBox(
                  height: 122,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: tabs.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 11),
                    itemBuilder: (context, index) {
                      final tab = tabs[index];
                      final key = widget.previewKeys.putIfAbsent(tab.id, GlobalKey.new);
                      return GestureDetector(
                        key: key,
                        onTap: () => _open(tab),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(13),
                          child: SizedBox(
                            width: 92,
                            child: Image.memory(
                              tab.thumbnail!,
                              fit: BoxFit.cover,
                              gaplessPlayback: true,
                              filterQuality: FilterQuality.medium,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          );
        },
      );
}

