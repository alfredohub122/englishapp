import 'dart:ui' show Rect;
import '../shell/slide_up_push_route.dart';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../auth_service.dart';
import '../localization.dart';
import '../models.dart';
import '../shell/browser_navigation.dart';
import '../shell/shell_tab_request.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import 'ai_search_screen.dart';
import 'news_feed_section.dart';
import 'profile_screen.dart';
import 'search_screen.dart';
import 'tools_screen.dart';
import 'all_sites_screen.dart';
import 'media_library_screen.dart';
import '../widgets/brand_svg_icon.dart';
import '../widgets/search_engine_picker.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.onOpenTabs,
    this.onNewTab,
    this.onOpenAiSearch,
    this.onOpenUtilities,
    this.onHome,
    this.newTabButtonKey,
    required this.recentTabPreviewKeys,
  });

  // A navegação principal está limitada a Início, Tools e Profile.
  final VoidCallback? onOpenTabs;
  final VoidCallback? onNewTab;
  final VoidCallback? onOpenAiSearch;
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
            onOpenAiSearch: widget.onOpenAiSearch,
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
    this.onOpenAiSearch,
  });
  final Map<String, GlobalKey> previewKeys;
  final GlobalKey? tabCounterKey;
  final VoidCallback? onOpenTabs;
  final VoidCallback? onOpenAiSearch;

  @override
  State<_HomeLanding> createState() => _HomeLandingState();
}

class _HomeLandingState extends State<_HomeLanding> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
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
              builder: (context, engine, _) => ValueListenableBuilder<bool>(
                valueListenable: aiSearchModeEnabled,
                builder: (context, ai, __) => BrandSvgIcon(
                  folder: 'search-engines',
                  name: ai ? 'ai-search' : engine.name.toLowerCase().replaceAll(' ', '-'),
                  size: 21,
                  fallback: 'search-engine',
                ),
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
          Padding(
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
                        border: Border.all(color: line.withOpacity(.7), width: .8),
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
                                  style: TextStyle(color: text, fontSize: count > 99 ? 8.5 : 11, fontWeight: FontWeight.w700, height: 1),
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
            child: ListView(
              physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
              padding: const EdgeInsets.fromLTRB(18, 2, 18, 30),
              children: [
                _HomeSitesSection(
                  onOpenSite: (site) => openOrbitTab(context, site.url, title: site.name),
                  onOpenAll: () => _showAllSitesSheet(context),
                  onOpenMusic: () => Navigator.of(context).push<void>(BrowseItSlideUpRoute<void>(builder: (_) => const MediaLibraryScreen(kind: 'audio', title: 'Biblioteca'))),
                ),
                const SizedBox(height: 16),
                RecentTabPreviewsCard(previewKeys: widget.previewKeys),
                const SizedBox(height: 18),
                const NewsFeedSection(),
              ],
            ),
          ),
        ],
      ),
    );
  }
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
      child: Container(
        decoration: BoxDecoration(
          color: pageBg(sheetContext),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.only(top: 9, bottom: 5),
            child: Container(width: 34, height: 4, decoration: BoxDecoration(
              color: mutedText(sheetContext).withOpacity(.45),
              borderRadius: BorderRadius.circular(99),
            )),
          ),
          const Expanded(child: AllSitesScreen()),
        ]),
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
    const items = <(String, String, String)>[
      ('Início', 'home', 'home-bold'),
      ('Tools', 'tools', 'tools-bold'),
      ('Profile', 'profile', 'profile-bold'),
    ];
    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          border: Border(top: BorderSide(color: line.withOpacity(.7), width: .7)),
        ),
        padding: const EdgeInsets.fromLTRB(13, 7, 13, 5),
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelected(i),
                  child: SizedBox(
                    height: 54,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AppSvgIcon(
                          i == selectedIndex ? items[i].$3 : items[i].$2,
                          size: 26,
                          color: text,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          items[i].$1,
                          style: TextStyle(
                            color: text,
                            fontSize: 11.5,
                            fontWeight: i == selectedIndex ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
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
          final sites = <QuickSite>[...customSitesController.sites, ...allSites];
          final seen = <String>{};
          final unique = sites.where((site) {
            final host = Uri.tryParse(site.url)?.host.toLowerCase() ?? site.url;
            return seen.add(host);
          }).take(8).toList(growable: false);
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
    if (site.iconBase64 != null && site.iconBase64!.isNotEmpty) {
      try { logo = Image.memory(base64Decode(site.iconBase64!), width: 34, height: 34, fit: BoxFit.contain); }
      catch (_) { logo = AppSvgIcon('search-engine', size: 30, color: mutedText(context)); }
    } else if (site.assetPath != null && site.assetPath!.isNotEmpty) {
      logo = Image.asset(site.assetPath!, width: 34, height: 34, fit: BoxFit.contain, errorBuilder: (_, __, ___) => AppSvgIcon('search-engine', size: 30, color: mutedText(context)));
    } else {
      logo = Image.network(fav, width: 34, height: 34, fit: BoxFit.contain, errorBuilder: (_, __, ___) => AppSvgIcon('search-engine', size: 30, color: mutedText(context)));
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(mainAxisAlignment: MainAxisAlignment.start, children: [
        Container(width: 43, height: 43, decoration: const BoxDecoration(shape: BoxShape.circle), alignment: Alignment.center, child: logo),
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

