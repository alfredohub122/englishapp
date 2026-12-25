
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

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
import 'downloads_screen.dart';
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
import '../widgets/browseit_sites_weather_card.dart';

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

  final VoidCallback? onOpenTabs;
  final VoidCallback? onNewTab;
  final VoidCallback? onOpenUtilities;
  final VoidCallback? onHome;
  final GlobalKey? newTabButtonKey;
  final Map<String, GlobalKey> recentTabPreviewKeys;

  @override
  HomeScreenState createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  int _section = 0;
  int? _outgoingSection;
  late final AnimationController _sectionTransitionController;

  @override
  void initState() {
    super.initState();
    _sectionTransitionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 270),
      value: 1,
    );
  }

  @override
  void dispose() {
    _sectionTransitionController.dispose();
    super.dispose();
  }

  void _finishSectionTransition() {
    if (!mounted || _outgoingSection == null) return;
    setState(() => _outgoingSection = null);
  }

  Widget _sectionPage({
    required int index,
    required Widget child,
  }) {
    final incoming = index == _section;
    final outgoing = index == _outgoingSection;
    final visible = incoming || outgoing;

    return Offstage(
      offstage: !visible,
      child: TickerMode(
        enabled: visible,
        child: IgnorePointer(
          ignoring: !incoming,
          child: AnimatedBuilder(
            animation: _sectionTransitionController,
            child: child,
            builder: (context, page) {
              final progress = Curves.easeInOutCubic.transform(
                _sectionTransitionController.value,
              );
              final opacity = incoming ? progress : 1 - progress;
              final scale = incoming
                  ? .965 + (.035 * progress)
                  : 1 - (.025 * progress);
              return Opacity(
                opacity: opacity.clamp(0.0, 1.0).toDouble(),
                child: Transform.scale(
                  scale: scale,
                  alignment: Alignment.center,
                  child: page,
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  void showHomeSection() {
    if (_section == 0 || !mounted) return;
    _sectionTransitionController.stop();
    _sectionTransitionController.value = 1;
    setState(() {
      _outgoingSection = null;
      _section = 0;
    });
  }

  void _selectSection(int index) {
    if (_section == index) return;
    _sectionTransitionController.stop();
    setState(() {
      _outgoingSection = _section;
      _section = index;
    });
    _sectionTransitionController.forward(from: 0).whenComplete(_finishSectionTransition);
  }

  @override
  Widget build(BuildContext context) {
    final bg = pageBg(context);

    return Scaffold(
      backgroundColor: bg,

      // Permite que o conteúdo passe por baixo da barra inferior.
      extendBody: true,

      body: Stack(
        fit: StackFit.expand,
        children: [
          _sectionPage(
            index: 0,
            child: _HomeLanding(
              isActive: _section == 0,
              tabCounterKey: widget.newTabButtonKey,
              onOpenTabs: widget.onOpenTabs,
            ),
          ),
          _sectionPage(
            index: 1,
            child: ToolsScreen(
              previewKeys: widget.recentTabPreviewKeys,
              isActive: _section == 1,
            ),
          ),
          _sectionPage(
            index: 2,
            child: ProfileScreen(isActive: _section == 2),
          ),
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

  final GlobalKey<NewsFeedSectionState> _newsFeedKey =
      GlobalKey<NewsFeedSectionState>();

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

      final siteObject =
          _headerBackgroundKey.currentContext?.findRenderObject();

      final stackObject =
          _homeStackKey.currentContext?.findRenderObject();

      if (siteObject is! RenderBox ||
          stackObject is! RenderBox ||
          !siteObject.attached ||
          !stackObject.attached ||
          siteObject.size.isEmpty) {
        return;
      }

      final siteTop = siteObject.localToGlobal(
        Offset.zero,
        ancestor: stackObject,
      ).dy;

      final nextHeight = siteTop + siteObject.size.height * .5;

      if ((nextHeight - _headerBackgroundHeight).abs() > 1 && mounted) {
        setState(() => _headerBackgroundHeight = nextHeight);
      }
    });
  }

  void _onHomeScroll() {
    if (!_homeScroll.hasClients) return;

    final next = _homeScroll.offset > 2;

    if (next != _hasScrolled && mounted) {
      setState(() => _hasScrolled = next);
    }

    if (_homeScroll.position.extentAfter < 900) {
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
            final box =
                buttonContext.findRenderObject() as RenderBox?;

            final rect = box == null
                ? null
                : (box.localToGlobal(Offset.zero) & box.size);

            showSearchEnginePicker(
              buttonContext,
              anchorRect: rect,
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: ValueListenableBuilder<SearchEngine>(
              valueListenable: activeSearchEngine,
              builder: (context, engine, _) => BrandSvgIcon(
                folder: 'search-engines',
                name: engine.name
                    .toLowerCase()
                    .replaceAll(' ', '-'),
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

    final isDark =
        Theme.of(context).brightness == Brightness.dark;

    final statusInset = MediaQuery.viewPaddingOf(context).top;

    final systemOverlay = (isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark)
        .copyWith(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness:
          isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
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
            ValueListenableBuilder<bool>(
              valueListenable: homeHeaderWallpaperVisible,
              builder: (context, visible, _) {
                if (!visible) return const SizedBox.shrink();
                return Positioned(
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
                          'assets/images/home_header.png',
                          fit: BoxFit.cover,
                          width: double.infinity,
                          height: _headerBackgroundHeight,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),

            Column(
              children: [
                StaggeredTabItem(
                  active: widget.isActive,
                  index: 0,
                  child: ClipRect(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(
                        end: _hasScrolled ? 54 : 0,
                      ),
                      duration: const Duration(milliseconds: 190),
                      curve: Curves.easeOut,
                      builder: (context, blur, child) {
                        return BackdropFilter(
                          filter: ui.ImageFilter.blur(
                            sigmaX: blur,
                            sigmaY: blur,
                          ),
                          child: child,
                        );
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 190),
                        curve: Curves.easeOut,

                        // Material fosco, não uma superfície transparente.
                        color: _hasScrolled
                            ? bg.withOpacity(isDark ? .70 : .72)
                            : Colors.transparent,

                        child: Container(
                          decoration: BoxDecoration(
                            border: _hasScrolled
                                ? Border(
                                    bottom: BorderSide(
                                      color: line.withOpacity(.7),
                                      width: .7,
                                    ),
                                  )
                                : null,
                          ),
                          padding: EdgeInsets.fromLTRB(
                            18,
                            statusInset + 8,
                            18,
                            12,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  onTap: _openSearch,
                                  child: Hero(
                                    tag: 'browseit-home-search-field',
                                    child: Material(
                                      color: settingsCardColor(context),
                                      borderRadius:
                                          BorderRadius.circular(10),
                                      clipBehavior: Clip.antiAlias,
                                      child: SizedBox(
                                        height: 44,
                                        child: Padding(
                                          padding:
                                              const EdgeInsets.symmetric(
                                            horizontal: 11,
                                          ),
                                          child: Row(
                                            children: [
                                              _searchEngineIcon(context),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Text(
                                                  appText(
                                                    'search_hint',
                                                    context,
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: muted,
                                                    fontSize: 14,
                                                  ),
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
                                          AppSvgIcon(
                                            'tabs-counter',
                                            size: 27,
                                            color: text,
                                          ),
                                          Padding(
                                            padding:
                                                const EdgeInsets.only(top: 1),
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                count > 99
                                                    ? '99+'
                                                    : '$count',
                                                style: TextStyle(
                                                  color: text,
                                                  fontSize:
                                                      count > 99 ? 8.5 : 11,
                                                  fontWeight:
                                                      FontWeight.w700,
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
                  ),
                ),

                Expanded(
                  child: CustomScrollView(
                    controller: _homeScroll,
                    physics: const ClampingScrollPhysics(),
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          18,
                          2,
                          18,
                          0,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: ValueListenableBuilder<bool>(
                            valueListenable: homeSitesVisible,
                            builder: (context, visible, _) {
                              if (!visible) {
                                return const SizedBox.shrink();
                              }

                              return StaggeredTabItem(
                                active: widget.isActive,
                                index: 1,
                                child: _HomeSitesSection(
                                  sectionKey: _headerBackgroundKey,

                                  onOpenSite: (site) {
                                    if (site.url == 'browseit://ai') {
                                      Navigator.of(context).push<void>(
                                        BrowseItAiSlideRoute<void>(
                                          builder: (_) =>
                                              const BrowseItAiScreen(),
                                        ),
                                      );
                                    } else {
                                      openOrbitTab(
                                        context,
                                        site.url,
                                        title: site.name,
                                      );
                                    }
                                  },

                                  onOpenAll: () =>
                                      _showAllSitesSheet(context),

                                  onOpenMusic: () {
                                    Navigator.of(context).push<void>(
                                      BrowseItSlideUpRoute<void>(
                                        builder: (_) =>
                                            MediaLibraryScreen(
                                          kind: 'audio',
                                          title: appText(
                                            'library',
                                            context,
                                          ),
                                        ),
                                      ),
                                    );
                                  },

                                  onOpenAi: () {
                                    Navigator.of(context).push<void>(
                                      BrowseItAiSlideRoute<void>(
                                        builder: (_) =>
                                            const BrowseItAiScreen(),
                                      ),
                                    );
                                  },

                                  onOpenDownloads: () {
                                    Navigator.of(context).push<void>(
                                      BrowseItSlideUpRoute<void>(
                                        builder: (_) =>
                                            const DownloadsScreen(),
                                      ),
                                    );
                                  },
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
                          isScrolled: _hasScrolled,
                          child: StaggeredTabItem(
                            active: widget.isActive,
                            index: 2,
                            child: Row(
                              children: [
                                Expanded(
                                  child: BrowseItUnderlineTabs(
                                    categories: _newsCategories,
                                    displayLabels: _newsCategories
                                        .map(
                                          (category) =>
                                              newsCategoryText(
                                            category,
                                            context,
                                          ),
                                        )
                                        .toList(growable: false),
                                    selected: _newsCategory,
                                    onSelected: (category) {
                                      setState(() {
                                        _newsCategory = category;
                                      });
                                    },
                                    height: 48,
                                    labelPadding:
                                        const EdgeInsets.symmetric(
                                      horizontal: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          0,
                          2,
                          0,
                          0,
                        ),
                        sliver: NewsFeedSection(
                          key: _newsFeedKey,
                          isScrolled: _hasScrolled,
                          category: _newsCategory,
                          showCategoryBar: false,
                        ),
                      ),

                      const SliverToBoxAdapter(
                        child: SizedBox(height: 30),
                      ),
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

class _NewsCategoryHeaderDelegate
    extends SliverPersistentHeaderDelegate {
  const _NewsCategoryHeaderDelegate({
    required this.height,
    required this.backgroundColor,
    required this.isScrolled,
    required this.child,
  });

  final double height;
  final Color backgroundColor;
  final bool isScrolled;
  final Widget child;

  @override
  double get minExtent => height - 8;

  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final extent =
        (maxExtent - shrinkOffset).clamp(minExtent, maxExtent).toDouble();

    final shouldBlur = isScrolled || overlapsContent;

    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(
          sigmaX: shouldBlur ? 52 : 0,
          sigmaY: shouldBlur ? 52 : 0,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: shouldBlur
                ? backgroundColor.withOpacity(.72)
                : backgroundColor,
          ),
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(
            vertical: math.max(
              0.0,
              (extent - 44) / 2,
            ).toDouble(),
          ),
          child: SizedBox(
            height: 44,
            child: child,
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(
    covariant _NewsCategoryHeaderDelegate oldDelegate,
  ) =>
      height != oldDelegate.height ||
      backgroundColor != oldDelegate.backgroundColor ||
      isScrolled != oldDelegate.isScrolled ||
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
                padding: const EdgeInsets.only(
                  top: 9,
                  bottom: 5,
                ),
                child: Container(
                  width: 34,
                  height: 4,
                  decoration: BoxDecoration(
                    color: mutedText(sheetContext).withOpacity(.45),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const Expanded(
                child: AllSitesScreen(),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _PrimaryBottomBar extends StatelessWidget {
  const _PrimaryBottomBar({
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final bg = pageBg(context);
    final text = mainText(context);
    final line = lineColor(context);

    final isDark =
        Theme.of(context).brightness == Brightness.dark;

    const items = <(String, String)>[
      ('home', 'home-bold'),
      ('tools', 'tools-bold'),
      ('profile', 'profile-bold'),
    ];

    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(
          sigmaX: 52,
          sigmaY: 52,
        ),
        child: Container(
          decoration: BoxDecoration(
            // Superfície fosca com tonalidade própria de cada tema.
            color: bg.withOpacity(isDark ? .70 : .72),
            border: Border(
              top: BorderSide(
                color: line.withOpacity(.7),
                width: .7,
              ),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                13,
                5,
                13,
                4,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final slotWidth =
                      constraints.maxWidth / items.length;

                  final safeIndex =
                      selectedIndex.clamp(0, items.length - 1).toInt();

                  return SizedBox(
                    height: 48,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        AnimatedPositioned(
                          duration:
                              const Duration(milliseconds: 310),
                          curve:
                              Curves.easeInOutCubicEmphasized,
                          left: slotWidth * safeIndex +
                              (slotWidth - 68) / 2,
                          top: 4,
                          width: 68,
                          height: 40,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: pillColor(context),
                              borderRadius:
                                  BorderRadius.circular(22),
                            ),
                          ),
                        ),

                        Row(
                          children: [
                            for (var i = 0;
                                i < items.length;
                                i++)
                              Expanded(
                                child: GestureDetector(
                                  behavior:
                                      HitTestBehavior.opaque,
                                  onTap: () => onSelected(i),
                                  child: SizedBox(
                                    height: 48,
                                    child: Center(
                                      child:
                                          _AnimatedPrimaryNavIcon(
                                        key: ValueKey<int>(i),
                                        icon: i == safeIndex
                                            ? items[i].$2
                                            : items[i].$1,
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
          ),
        ),
      ),
    );
  }
}

class _HomeSitesSection extends StatelessWidget {
  const _HomeSitesSection({
    required this.onOpenSite,
    required this.onOpenAll,
    required this.onOpenMusic,
    required this.onOpenAi,
    required this.onOpenDownloads,
    this.sectionKey,
  });

  final ValueChanged<QuickSite> onOpenSite;
  final VoidCallback onOpenAll;
  final VoidCallback onOpenMusic;
  final VoidCallback onOpenAi;
  final VoidCallback onOpenDownloads;
  final Key? sectionKey;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: customSitesController,
        builder: (context, _) {
          const featuredHosts = <String>[
            'facebook.com',
            'x.com',
            'vimeo.com',
            'google.com',
            'wikipedia.org',
            'bbc.com',
            'browseit://ai',
          ];

          final available = <QuickSite>[
            ...allSites,
            ...customSitesController.sites,
          ];

          final featured = <QuickSite>[];

          for (final host in featuredHosts) {
            QuickSite? match;

            for (final site in available) {
              final siteHost =
                  Uri.tryParse(site.url)?.host.toLowerCase() ?? '';

              final matches = host == 'browseit://ai'
                  ? site.url == host
                  : siteHost == host ||
                      siteHost.endsWith('.$host');

              if (matches) {
                match = site;
                break;
              }
            }

            if (match != null) featured.add(match);
          }

          return BrowseItSitesWeatherCard(
            key: sectionKey,
            featuredSites: featured,
            onOpenSite: onOpenSite,
            onOpenAi: onOpenAi,
            onOpenMusic: onOpenMusic,
            onOpenMore: onOpenAll,
            onOpenDownloads: onOpenDownloads,
          );
        },
      );
}

class _AnimatedPrimaryNavIcon extends StatelessWidget {
  const _AnimatedPrimaryNavIcon({
    super.key,
    required this.icon,
    required this.selected,
    required this.color,
  });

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
        scale: Tween<double>(
          begin: .72,
          end: 1,
        ).animate(animation),
        child: FadeTransition(
          opacity: animation,
          child: child,
        ),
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
