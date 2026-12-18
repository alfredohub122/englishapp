import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../localization.dart';
import '../browser_library.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/looply_popup.dart';
import '../widgets/material_symbols.dart';
import '../widgets/app_svg_icon.dart';

class TabsGridScreen extends StatefulWidget {
  const TabsGridScreen({
    super.key,
    required this.onSelectTab,
    required this.onClose,
    required this.onHome,
    required this.onNewTab,
    required this.onNewIncognitoTab,
    required this.onCloseAllTabs,
    required this.previewKeys,
    required this.cardKeys,
    this.initialIncognitoMode = false,
    this.initialActiveTabId,
    this.onInitialPositionReady,
  });

  final ValueChanged<BrowserTab> onSelectTab;
  final VoidCallback onClose;
  final VoidCallback onHome;
  final VoidCallback onNewTab;
  final VoidCallback onNewIncognitoTab;
  final ValueChanged<bool> onCloseAllTabs;
  final Map<String, GlobalKey> previewKeys;
  final Map<String, GlobalKey> cardKeys;
  final bool initialIncognitoMode;
  final String? initialActiveTabId;
  final VoidCallback? onInitialPositionReady;

  @override
  State<TabsGridScreen> createState() => _TabsGridScreenState();
}

class _TabsGridScreenState extends State<TabsGridScreen> {
  bool _selectionMode = false;
  bool _showIncognitoTabs = false;
  bool _initialScrollScheduled = false;
  bool _gridPositionReady = false;
  bool _positionReadyNotified = false;
  double _modeDragDelta = 0;
  final ScrollController _gridScrollController = ScrollController();
  final Set<String> _selectedIds = <String>{};
  int _visibleTabsHash = 0;
  int _visibleTabsCount = -1;

  @override
  void initState() {
    super.initState();
    _showIncognitoTabs = widget.initialIncognitoMode;
    tabsController.addListener(_onChanged);
    // Favicons atualizam apenas o ícone de cada cartão (AnimatedBuilder local).
    // Evita reconstruir toda a grelha sempre que uma imagem chega da rede.
    if (!_showIncognitoTabs) {
      for (final tab in tabsController.tabs) {
        if (!tab.isIncognito && tab.kind != TabKind.appScreen) {
          unawaited(browserFaviconCache.fetchForUrl(tab.url));
        }
      }
    }
  }

  @override
  void dispose() {
    tabsController.removeListener(_onChanged);
    _gridScrollController.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    final visibleTabs = tabsController.tabs
        .where((tab) => tab.isIncognito == _showIncognitoTabs)
        .toList(growable: false);
    final liveIds = visibleTabs.map((tab) => tab.id).toSet();
    _selectedIds.removeWhere((id) => !liveIds.contains(id));

    // O ChangeNotifier também recebe atualizações de abas fora da vista atual.
    // Só reconstruímos a grelha se algum cartão visível realmente mudou.
    final nextHash = Object.hashAll(visibleTabs.map((tab) => Object.hash(
          tab.id,
          tab.url,
          tab.title,
          tab.thumbnail == null ? 0 : identityHashCode(tab.thumbnail!),
          tab.canGoBack,
          tab.canGoForward,
        )));
    if (visibleTabs.length == _visibleTabsCount && nextHash == _visibleTabsHash) {
      return;
    }
    _visibleTabsCount = visibleTabs.length;
    _visibleTabsHash = nextHash;
    setState(() {});
  }

  void _toggleSelectionMode() {
    setState(() {
      _selectionMode = !_selectionMode;
      if (!_selectionMode) _selectedIds.clear();
    });
  }

  void _handleMenu(String action) {
    switch (action) {
      case 'home':
        widget.onHome();
        break;
      case 'incognito':
        widget.onNewIncognitoTab();
        break;
      case 'new':
        if (_showIncognitoTabs) {
          widget.onNewIncognitoTab();
        } else {
          widget.onNewTab();
        }
        break;
      case 'select':
        _toggleSelectionMode();
        break;
      case 'close_all':
        _selectedIds.clear();
        setState(() => _selectionMode = false);
        widget.onCloseAllTabs(_showIncognitoTabs);
        break;
    }
  }

