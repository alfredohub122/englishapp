import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../localization.dart';
import '../services/media_library_service.dart';
import '../shell/slide_up_push_route.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/browseit_snackbar.dart';
import '../widgets/library_search_field.dart';
import '../widgets/recent_tab_previews_card.dart';
import '../widgets/staggered_tab_item.dart';
import 'browseit_ai_screen.dart';
import 'documents_screen.dart';
import 'downloads_screen.dart';
import 'media_library_screen.dart';
import 'native_utilities_screen.dart';

import 'package:flutter/material.dart' as flutter_material show SnackBar;

class ToolsScreen extends StatefulWidget {
  const ToolsScreen({
    super.key,
    this.previewKeys = const <String, GlobalKey>{},
    this.isActive = true,
  });

  final Map<String, GlobalKey> previewKeys;
  final bool isActive;

  @override
  State<ToolsScreen> createState() => _ToolsScreenState();
}

enum _ExploreSection { files, tools }

class _ToolsScreenState extends State<ToolsScreen> {
  bool _searchOpen = false;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String _query = '';
  bool _loadingMusic = true;
  List<MediaFileEntry> _music = const <MediaFileEntry>[];
  MediaFileEntry? _recentTrack;
  _ExploreSection _section = _ExploreSection.files;

  @override
  void initState() {
    super.initState();
    unawaited(_loadMusic());
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadMusic() async {
    try {
      await MediaLibraryService.restoreRecentTrackId();
      final items = await MediaLibraryService.query('audio', limit: 12);
      final savedId = MediaLibraryService.recentTrackId.value;
      final ordered = items.toList();

      final activeTrack = MediaLibraryService.currentTrack.value;
      if (activeTrack != null &&
          !ordered.any((item) => item.id == activeTrack.id)) {
        ordered.insert(0, activeTrack);
      }

      final savedMatches = savedId == null
          ? <MediaFileEntry>[]
          : ordered
              .where((item) => item.id == savedId)
              .toList(growable: false);
      MediaFileEntry? savedTrack =
          savedMatches.isEmpty ? null : savedMatches.first;

      if (savedId != null && savedTrack == null) {
        final match = await MediaLibraryService.query(
          'audio',
          id: savedId,
          limit: 1,
        );
        if (match.isNotEmpty) {
          savedTrack = match.first;
          ordered.insert(0, savedTrack);
        }
      }

      ordered.sort((a, b) {
        if (a.id == savedId) return -1;
        if (b.id == savedId) return 1;
        return b.dateAdded.compareTo(a.dateAdded);
      });

      final recent = savedTrack ??
          activeTrack ??
          (ordered.isEmpty ? null : ordered.first);

      if (savedId != null &&
          activeTrack == null &&
          recent != null &&
          recent.id == savedId) {
        await MediaLibraryService.restore(recent, queue: ordered);
      }

      if (!mounted) return;
      setState(() {
        _music = ordered;
        _recentTrack = recent;
        _loadingMusic = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _music = const <MediaFileEntry>[];
          _recentTrack = MediaLibraryService.currentTrack.value;
          _loadingMusic = false;
        });
      }
    }
  }

  void _open(Widget screen) => Navigator.of(context).push<void>(
        BrowseItSlideUpRoute<void>(builder: (_) => screen),
      );

  void _openSearch() {
    setState(() => _searchOpen = true);
    _searchFocusNode.requestFocus();
  }

  void _closeSearch() {
    _searchFocusNode.unfocus();
    _searchController.clear();
    setState(() {
      _searchOpen = false;
      _query = '';
    });
  }

