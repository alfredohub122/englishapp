import 'dart:ui' show Rect;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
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
      CupertinoPageRoute<void>(
        builder: (_) => SearchScreen(
          controller: _searchController,
          autoFocusDelay: Duration.zero,
        ),
      ),
    );
  }

  Widget _searchEngineIcon(BuildContext context) =>
      AppSvgIcon('search-engine', size: 23, color: mutedText(context));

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
                      height: 52,
                      decoration: BoxDecoration(
                        color: settingsCardColor(context),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: line.withOpacity(.7), width: .8),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Row(
                        children: [
                          _searchEngineIcon(context),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              appText('search_hint'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: muted, fontSize: 15),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                AnimatedBuilder(
                  animation: tabsController,
                  builder: (context, _) {
                    final count = tabsController.count;
                    return GestureDetector(
                      key: widget.tabCounterKey,
                      onTap: widget.onOpenTabs,
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: bg,
                          border: Border.all(color: text, width: 1.8),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        alignment: Alignment.center,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            count > 99 ? '99+' : '$count',
                            style: TextStyle(color: text, fontSize: 17, fontWeight: FontWeight.w600, height: 1),
                          ),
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