  void _setIncognitoMode(bool value) {
    if (_showIncognitoTabs == value) return;
    setState(() {
      _showIncognitoTabs = value;
      _initialScrollScheduled = false;
      _gridPositionReady = false;
      _positionReadyNotified = false;
      _visibleTabsHash = 0;
      _visibleTabsCount = -1;
      _selectedIds.clear();
      _selectionMode = false;
    });
    // A grelha muda de conjunto primeiro; só reposicionamos o scroll depois
    // de o novo viewport estar montado. Evita usar uma ScrollPosition antiga
    // durante as alterações de métricas causadas pela barra de navegação.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_gridScrollController.hasClients) return;
      final position = _gridScrollController.position;
      if (!position.hasContentDimensions) return;
      _gridScrollController.jumpTo(0);
    });
    if (!value) {
      for (final tab in tabsController.tabs) {
        if (!tab.isIncognito && tab.kind != TabKind.appScreen) {
          unawaited(browserFaviconCache.fetchForUrl(tab.url));
        }
      }
    }
  }

  Widget _buildModeSwitcher(BuildContext context, int normalTabCount) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final track = isDark ? const Color(0xFF242528) : const Color(0xFFE9EAED);
    final selectedSurface = isDark ? const Color(0xFF3A3C40) : Colors.white;
    final activeColor = mainText(context);
    final inactiveColor = mutedText(context);

    return SizedBox(
      width: 170,
      height: 54,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final segmentWidth = (constraints.maxWidth - 8) / 2;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) => _modeDragDelta = 0,
            onHorizontalDragUpdate: (details) => _modeDragDelta += details.delta.dx,
            onHorizontalDragEnd: (_) {
              final delta = _modeDragDelta;
              _modeDragDelta = 0;
              if (delta < -18) _setIncognitoMode(false);
              if (delta > 18) _setIncognitoMode(true);
            },
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: track,
                borderRadius: BorderRadius.circular(19),
              ),
              child: Stack(
                children: [
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    left: _showIncognitoTabs ? segmentWidth : 0,
                    top: 0,
                    bottom: 0,
                    width: segmentWidth,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: selectedSurface,
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(
                          color: isDark ? const Color(0xFF505257) : const Color(0xFFE2E4E8),
                          width: .7,
                        ),
                        boxShadow: isDark
                            ? const <BoxShadow>[]
                            : <BoxShadow>[
                                BoxShadow(color: Colors.black.withOpacity(.055), blurRadius: 7, offset: const Offset(0, 2)),
                              ],
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: !_showIncognitoTabs,
                          label: appText('normal_tabs', context),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _setIncognitoMode(false),
                            child: Center(
                              child: _TabsCountBadge(
                                count: normalTabCount,
                                color: _showIncognitoTabs ? inactiveColor : activeColor,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: _showIncognitoTabs,
                          label: appText('incognito_tabs', context),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _setIncognitoMode(true),
                            child: Center(
                              child: AppMaterialIcon(
                                AppIcons.incognito,
                                size: 24,
                                color: _showIncognitoTabs ? activeColor : inactiveColor,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openOrSelect(BrowserTab tab) {
    if (_selectionMode) {
      setState(() {
        if (!_selectedIds.add(tab.id)) _selectedIds.remove(tab.id);
      });
    } else {
      widget.onSelectTab(tab);
    }
  }

  void _removeSelected() {
    if (_selectedIds.isEmpty) return;
    tabsController.closeTabs(_selectedIds.toList(growable: false));
    setState(() {
      _selectedIds.clear();
      _selectionMode = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_showIncognitoTabs) {
      return Theme(
        data: buildLooplyTheme(Brightness.dark),
        child: Builder(builder: _buildGrid),
      );
    }
    return _buildGrid(context);
  }

  Widget _buildGrid(BuildContext context) {
    final bg = softColor(context);
    final text = mainText(context);
    final muted = mutedText(context);
    final tabs = tabsController.tabs
        .where((tab) => tab.isIncognito == _showIncognitoTabs)
        .toList(growable: false);
    if (tabs.isEmpty && !_initialScrollScheduled) {
      _initialScrollScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _markGridPositionReady());
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isDark
          ? SystemUiOverlayStyle.light.copyWith(
              statusBarColor: bg,
              statusBarIconBrightness: Brightness.light,
              statusBarBrightness: Brightness.dark,
              systemNavigationBarColor: Colors.transparent,
              systemNavigationBarIconBrightness: Brightness.light,
              systemNavigationBarDividerColor: Colors.transparent,
              systemNavigationBarContrastEnforced: false,
    )
          : SystemUiOverlayStyle.dark.copyWith(
              statusBarColor: bg,
              statusBarIconBrightness: Brightness.dark,
              statusBarBrightness: Brightness.light,
              systemNavigationBarColor: Colors.transparent,
              systemNavigationBarIconBrightness: Brightness.dark,
              systemNavigationBarDividerColor: Colors.transparent,
              systemNavigationBarContrastEnforced: false,
    ),
      child: Material(
      color: bg,
      child: SafeArea(
        top: true,
        bottom: false,
        child: Stack(
          children: [
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: appText(_showIncognitoTabs ? 'new_private_tab' : 'new_tab', context),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(width: 46, height: 46),
                        style: IconButton.styleFrom(
                          foregroundColor: text,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                        ),
                        icon: AppMaterialIcon(AppIcons.plus, size: 27, color: text),
                        onPressed: _showIncognitoTabs ? widget.onNewIncognitoTab : widget.onNewTab,
                      ),
                      const Spacer(),
                      _buildModeSwitcher(
                        context,
                        tabsController.tabs.where((tab) => !tab.isIncognito && tab.kind != TabKind.appScreen).length,
                      ),
                      const Spacer(),
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF242528) : const Color(0xFFE9EAED),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: LooplyPopupMenuButton<String>(
                          tooltip: appText('more_options', context),
                          iconColor: text,
                          menuWidth: 190,
                          actions: <LooplyPopupAction<String>>[
                            LooplyPopupAction(value: 'home', icon: AppIcons.house, label: appText('home', context)),
                            LooplyPopupAction(value: 'incognito', icon: AppIcons.eyeSlash, label: appText('open_private_tab', context)),
                            LooplyPopupAction(value: 'new', icon: AppIcons.plus, label: appText('new_tab', context)),
                            LooplyPopupAction(value: 'select', icon: AppIcons.listChecks, label: appText('select_tabs', context)),
                            LooplyPopupAction(value: 'close_all', icon: AppIcons.trash, label: appText('close_all_tabs', context)),
                          ],
                          onSelected: _handleMenu,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: tabs.isEmpty
                      ? Center(
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            AppMaterialIcon(_showIncognitoTabs ? AppIcons.incognito : AppIcons.browser, size: 44, color: muted),
                            const SizedBox(height: 10),
                            Text(appText(_showIncognitoTabs ? 'no_private_tabs' : 'no_tabs', context), style: TextStyle(color: text, fontWeight: FontWeight.w600)),
                            if (_showIncognitoTabs) ...[
                              const SizedBox(height: 6),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 36),
                                child: Text(appText('private_mode_description', context), textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12, height: 1.45)),
                              ),
                            ],
                          ]),
                        )
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            final columns = constraints.maxWidth >= 700 ? 3 : 2;
                            const spacing = 12.0;
                            const horizontalPadding = 14.0;
                            final itemWidth = (constraints.maxWidth -
                                    horizontalPadding * 2 - spacing * (columns - 1)) /
                                columns;
                            final itemHeight = itemWidth / .77;
                            _scheduleInitialGridScroll(
                              tabs: tabs,
                              columns: columns,
                              itemExtent: itemHeight + spacing,
                            );
                            final tabIndexById = <String, int>{
                              for (var i = 0; i < tabs.length; i++) tabs[i].id: i,
                            };

                            return Opacity(
                              opacity: _gridPositionReady ? 1 : 0,
                              child: IgnorePointer(
                                ignoring: !_gridPositionReady,
                                child: GridView.builder(
                              controller: _gridScrollController,
                              padding: const EdgeInsets.fromLTRB(14, 12, 14, 100),
                              cacheExtent: 420,
                              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columns,
                                crossAxisSpacing: spacing,
                                mainAxisSpacing: spacing,
                                childAspectRatio: .77,
                              ),
                              itemCount: tabs.length,
                              addAutomaticKeepAlives: false,
                              addRepaintBoundaries: true,
                              findChildIndexCallback: (key) {
                                if (key is ValueKey<String>) {
                                  return tabIndexById[key.value];
                                }
                                return null;
                              },
                              itemBuilder: (context, index) {
                                final tab = tabs[index];
                                return KeyedSubtree(
                                  key: ValueKey<String>(tab.id),
                                  child: _tabGridItem(context, tab),
                                );
                              },
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
      ),
    );
  }

  void _markGridPositionReady() {
    if (!mounted) return;
    if (!_gridPositionReady) {
      setState(() => _gridPositionReady = true);
    }
    if (!_positionReadyNotified) {
      _positionReadyNotified = true;
      widget.onInitialPositionReady?.call();
    }
  }

  void _scheduleInitialGridScroll({
    required List<BrowserTab> tabs,
    required int columns,
    required double itemExtent,
  }) {
    if (_initialScrollScheduled) return;
    _initialScrollScheduled = true;

    var targetIndex = -1;
    final preferredId = widget.initialActiveTabId;
    if (preferredId != null) {
      targetIndex = tabs.indexWhere((tab) => tab.id == preferredId);
    }
    // Se a aba selecionada não pertence ao conjunto visível, revela a última
    // aba desse conjunto em vez de deixar a grelha presa no início.
    if (targetIndex < 0 && preferredId != null && tabs.isNotEmpty) {
      targetIndex = tabs.length - 1;
    }

    if (targetIndex < 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await WidgetsBinding.instance.endOfFrame;
        _markGridPositionReady();
      });
      return;
    }

    final targetOffset = (targetIndex ~/ columns) * itemExtent;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Aguarda a GridView obter dimensões. Em aparelhos lentos, o primeiro
      // frame ainda pode não ter anexado o ScrollController.
      for (var attempt = 0; attempt < 8; attempt++) {
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
        if (_gridScrollController.hasClients) break;
      }
      if (!mounted) return;
      if (_gridScrollController.hasClients) {
        final position = _gridScrollController.position;
        final offset = targetOffset
            .clamp(0.0, position.maxScrollExtent)
            .toDouble();
        if ((_gridScrollController.offset - offset).abs() > 1) {
          _gridScrollController.jumpTo(offset);
        }
      }
      // O frame seguinte monta os cartões que agora estão no viewport/cache;
      // só depois a Shell pode medir o destino do Container Transform.
      await WidgetsBinding.instance.endOfFrame;
      _markGridPositionReady();
    });
  }

  Widget _tabGridItem(BuildContext context, BrowserTab tab) {
    final previewKey = widget.previewKeys.putIfAbsent(tab.id, GlobalKey.new);
    final cardKey = widget.cardKeys.putIfAbsent(tab.id, GlobalKey.new);

    Widget card({required bool forFeedback}) => RepaintBoundary(
          child: TabGridCard(
            key: ValueKey('${tab.id}${forFeedback ? '-drag' : ''}'),
            tab: tab,
            previewKey: forFeedback ? GlobalKey() : previewKey,
            cardKey: forFeedback ? GlobalKey() : cardKey,
            selected: _selectedIds.contains(tab.id),
            selectionMode: _selectionMode,
            onTap: () => _openOrSelect(tab),
            onClose: tab.kind != TabKind.appScreen
                ? () => tabsController.closeTab(tab.id)
                : null,
          ),
        );

    return DragTarget<String>(
      onWillAcceptWithDetails: (details) =>
          !_selectionMode && details.data != tab.id,
      onAcceptWithDetails: (details) {
        HapticFeedback.selectionClick();
        tabsController.reorderById(details.data, tab.id);
      },
      builder: (context, candidates, rejected) => _PressScale(
        child: LongPressDraggable<String>(
          data: tab.id,
          maxSimultaneousDrags: _selectionMode ? 0 : 1,
          hapticFeedbackOnStart: true,
          feedback: Material(
            color: Colors.transparent,
            child: SizedBox(
              width: 240,
              height: 312,
              child: Transform.scale(scale: .94, child: card(forFeedback: true)),
            ),
          ),
          childWhenDragging: Opacity(
            opacity: .25,
            child: card(forFeedback: false),
          ),
          child: card(forFeedback: false),
        ),
      ),
    );
  }

}

