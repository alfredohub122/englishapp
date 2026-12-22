import 'dart:convert';
import 'dart:math' as math;

import '../shell/slide_up_push_route.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../auth_service.dart';
import '../localization.dart';
import '../models.dart';
import '../shell/browser_navigation.dart';
import '../home_appearance_preferences.dart';
import '../shell/shell_tab_request.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/looply_dialog.dart';
import 'browseit_ai_screen.dart';
import '../services/news_service.dart';
import 'news_feed_section.dart';
import 'profile_screen.dart';
import 'search_screen.dart';
import 'tools_screen.dart';
import 'all_sites_screen.dart';
import 'media_library_screen.dart';
import '../widgets/brand_svg_icon.dart';
import '../widgets/search_engine_picker.dart';
import '../widgets/category_pill.dart';
import '../widgets/staggered_tab_item.dart';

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
  HomeScreenState createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> {
  int _section = 0;

  /// Used by the shell when closing an active site: the morph target must be
  /// visible on Home even when the browser was opened from the Tools tab.
  void showHomeSection() {
    if (_section == 0 || !mounted) return;
    setState(() => _section = 0);
  }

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
            isActive: _section == 0,
            tabCounterKey: widget.newTabButtonKey,
            onOpenTabs: widget.onOpenTabs,
          ),
          ToolsScreen(previewKeys: widget.recentTabPreviewKeys, isActive: _section == 1),
          ProfileScreen(isActive: _section == 2),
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
    required this.isActive,
    this.tabCounterKey,
    this.onOpenTabs,
  });
  final bool isActive;
  final GlobalKey? tabCounterKey;
  final VoidCallback? onOpenTabs;

  @override
  State<_HomeLanding> createState() => _HomeLandingState();
}