  void _handleBack() {
    if (_searchOpen) {
      _closeSearch();
      return;
    }
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final bg = pageBg(context);
    final text = mainText(context);
    final q = _query.trim().toLowerCase();

    return PopScope<void>(
      canPop: !_searchOpen,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBack();
      },
      child: Scaffold(
        backgroundColor: bg,
        body: SafeArea(
          child: Column(
            children: [
              StaggeredTabItem(
                active: widget.isActive,
                index: 0,
                child: Padding(
                  // Igual ao cabeçalho da tela de Perfil.
                  padding: const EdgeInsets.fromLTRB(18, 18, 15, 8),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SizeTransition(
                        sizeFactor: animation,
                        axis: Axis.horizontal,
                        axisAlignment: -1,
                        child: child,
                      ),
                    ),
                    child: _searchOpen
                        ? LibrarySearchField(
                            key: const ValueKey<String>('search-field'),
                            controller: _searchController,
                            focusNode: _searchFocusNode,
                            hintText: appText('search_in_explore', context),
                            onChanged: (value) =>
                                setState(() => _query = value),
                            onBack: _closeSearch,
                          )
                        : Row(
                            key: const ValueKey<String>('title'),
                            children: [
                              Expanded(
                                child: Text(
                                  appText('explore', context),
                                  style: TextStyle(
                                    color: text,
                                    fontSize: 29,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -.5,
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: _openSearch,
                                child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: AppSvgIcon(
                                    'search',
                                    color: text,
                                    size: 23,
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
              StaggeredTabItem(
                active: widget.isActive,
                index: 1,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 2, 18, 4),
                  child: _ExploreSectionSwitcher(
                    selected: _section,
                    onChanged: (value) => setState(() => _section = value),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 26),
                  children: [
                    StaggeredTabItem(
                      active: widget.isActive,
                      index: 2,
                      child: _recentAndMusicRow(context),
                    ),
                    const SizedBox(height: 16),
                    if (_section == _ExploreSection.files)
                      StaggeredTabItem(
                        active: widget.isActive,
                        index: 3,
                        child: _filesCard(context, q),
                      )
                    else
                      StaggeredTabItem(
                        active: widget.isActive,
                        index: 3,
                        child: _toolsCard(context, q),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _recentAndMusicRow(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final available = constraints.maxWidth - gap;
        final musicWidth =
            (available * .52).clamp(135.0, 250.0).toDouble();
        final recentWidth = available - musicWidth;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: recentWidth,
              height: musicWidth,
              child: RecentTabPreviewsCard(
                previewKeys: widget.previewKeys,
                compact: true,
                height: musicWidth,
              ),
            ),
            const SizedBox(width: gap),
            SizedBox(
              width: musicWidth,
              height: musicWidth,
              child: _ExploreMusicPlayerCard(
                fallbackTrack: _recentTrack,
                queue: _music,
                loading: _loadingMusic,
                onOpenLibrary: () => _open(
                  MediaLibraryScreen(
                    kind: 'audio',
                    title: appText('library', context),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _filesCard(BuildContext context, String query) {
    final allShortcuts = <_ToolShortcutData>[
      _ToolShortcutData(
        title: appText('downloads', context),
        icon: 'downloads',
        color: const Color(0xFF4A79A8),
        onTap: () => _open(const DownloadsScreen()),
      ),
      _ToolShortcutData(
        title: appText('documents', context),
        icon: 'document-text',
        color: const Color(0xFFA68A3B),
        onTap: () => _open(const DocumentsScreen()),
      ),
      _ToolShortcutData(
        title: appText('gallery', context),
        icon: 'photo',
        color: const Color(0xFF3F8572),
        onTap: () => _open(
          MediaLibraryScreen(
            kind: 'image',
            title: appText('gallery', context),
          ),
        ),
      ),
      _ToolShortcutData(
        title: appText('music', context),
        icon: 'music',
        color: const Color(0xFFB2586F),
        onTap: () => _open(
          MediaLibraryScreen(
            kind: 'audio',
            title: appText('library', context),
          ),
        ),
      ),
      _ToolShortcutData(
        title: appText('videos', context),
        icon: 'video',
        color: const Color(0xFF7C6392),
        onTap: () => _open(
          MediaLibraryScreen(
            kind: 'video',
            title: appText('videos', context),
          ),
        ),
      ),
    ];

    final visible = allShortcuts
        .where((item) =>
            query.isEmpty || item.title.toLowerCase().contains(query))
        .toList(growable: false);

    if (visible.isEmpty) return const SizedBox.shrink();

    return _sectionCard(
      context,
      title: appText('files', context),
      child: _shortcutGrid(visible),
    );
  }

  Widget _toolsCard(BuildContext context, String query) {
    final allShortcuts = <_ToolShortcutData>[
      _ToolShortcutData(
        title: appText('artificial_intelligence', context),
        icon: 'ai-models',
        color: const Color(0xFF397D99),
        onTap: () => Navigator.of(context).push<void>(
          BrowseItAiSlideRoute<void>(
            builder: (_) => const BrowseItAiScreen(),
          ),
        ),
      ),
      _ToolShortcutData(
        title: appText('calculator', context),
        icon: 'calculator',
        color: const Color(0xFF4F6598),
        onTap: () => _open(const CalculatorScreen()),
      ),
      _ToolShortcutData(
        title: appText('converter', context),
        icon: 'convert',
        color: const Color(0xFF357A72),
        onTap: () => _open(const UnitConverterScreen()),
      ),
      _ToolShortcutData(
        title: appText('stopwatch', context),
        icon: 'timer',
        color: const Color(0xFFA8793F),
        onTap: () => _open(const StopwatchScreen()),
      ),
    ];

    final visible = allShortcuts
        .where((item) =>
            query.isEmpty || item.title.toLowerCase().contains(query))
        .toList(growable: false);

    if (visible.isEmpty) return const SizedBox.shrink();

    return _sectionCard(
      context,
      title: appText('tools', context),
      child: _shortcutGrid(visible),
    );
  }

  Widget _shortcutGrid(List<_ToolShortcutData> shortcuts) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
      child: GridView.count(
        crossAxisCount: 4,
        crossAxisSpacing: 4,
        mainAxisSpacing: 8,
        mainAxisExtent: 80,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final shortcut in shortcuts)
            _FileToolTile(data: shortcut),
        ],
      ),
    );
  }

  Widget _sectionCard(
    BuildContext context, {
    required String title,
    String? trailing,
    VoidCallback? onTrailing,
    required Widget child,
  }) {
    final text = mainText(context);
    final muted = mutedText(context);

    return Container(
      decoration: BoxDecoration(
        color: settingsCardColor(context),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(15, 13, 13, 11),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: text,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (trailing != null)
                  GestureDetector(
                    onTap: onTrailing,
                    child: Row(
                      children: [
                        Text(
                          trailing,
                          style: TextStyle(color: muted, fontSize: 12),
                        ),
                        const SizedBox(width: 3),
                        AppSvgIcon(
                          'chevron-right',
                          color: muted,
                          size: 17,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _ExploreSectionSwitcher extends StatelessWidget {
  const _ExploreSectionSwitcher({
    required this.selected,
    required this.onChanged,
  });

  final _ExploreSection selected;
  final ValueChanged<_ExploreSection> onChanged;

  @override
  Widget build(BuildContext context) {
    final muted = mutedText(context);
    final text = mainText(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selectedSurface = isDark ? settingsCardColor(context) : Colors.white;

    // Seletor mais compacto, mantendo a animação e as duas áreas de toque.
    return SizedBox(
      width: 176,
      height: 39,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: pillColor(context),
          borderRadius: BorderRadius.circular(13),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) => Stack(
            children: [
              AnimatedAlign(
                alignment: selected == _ExploreSection.files
                    ? Alignment.centerLeft
                    : Alignment.centerRight,
                duration: const Duration(milliseconds: 280),
                curve: const Cubic(0.22, 0.8, 0.25, 1),
                child: SizedBox(
                  width: constraints.maxWidth / 2,
                  height: 33,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: selectedSurface,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(
                            Theme.of(context).brightness == Brightness.dark
                                ? .12
                                : .055,
                          ),
                          blurRadius: 7,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: _ExploreTabLabel(
                      label: appText('files', context),
                      selected: selected == _ExploreSection.files,
                      selectedColor: text,
                      mutedColor: muted,
                      onTap: () => onChanged(_ExploreSection.files),
                    ),
                  ),
                  Expanded(
                    child: _ExploreTabLabel(
                      label: appText('tools', context),
                      selected: selected == _ExploreSection.tools,
                      selectedColor: text,
                      mutedColor: muted,
                      onTap: () => onChanged(_ExploreSection.tools),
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
}

class _ExploreTabLabel extends StatelessWidget {
  const _ExploreTabLabel({
    required this.label,
    required this.selected,
    required this.selectedColor,
    required this.mutedColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color selectedColor;
  final Color mutedColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.expand(
          child: Center(
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              style: TextStyle(
                color: selected ? selectedColor : mutedColor,
                fontSize: 12.5,
                fontWeight:
                    selected ? FontWeight.w700 : FontWeight.w500,
              ),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
      );
}

class _ExploreMusicPlayerCard extends StatefulWidget {
  const _ExploreMusicPlayerCard({
    required this.fallbackTrack,
    required this.queue,
    required this.loading,
    required this.onOpenLibrary,
  });

  final MediaFileEntry? fallbackTrack;
  final List<MediaFileEntry> queue;
  final bool loading;
  final VoidCallback onOpenLibrary;

  @override
  State<_ExploreMusicPlayerCard> createState() =>
      _ExploreMusicPlayerCardState();
}

class _ExploreMusicPlayerCardState extends State<_ExploreMusicPlayerCard> {
  Timer? _positionTimer;
  int _position = 0;
  int _duration = 0;
  bool _dragging = false;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    MediaLibraryService.currentTrack.addListener(_handleTrackChanged);
    _positionTimer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _refreshPosition(),
    );
    unawaited(_refreshPosition(force: true));
  }

  @override
  void didUpdateWidget(covariant _ExploreMusicPlayerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fallbackTrack?.id != widget.fallbackTrack?.id) {
      _position = 0;
      _duration = widget.fallbackTrack?.duration ?? 0;
      unawaited(_refreshPosition(force: true));
    }
  }

  @override
  void dispose() {
    MediaLibraryService.currentTrack.removeListener(_handleTrackChanged);
    _positionTimer?.cancel();
    super.dispose();
  }

  void _handleTrackChanged() {
    if (!mounted) return;
    final track =
        MediaLibraryService.currentTrack.value ?? widget.fallbackTrack;
    setState(() {
      _position = 0;
      _duration = track?.duration ?? 0;
    });
    unawaited(_refreshPosition(force: true));
  }

  Future<void> _refreshPosition({bool force = false}) async {
    if (_refreshing ||
        (MediaLibraryService.currentTrack.value == null &&
            widget.fallbackTrack == null)) {
      return;
    }
    if (!force && !MediaLibraryService.isPlaying.value) return;

    _refreshing = true;
    try {
      final state = await MediaLibraryService.state();
      if (!mounted || _dragging) return;
      final nextPosition = state['position'] ?? 0;
      final nextDuration =
          state['duration'] ?? widget.fallbackTrack?.duration ?? 0;

      if (nextPosition != _position || nextDuration != _duration) {
        setState(() {
          _position = nextPosition;
          _duration = nextDuration;
        });
      }
    } catch (_) {
      // The player card remains usable when the native player is unavailable.
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _togglePlayback(MediaFileEntry? track) async {
    if (track == null) {
      widget.onOpenLibrary();
      return;
    }

    try {
      final active = MediaLibraryService.currentTrack.value;
      if (active == null || active.id != track.id) {
        await MediaLibraryService.play(track, queue: widget.queue);
        if (mounted) {
          setState(() {
            _position = 0;
            _duration = track.duration;
          });
        }
      } else if (MediaLibraryService.isPlaying.value) {
        await MediaLibraryService.pause();
      } else {
        await MediaLibraryService.resume();
      }
    } catch (_) {
      if (!mounted) return;
      showBrowseItSnackbar(
        context,
        flutter_material.SnackBar(
          content: Text(
            appText('playback_failed', context)
                .replaceAll('{error}', '')
                .trim(),
          ),
        ),
      );
    }
  }

  Future<void> _skipTrack(MediaFileEntry? current, int direction) async {
    if (widget.queue.isEmpty) return;

    final id = current?.id;
    final index = id == null
        ? -1
        : widget.queue.indexWhere((item) => item.id == id);
    final nextIndex = index < 0
        ? (direction > 0 ? 0 : widget.queue.length - 1)
        : (index + direction + widget.queue.length) %
            widget.queue.length;
    final nextTrack = widget.queue[nextIndex];

    try {
      await MediaLibraryService.play(nextTrack, queue: widget.queue);
      if (!mounted) return;
      setState(() {
        _position = 0;
        _duration = nextTrack.duration;
      });
    } catch (_) {}
  }

  Future<void> _openFullPlayer(
    BuildContext context,
    MediaFileEntry? track,
  ) async {
    if (track == null) {
      widget.onOpenLibrary();
      return;
    }

    try {
      if (MediaLibraryService.currentTrack.value?.id != track.id) {
        await MediaLibraryService.play(track, queue: widget.queue);
      }
      if (!context.mounted) return;
      await showMusicPlayerModal(
        context,
        track: track,
        queue: widget.queue.isEmpty ? <MediaFileEntry>[track] : widget.queue,
      );
    } catch (_) {}
  }

  Widget _backgroundArtwork(MediaFileEntry? track) {
    final artwork = track?.artwork;
    if (artwork == null || artwork.isEmpty) {
      return const ColoredBox(
        color: Color(0xFF20332F),
        child: Center(
          child: AppSvgIcon(
            'music',
            color: Colors.white70,
            size: 50,
          ),
        ),
      );
    }

    return ImageFiltered(
      imageFilter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
      child: Transform.scale(
        scale: 1.14,
        child: Image.memory(
          artwork,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, __, ___) =>
              const ColoredBox(color: Color(0xFF20332F)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<MediaFileEntry?>(
      valueListenable: MediaLibraryService.currentTrack,
      builder: (context, activeTrack, _) {
        final track = activeTrack ?? widget.fallbackTrack;

        return ValueListenableBuilder<bool>(
          valueListenable: MediaLibraryService.isPlaying,
          builder: (context, playing, _) {
            final duration =
                _duration > 0 ? _duration : (track?.duration ?? 0);
            final maxValue = duration > 0 ? duration.toDouble() : 1.0;
            final value = _position
                .clamp(0, duration > 0 ? duration : 0)
                .toDouble();
            final title = track?.title ??
                (widget.loading
                    ? appText('loading', context)
                    : appText('no_music_found', context));
            final artist = track?.artist ?? appText('music', context);

            return ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _backgroundArtwork(track),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0, .45, 1],
                        colors: [
                          Color.fromRGBO(0, 0, 0, .43),
                          Color.fromRGBO(0, 0, 0, .35),
                          Color.fromRGBO(0, 0, 0, .76),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _openFullPlayer(context, track),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  height: 1.22,
                                  fontWeight: FontWeight.w700,
                                  shadows: [
                                    Shadow(
                                      color: Colors.black54,
                                      blurRadius: 7,
                                      offset: Offset(0, 2),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 10.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _PlayerControl(
                              icon: 'previous',
                              size: 23,
                              enabled: track != null &&
                                  widget.queue.isNotEmpty,
                              onTap: () => _skipTrack(track, -1),
                            ),
                            const SizedBox(width: 15),
                            _PlayerControl(
                              icon: playing ? 'pause' : 'play',
                              size: 38,
                              enabled: track != null || !widget.loading,
                              onTap: () => _togglePlayback(track),
                            ),
                            const SizedBox(width: 15),
                            _PlayerControl(
                              icon: 'next',
                              size: 23,
                              enabled: track != null &&
                                  widget.queue.isNotEmpty,
                              onTap: () => _skipTrack(track, 1),
                            ),
                          ],
                        ),
                        const Spacer(),
                        SizedBox(
                          height: 20,
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 3,
                              activeTrackColor: Colors.white,
                              inactiveTrackColor: Colors.white38,
                              thumbColor: Colors.white,
                              thumbShape:
                                  const RoundSliderThumbShape(
                                enabledThumbRadius: 4.5,
                              ),
                              overlayShape:
                                  const RoundSliderOverlayShape(
                                overlayRadius: 8,
                              ),
                              trackShape:
                                  const RoundedRectSliderTrackShape(),
                            ),
                            child: Slider(
                              value: value.clamp(0.0, maxValue).toDouble(),
                              min: 0,
                              max: maxValue,
                              onChangeStart: track == null
                                  ? null
                                  : (_) => setState(() {
                                        _dragging = true;
                                      }),
                              onChanged: track == null
                                  ? null
                                  : (next) => setState(() {
                                        _position = next.round();
                                      }),
                              onChangeEnd: track == null
                                  ? null
                                  : (next) {
                                      setState(() {
                                        _dragging = false;
                                      });
                                      unawaited(
                                        MediaLibraryService.seekTo(
                                          next.round(),
                                        ),
                                      );
                                    },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _PlayerControl extends StatelessWidget {
  const _PlayerControl({
    required this.icon,
    required this.size,
    required this.enabled,
    required this.onTap,
  });

  final String icon;
  final double size;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: SizedBox(
          width: size + 8,
          height: size + 8,
          child: Center(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 150),
              opacity: enabled ? 1 : .35,
              child: AppSvgIcon(
                icon,
                size: size,
                color: Colors.white,
              ),
            ),
          ),
        ),
      );
}

class _ToolShortcutData {
  const _ToolShortcutData({
    required this.title,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String icon;
  final Color color;
  final VoidCallback onTap;
}

/// Atalho circular em grelha de quatro colunas, no formato de ícone de aplicação.
class _FileToolTile extends StatelessWidget {
  const _FileToolTile({required this.data});

  final _ToolShortcutData data;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: data.onTap,
        child: SizedBox(
          height: 80,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: data.color,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: AppSvgIcon(
                  data.icon,
                  size: 23,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 5),
              Expanded(
                child: Text(
                  data.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: mainText(context),
                    fontSize: 10.5,
                    height: 1.1,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}