class _PressScale extends StatefulWidget {
  const _PressScale({required this.child});
  final Widget child;
  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  Timer? _pressTimer;
  bool _pressed = false;

  void _begin() {
    _pressTimer?.cancel();
    _pressTimer = Timer(const Duration(milliseconds: 170), () {
      if (mounted) setState(() => _pressed = true);
    });
  }

  void _end() {
    _pressTimer?.cancel();
    if (_pressed && mounted) setState(() => _pressed = false);
  }

  @override
  void dispose() {
    _pressTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _begin(),
    onPointerUp: (_) => _end(),
    onPointerCancel: (_) => _end(),
    child: AnimatedScale(
      scale: _pressed ? .94 : 1,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutBack,
      child: widget.child,
    ),
  );
}

class _TabsCountBadge extends StatelessWidget {
  const _TabsCountBadge({required this.count, required this.color});
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 24,
    height: 24,
    child: Stack(
      alignment: Alignment.center,
      children: [
        AppSvgIcon('tabs-counter', size: 24, color: color),
        Padding(
          padding: const EdgeInsets.only(bottom: 1),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Text(
                count > 99 ? '99+' : '$count',
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  height: 1,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class TabGridCard extends StatelessWidget {
  const TabGridCard({
    super.key,
    required this.tab,
    required this.onTap,
    required this.previewKey,
    required this.cardKey,
    this.onClose,
    this.selected = false,
    this.selectionMode = false,
  });

  final BrowserTab tab;
  final VoidCallback onTap;
  final GlobalKey previewKey;
  final GlobalKey cardKey;
  final VoidCallback? onClose;
  final bool selected;
  final bool selectionMode;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final panel = panelColor(context);
    final bg = softColor(context);
    final muted = mutedText(context);
    final text = mainText(context);
    final cardSurface = isDark ? const Color(0xFFF0F1F2) : panel;
    final cardText = isDark ? const Color(0xFF17191D) : text;
    final cardMuted = isDark ? const Color(0xFF646A73) : muted;
    final previewSurface = isDark ? const Color(0xFF17191C) : bg;
    final isApp = tab.kind == TabKind.appScreen;
    final host = Uri.tryParse(tab.url)?.host ?? '';
    final label = isApp
        ? (tab.appScreenLabel ?? 'BrowseIt')
        : ((tab.title?.trim().isNotEmpty ?? false) ? tab.title! : (host.isEmpty ? tab.url : host));

    return Material(
      key: cardKey,
      color: cardSurface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 6, 7),
              child: Row(children: [
                if (isApp)
                  Padding(
                    padding: const EdgeInsets.only(right: 7),
                    child: AppMaterialIcon(tab.appScreenIcon ?? AppIcons.squaresFour, size: 17, color: cardMuted),
                  )
                else if (tab.isIncognito)
                  Padding(
                    padding: const EdgeInsets.only(right: 7),
                    child: AppMaterialIcon(AppIcons.incognito, size: 18, color: cardMuted),
                  )
                else
                  AnimatedBuilder(
                    animation: browserFaviconCache,
                    builder: (context, _) {
                      final encoded = browserFaviconCache.forUrl(tab.url);
                      if (encoded == null || encoded.isEmpty) return const SizedBox.shrink();
                      try {
                        return Padding(
                          padding: const EdgeInsets.only(right: 7),
                          child: Image.memory(
                            base64Decode(encoded),
                            width: 18,
                            height: 18,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                          ),
                        );
                      } catch (_) {
                        return const SizedBox.shrink();
                      }
                    },
                  ),
                Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: cardText, fontSize: 11, fontWeight: FontWeight.w600))),
                if (selectionMode)
                  AppMaterialIcon(selected ? AppIcons.checkCircle : AppIcons.circle, color: selected ? accentColor(context) : cardMuted, size: 20)
                else if (onClose != null)
                  SizedBox(
                    width: 28, height: 28,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      tooltip: appText('close_tab', context),
                      style: IconButton.styleFrom(backgroundColor: Colors.transparent, foregroundColor: cardMuted, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7))),
                      icon: const AppMaterialIcon(AppIcons.x, size: 15),
                      onPressed: onClose,
                    ),
                  ),
              ]),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: ClipRRect(
                  key: previewKey,
                  borderRadius: BorderRadius.circular(13),
                  child: Container(
                    width: double.infinity,
                    color: previewSurface,
                    child: tab.thumbnail != null
                        ? Image.memory(tab.thumbnail!, fit: BoxFit.cover, gaplessPlayback: true, filterQuality: FilterQuality.low, cacheWidth: 520, cacheHeight: 760,
                            errorBuilder: (_, __, ___) => Center(child: AppMaterialIcon(AppIcons.globe, size: 32, color: cardMuted.withOpacity(.55))))
                        : Center(child: AppMaterialIcon(isApp ? (tab.appScreenIcon ?? AppIcons.squaresFour) : AppIcons.globe, size: 34, color: cardMuted.withOpacity(.40))),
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