class _HomeLandingState extends State<_HomeLanding> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _homeScroll = ScrollController();
  final GlobalKey<NewsFeedSectionState> _newsFeedKey = GlobalKey<NewsFeedSectionState>();
  final GlobalKey _headerBackgroundKey = GlobalKey();
  final GlobalKey _homeStackKey = GlobalKey();
  bool _hasScrolled = false;
  String _newsCategory = 'Para si';
  double _headerBackgroundHeight = 560;
  static const List<String> _newsCategories = NewsService.categories;

  @override
  void initState() {
    super.initState();
    _homeScroll.addListener(_onHomeScroll);
    loadHomeAppearancePreferences();
  }

  void _measureHeaderBackground() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final siteObject = _headerBackgroundKey.currentContext?.findRenderObject();
      final stackObject = _homeStackKey.currentContext?.findRenderObject();
      if (siteObject is! RenderBox || stackObject is! RenderBox ||
          !siteObject.attached || !stackObject.attached || siteObject.size.isEmpty) {
        return;
      }
      final siteTop = siteObject.localToGlobal(Offset.zero, ancestor: stackObject).dy;
      final nextHeight = siteTop + siteObject.size.height * .5;
      if ((nextHeight - _headerBackgroundHeight).abs() > 1 && mounted) {
        setState(() => _headerBackgroundHeight = nextHeight);
      }
    });
  }

  void _onHomeScroll() {
    if (!_homeScroll.hasClients) return;
    final next = _homeScroll.offset > 2;
    if (next != _hasScrolled && mounted) setState(() => _hasScrolled = next);
    if (_homeScroll.position.extentAfter < 620) {
      _newsFeedKey.currentState?.loadMoreIfNeeded();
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final statusInset = MediaQuery.of(context).padding.top;
    final statusBarIsTransparent = widget.isActive && !_hasScrolled;

    // O home_header.png existente é mantido no tema escuro. O tema claro usa
    // home_header_light.png, independente do estado de scroll.
    final String homeHeaderAsset = isDark
        ? 'assets/images/home_header.png'
        : 'assets/images/home_header_light.png';

    final systemOverlay = (isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark)
        .copyWith(
      statusBarColor: statusBarIsTransparent ? Colors.transparent : bg,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
    );
    _measureHeaderBackground();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemOverlay,
      child: SafeArea(
        top: false,
        bottom: false,
        child: Stack(
          key: _homeStackKey,
          children: [
            // O cabeçalho muda automaticamente conforme o tema ativo. Se o
            // asset claro ainda não estiver instalado, usa o cabeçalho legado
            // como fallback para evitar uma imagem em falta no ecrã inicial.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: _headerBackgroundHeight,
              child: IgnorePointer(
                child: Opacity(
                  opacity: .82,
                  child: ShaderMask(
                    shaderCallback: (rect) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.white, Colors.transparent],
                      stops: [0.55, 1.0],
                    ).createShader(rect),
                    blendMode: BlendMode.dstIn,
                    child: Image.asset(
                      homeHeaderAsset,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: _headerBackgroundHeight,
                      gaplessPlayback: true,
                      errorBuilder: (context, error, stackTrace) => Image.asset(
                        'assets/images/home_header.png',
                        fit: BoxFit.cover,
                        width: double.infinity,
                        height: _headerBackgroundHeight,
                        gaplessPlayback: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Column(
              children: [
                StaggeredTabItem(
                  active: widget.isActive,
                  index: 0,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 190),
                    curve: Curves.easeOut,
                    color: _hasScrolled ? bg : Colors.transparent,
                    child: Container(
                      decoration: BoxDecoration(
                        border: _hasScrolled
                            ? Border(bottom: BorderSide(color: line.withOpacity(.7), width: .7))
                            : null,
                      ),
                      padding: EdgeInsets.fromLTRB(18, statusInset + 8, 18, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: _openSearch,
                              child: Hero(
                                tag: 'browseit-home-search-field',
                                child: Material(
                                  color: settingsCardColor(context),
                                  borderRadius: BorderRadius.circular(10),
                                  clipBehavior: Clip.antiAlias,
                                  child: SizedBox(
                                    height: 44,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 11),
                                      child: Row(
                                        children: [
                                          _searchEngineIcon(context),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Text(
                                              appText('search_hint', context),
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
                  ),
                ),
                Expanded(
                  child: CustomScrollView(
                    controller: _homeScroll,
                    physics: const ClampingScrollPhysics(),
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 2, 18, 0),
                        sliver: SliverToBoxAdapter(
                          child: ValueListenableBuilder<bool>(
                            valueListenable: homeSitesVisible,
                            builder: (context, visible, _) {
                              if (!visible) return const SizedBox.shrink();
                              return StaggeredTabItem(
                                active: widget.isActive,
                                index: 1,
                                child: _HomeSitesSection(
                                  sectionKey: _headerBackgroundKey,
                                  onOpenSite: (site) {
                                    if (site.url == 'browseit://ai') {
                                      Navigator.of(context).push<void>(
                                        BrowseItAiOverlayRoute<void>(builder: (_) => const BrowseItAiScreen()),
                                      );
                                    } else {
                                      openOrbitTab(context, site.url, title: site.name);
                                    }
                                  },
                                  onOpenAll: () => _showAllSitesSheet(context),
                                  onOpenMusic: () => Navigator.of(context).push<void>(
                                    BrowseItSlideUpRoute<void>(
                                      builder: (_) => MediaLibraryScreen(kind: 'audio', title: appText('library', context)),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      SliverPersistentHeader(
                        pinned: true,
                        delegate: _NewsCategoryHeaderDelegate(
                          height: 52,
                          backgroundColor: bg,
                          dividerColor: line.withOpacity(_hasScrolled ? .65 : .18),
                          child: StaggeredTabItem(
                            active: widget.isActive,
                            index: 2,
                            child: Row(children: [
                              Expanded(
                                child: BrowseItUnderlineTabs(
                                  categories: _newsCategories,
                                  displayLabels: _newsCategories.map((category) => newsCategoryText(category, context)).toList(growable: false),
                                  selected: _newsCategory,
                                  onSelected: (category) => setState(() => _newsCategory = category),
                                  height: 48,
                                  labelPadding: const EdgeInsets.symmetric(horizontal: 11),
                                ),
                              ),
                            ]),
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(0, 18, 0, 0),
                        sliver: NewsFeedSection(
                          key: _newsFeedKey,
                          isScrolled: _hasScrolled,
                          category: _newsCategory,
                          showCategoryBar: false,
                        ),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 30)),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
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
        vertical: math.max(0.0, (extent - 44) / 2).toDouble(),
      ),
      child: SizedBox(height: 44, child: child),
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
    builder: (sheetContext) => FractionallySizedBox(
      heightFactor: .94,
      child: BrowseItModalSurface(
        backgroundColor: pageBg(sheetContext),
        safeArea: false,
        child: SafeArea(
          top: false,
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

    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          border: Border(top: BorderSide(color: line.withOpacity(.7), width: .7)),
        ),
        padding: const EdgeInsets.fromLTRB(13, 5, 13, 4),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final slotWidth = constraints.maxWidth / items.length;
            final safeIndex = selectedIndex.clamp(0, items.length - 1);
            return SizedBox(
              height: 48,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 310),
                    curve: Curves.easeInOutCubicEmphasized,
                    left: slotWidth * safeIndex + (slotWidth - 68) / 2,
                    top: 4,
                    width: 68,
                    height: 40,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: pillColor(context),
                        borderRadius: BorderRadius.circular(22),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < items.length; i++)
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => onSelected(i),
                            child: SizedBox(
                              height: 48,
                              child: Center(
                                child: _AnimatedPrimaryNavIcon(
                                  key: ValueKey<int>(i),
                                  icon: i == safeIndex ? items[i].$2 : items[i].$1,
                                  selected: i == safeIndex,
                                  color: text,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _HomeSitesSection extends StatelessWidget {
  const _HomeSitesSection({required this.onOpenSite, required this.onOpenAll, required this.onOpenMusic, this.sectionKey});
  final ValueChanged<QuickSite> onOpenSite;
  final VoidCallback onOpenAll;
  final VoidCallback onOpenMusic;
  final Key? sectionKey;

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
                Expanded(child: Text(appText('sites', context), style: TextStyle(color: mainText(context), fontSize: 16, fontWeight: FontWeight.w700))),
                GestureDetector(onTap: onOpenAll, child: Row(children: [Text(appText('more', context), style: TextStyle(color: mutedText(context), fontSize: 12)), const SizedBox(width: 3), AppSvgIcon('chevron-right', size: 16, color: mutedText(context))])),
              ]),
            ),
            Container(
              key: sectionKey,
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
                  _HomeActionTile(title: appText('music', context), icon: 'music', color: const Color(0xFFE84F78), onTap: onOpenMusic),
                  _HomeActionTile(title: appText('more', context), icon: 'more', color: const Color(0xFF64748B), onTap: onOpenAll),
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

class _AnimatedPrimaryNavIcon extends StatelessWidget {
  const _AnimatedPrimaryNavIcon({super.key, required this.icon, required this.selected, required this.color});
  final String icon;
  final bool selected;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 230),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => ScaleTransition(
        scale: Tween<double>(begin: .72, end: 1).animate(animation),
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: AppSvgIcon(
        icon,
        key: ValueKey<String>(icon),
        size: selected ? 26 : 24,
        color: color,
        preserveDuotone: selected,
      ),
    );
  }
}
