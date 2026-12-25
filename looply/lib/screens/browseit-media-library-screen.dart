import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/browseit_snackbar.dart';
import '../services/media_library_service.dart';
import '../services/lyrics_service.dart';
import '../shell/slide_up_push_route.dart';
import '../theme.dart';
import '../localization.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/library_search_field.dart';
import '../widgets/looply_dialog.dart';
import '../widgets/looply_popup.dart';
import 'media_library_settings_screen.dart';
import '../widgets/looply_loader.dart';

import 'package:flutter/material.dart' as flutter_material show SnackBar;
class MediaLibraryScreen extends StatefulWidget {
  const MediaLibraryScreen({super.key, required this.kind, required this.title});
  final String kind;
  final String title;

  @override
  State<MediaLibraryScreen> createState() => _MediaLibraryScreenState();
}

class _MediaLibraryScreenState extends State<MediaLibraryScreen> {
  final TextEditingController _search = TextEditingController();
  final ScrollController _libraryScroll = ScrollController();
  static const int _pageSize = 40;
  int _nextOffset = 0;
  bool _hasMore = true;
  bool _loadingMore = false;
  List<MediaFileEntry> _entries = const [];
  bool _loading = true;
  String? _error;
  int _tab = 0;
  String _query = '';
  String _sortMode = 'recent';
  String _musicFilterMode = 'all';
  int _gridColumns = 2;
  bool _showVideoNames = true;
  bool _searchVisible = false;
  final FocusNode _searchFocus = FocusNode();

  bool get _isAudio => widget.kind == 'audio';
  String get _glyph => _isAudio ? 'music' : widget.kind == 'video' ? 'video' : 'photo';

  @override
  void initState() {
    super.initState();
    _search.addListener(_filterChanged);
    _libraryScroll.addListener(_onLibraryScroll);
    _load();
  }

  @override
  void dispose() {
    _search.removeListener(_filterChanged);
    _search.dispose();
    _searchFocus.dispose();
    _libraryScroll.removeListener(_onLibraryScroll);
    _libraryScroll.dispose();
    super.dispose();
  }

  void _filterChanged() => setState(() => _query = _search.text.trim().toLowerCase());

  void _onLibraryScroll() {
    if (!_libraryScroll.hasClients || _loadingMore || !_hasMore || _loading) return;
    if (_libraryScroll.position.extentAfter < 650) unawaited(_loadNextPage());
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; _entries = const <MediaFileEntry>[]; _nextOffset = 0; _hasMore = true; });
    try {
      final preferences = await SharedPreferences.getInstance();
      _sortMode = preferences.getString('browseit_media_${widget.kind}_sort') ?? 'recent';
      _musicFilterMode = preferences.getString('browseit_media_audio_filter') ?? 'all';
      _gridColumns = preferences.getInt('browseit_media_${widget.kind}_grid_columns') ?? 2;
      _showVideoNames = preferences.getBool('browseit_media_video_show_names') ?? true;
      if (_isAudio) await MediaLibraryService.restoreRecentTrackId();
      final loaded = await MediaLibraryService.query(widget.kind, offset: 0, limit: _pageSize);
      final items = _sortEntries(loaded);
      if (_isAudio && MediaLibraryService.currentTrack.value == null) {
        final recentId = MediaLibraryService.recentTrackId.value;
        if (recentId != null) {
          final inPage = items.where((item) => item.id == recentId).toList(growable: false);
          MediaFileEntry? recent = inPage.isEmpty ? null : inPage.first;
          if (recent == null) {
            final matches = await MediaLibraryService.query('audio', id: recentId, limit: 1);
            if (matches.isNotEmpty) {
              recent = matches.first;
              items.insert(0, recent);
            }
          }
          if (recent != null) await MediaLibraryService.restore(recent, queue: items);
        }
      }
      if (!mounted) return;
      setState(() { _entries = items; _nextOffset = loaded.length; _hasMore = loaded.length == _pageSize; _loading = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = error.toString().replaceFirst('PlatformException(', ''); _loading = false; });
    }
  }

  Future<void> _loadNextPage() async {
    if (_loading || _loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final loaded = await MediaLibraryService.query(widget.kind, offset: _nextOffset, limit: _pageSize);
      if (!mounted) return;
      setState(() {
        _entries = _sortEntries(<MediaFileEntry>[..._entries, ...loaded]);
        _nextOffset += loaded.length;
        _hasMore = loaded.length == _pageSize;
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  List<MediaFileEntry> get _filtered => _entries.where((entry) {
    final value = '${entry.title} ${entry.artist} ${entry.album} ${entry.name}'.toLowerCase();
    if (!value.contains(_query)) return false;
    if (!_isAudio) return true;
    switch (_musicFilterMode) {
      case 'artwork':
        return entry.artwork != null && entry.artwork!.isNotEmpty;
      case 'no_artwork':
        return entry.artwork == null || entry.artwork!.isEmpty;
      case 'short':
        return entry.duration > 0 && entry.duration < 5 * 60 * 1000;
      case 'long':
        return entry.duration >= 5 * 60 * 1000;
      case 'all':
      default:
        return true;
    }
  }).toList(growable: false);

  Future<void> _play(MediaFileEntry entry, {List<MediaFileEntry>? queue}) async {
    final activeQueue = queue ?? _filtered;
    try {
      await MediaLibraryService.play(entry, queue: activeQueue);
      if (!mounted) return;
      await showMusicPlayerModal(context, track: entry, queue: activeQueue);
    } catch (error) {
      _message(appText('track_play_failed', context).replaceAll('{error}', error.toString()));
    }
  }

  Future<void> _open(MediaFileEntry entry) async {
    try {
      await MediaLibraryService.open(entry);
    } catch (error) {
      _message(appText('file_open_failed', context));
    }
  }

  void _message(String value) {
    if (!mounted) return;
    showBrowseItSnackbar(context, flutter_material.SnackBar(content: Text(value)));
  }

  Map<String, List<MediaFileEntry>> _groups(String Function(MediaFileEntry) keyFor) {
    final result = <String, List<MediaFileEntry>>{};
    for (final item in _filtered) {
      result.putIfAbsent(keyFor(item), () => []).add(item);
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final bg = pageBg(context);
    final items = _filtered;
    final body = _loading
        ? const Center(child: BrowseItLoader(size: 32, strokeWidth: 3))
        : _error != null
            ? _EmptyState(icon: _glyph, title: appText('media_load_failed', context), subtitle: _error!, action: appText('retry', context), onAction: _load)
            : items.isEmpty
                ? _EmptyState(icon: _glyph, title: _query.isEmpty ? appText('no_media_files', context) : appText('no_search_results', context), subtitle: _query.isEmpty ? appText('compatible_media_files', context) : appText('try_other_term', context), action: appText('reload', context), onAction: _load)
                : _buildLibraryBody(context, items);

    return Scaffold(
      backgroundColor: bg,
      bottomNavigationBar: _isAudio
          ? ValueListenableBuilder<bool>(
              valueListenable: MediaLibraryService.miniPlayerVisible,
              builder: (context, visible, _) => visible ? const _MusicLibraryMiniPlayer() : const SizedBox.shrink(),
            )
          : null,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(17, 13, 17, 9),
              child: Row(children: [
                Expanded(child: Text(_isAudio ? appText('library', context) : widget.title, style: TextStyle(color: text, fontSize: 27, fontWeight: FontWeight.w700, letterSpacing: -.5))),
                GestureDetector(onTap: () { setState(() { _searchVisible = !_searchVisible; if (!_searchVisible) _search.clear(); }); if (_searchVisible) FocusScope.of(context).requestFocus(_searchFocus); }, child: Padding(padding: const EdgeInsets.all(8), child: AppSvgIcon(_searchVisible ? 'close' : 'search', color: text, size: 23))),
                Container(
                  decoration: BoxDecoration(border: Border.all(color: lineColor(context).withOpacity(.65)), borderRadius: BorderRadius.circular(24)),
                  child: Row(children: [
                    GestureDetector(onTap: _openSettings, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8), child: AppSvgIcon('settings', color: text, size: 22))),
                    Container(width: 1, height: 25, color: lineColor(context).withOpacity(.65)),
                    GestureDetector(onTap: () => Navigator.of(context).maybePop(), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8), child: AppSvgIcon('close', color: text, size: 22))),
                  ]),
                ),
              ]),
            ),
            if (_isAudio) _MusicTabs(selected: _tab, onSelect: (value) => setState(() => _tab = value)),
            if (_searchVisible) Padding(
              padding: const EdgeInsets.fromLTRB(17, 8, 17, 10),
              child: LibrarySearchField(
                controller: _search,
                focusNode: _searchFocus,
                hintText: '${appText('search_action', context)} ${widget.title.toLowerCase()}',
                height: 40,
                onBack: () {
                  _search.clear();
                  FocusScope.of(context).unfocus();
                  setState(() => _searchVisible = false);
                },
              ),
            ),
            if (_isAudio) Padding(
              padding: const EdgeInsets.fromLTRB(19, 2, 19, 8),
              child: Row(children: [
                GestureDetector(onTap: _shuffleAll, child: Row(children: [AppSvgIcon('list', size: 18, color: muted), const SizedBox(width: 8), Text(appText('shuffle_all', context), style: TextStyle(color: muted, fontSize: 13))])),
                const Spacer(),
                LooplyPopupMenuButton<String>(
                  actions: _musicFilterActions(context),
                  onSelected: _selectMusicFilter,
                  tooltip: appText('filter_music', context),
                  svgIcon: 'list-select',
                  iconColor: muted,
                  menuWidth: 218,
                ),
              ]),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                child: ColoredBox(
                  color: softColor(context),
                  child: RefreshIndicator.adaptive(onRefresh: _load, child: body),
                ),
              ),
            ),

          ],
        ),
      ),
    );
  }

  Future<void> _shuffleAll() async {
    if (_filtered.isEmpty) return;
    final shuffled = _filtered.toList()..shuffle(math.Random());
    await _play(shuffled.first, queue: shuffled);
  }

  List<LooplyPopupAction<String>> _musicFilterActions(BuildContext context) => <LooplyPopupAction<String>>[
        LooplyPopupAction(value: 'all', label: appText('all_music', context)),
        LooplyPopupAction(value: 'artwork', label: appText('with_cover', context)),
        LooplyPopupAction(value: 'no_artwork', label: appText('without_cover', context)),
        LooplyPopupAction(value: 'short', label: appText('less_than_5_min', context)),
        LooplyPopupAction(value: 'long', label: appText('five_min_or_more', context)),
      ];

  Future<void> _selectMusicFilter(String value) async {
    if (value == _musicFilterMode) return;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('browseit_media_audio_filter', value);
    if (!mounted) return;
    setState(() => _musicFilterMode = value);
  }

  List<MediaFileEntry> _sortEntries(Iterable<MediaFileEntry> source) {
    final items = source.toList(growable: true);
    int compareText(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());
    items.sort((a, b) {
      switch (_sortMode) {
        case 'oldest': return a.dateAdded.compareTo(b.dateAdded);
        case 'name': return compareText(a.name, b.name);
        case 'artist': return compareText(a.artist, b.artist);
        case 'album': return compareText(a.album, b.album);
        case 'duration': return b.duration.compareTo(a.duration);
        case 'largest': return b.size.compareTo(a.size);
        case 'smallest': return a.size.compareTo(b.size);
        case 'recent':
        default: return b.dateAdded.compareTo(a.dateAdded);
      }
    });
    return items;
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push<void>(
      BrowseItSlideUpRoute<void>(
        builder: (_) => MediaLibrarySettingsScreen(kind: widget.kind, title: widget.title),
      ),
    );
    if (mounted) await _load();
  }

  Widget _buildLibraryBody(BuildContext context, List<MediaFileEntry> items) {
    if (_isAudio && _tab == 1) {
      return _EmptyState(icon: 'queue', title: appText('no_playlists', context), subtitle: appText('playlists_placeholder', context), action: appText('back_to_music', context), onAction: _noop);
    }
    if (_isAudio && _tab == 2) {
      return _groupList(_groups((item) => item.album), appText('media_tab_folders', context));
    }
    if (_isAudio && _tab == 3) {
      return _groupList(_groups((item) => item.album), appText('media_tab_albums', context));
    }
    if (!_isAudio && (widget.kind == 'video' || widget.kind == 'image')) {
      return MasonryGridView.count(
        controller: _libraryScroll,
        crossAxisCount: _gridColumns.clamp(2, 3).toInt(),
        mainAxisSpacing: 9,
        crossAxisSpacing: 9,
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
        itemCount: items.length + (_loadingMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= items.length) return const Padding(padding: EdgeInsets.all(18), child: Center(child: BrowseItLoader(size: 32, strokeWidth: 3)));
          final item = items[index];
          final aspect = item.width > 0 && item.height > 0
              ? (item.width / item.height).clamp(.58, 1.45).toDouble()
              : (index.isEven ? .78 : 1.05);
          return GestureDetector(
            onTap: () => _open(item),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: AspectRatio(
                aspectRatio: aspect,
                child: Stack(fit: StackFit.expand, children: [
                  if (item.thumbnail != null)
                    Image.memory(item.thumbnail!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _thumbnailFallback(context, item))
                  else
                    _thumbnailFallback(context, item),
                  if (widget.kind == 'video') ...[
                    Align(alignment: Alignment.center, child: Container(width: 38, height: 38, decoration: BoxDecoration(color: Colors.black.withOpacity(.48), shape: BoxShape.circle), child: const Center(child: AppSvgIcon('play', color: Colors.white, size: 22)))),
                    if (_showVideoNames)
                      Positioned(left: 8, bottom: 7, right: 8, child: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11, shadows: [Shadow(color: Colors.black87, blurRadius: 5)]))),
                  ],
                ]),
              ),
            ),
          );
        },
      );
    }
    return ListView.separated(
      controller: _libraryScroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 3, 16, 25),
      itemCount: items.length + (_loadingMore ? 1 : 0),
      separatorBuilder: (_, __) => Divider(height: 1, indent: 66, color: lineColor(context).withOpacity(.35)),
      itemBuilder: (context, index) => index >= items.length
          ? const Padding(padding: EdgeInsets.all(18), child: Center(child: BrowseItLoader(size: 32, strokeWidth: 3)))
          : _MediaRow(
        item: items[index],
        audio: _isAudio,
        onTap: () => _isAudio ? _play(items[index]) : _open(items[index]),
      ),
    );
  }

  Widget _thumbnailFallback(BuildContext context, MediaFileEntry item) => Container(
        color: pillColor(context),
        alignment: Alignment.center,
        child: AppSvgIcon(_isAudio ? 'music' : widget.kind == 'video' ? 'video' : 'photo', color: mutedText(context), size: 30),
      );

  Widget _groupList(Map<String, List<MediaFileEntry>> groups, String label) {
    final text = mainText(context);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(17, 5, 17, 25),
      children: [
        for (final group in groups.entries) ...[
          Padding(padding: const EdgeInsets.fromLTRB(1, 12, 1, 7), child: Text(group.key, style: TextStyle(color: text, fontSize: 15, fontWeight: FontWeight.w700))),
          for (final entry in group.value) _MediaRow(item: entry, audio: true, compact: true, onTap: () => _play(entry)),
        ],
        if (groups.isEmpty) const SizedBox.shrink(),
      ],
    );
  }
}

class _MediaRow extends StatelessWidget {
  const _MediaRow({required this.item, required this.audio, required this.onTap, this.compact = false});
  final MediaFileEntry item;
  final bool audio;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: compact ? 8 : 10, horizontal: compact ? 0 : 2),
        child: Row(children: [
          ClipRRect(borderRadius: BorderRadius.circular(11), child: SizedBox(width: compact ? 42 : 50, height: compact ? 42 : 50, child: audio && item.artwork != null ? Image.memory(item.artwork!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _mediaFallback(context, audio, item)) : _mediaFallback(context, audio, item))),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(audio ? item.title : item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: text, fontSize: 14.5, fontWeight: FontWeight.w600)), const SizedBox(height: 4), Text(audio ? item.artist : _formatBytes(item.size), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 12))])),
          if (audio) Text(_formatDuration(item.duration), style: TextStyle(color: muted, fontSize: 11.5)) else AppSvgIcon('chevron-right', color: muted, size: 18),
        ]),
      ),
    );
  }
}

class _MusicTabs extends StatelessWidget {
  const _MusicTabs({required this.selected, required this.onSelect});
  final int selected;
  final ValueChanged<int> onSelect;
  static List<String> labels(BuildContext context) => [appText('music', context), appText('media_tab_playlists', context), appText('media_tab_folders', context), appText('media_tab_albums', context)];
  @override
  Widget build(BuildContext context) => SizedBox(height: 43, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [for (var i = 0; i < labels(context).length; i++) GestureDetector(onTap: () => onSelect(i), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [Text(labels(context)[i], style: TextStyle(color: selected == i ? mainText(context) : mutedText(context), fontSize: 14, fontWeight: selected == i ? FontWeight.w700 : FontWeight.w400)), const SizedBox(height: 8), Container(width: labels(context)[i].length * 7.0, height: 3, decoration: BoxDecoration(color: selected == i ? const Color(0xFFE85A68) : Colors.transparent, borderRadius: BorderRadius.circular(99)))])))]));
}


Future<void> showMusicPlayerModal(
  BuildContext context, {
  required MediaFileEntry track,
  required List<MediaFileEntry> queue,
  bool slideUp = false,
}) async {
  await Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: true,
      barrierDismissible: false,
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 250),
      pageBuilder: (_, __, ___) => MusicPlayerScreen(track: track, queue: queue),
      transitionsBuilder: (_, animation, secondary, child) {
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
        if (slideUp) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero).animate(curved),
            child: child,
          );
        }
        return SlideTransition(position: Tween<Offset>(begin: const Offset(0, .08), end: Offset.zero).animate(curved), child: FadeTransition(opacity: curved, child: child));
      },
    ),
  );
}

class MusicPlayerScreen extends StatefulWidget {
  const MusicPlayerScreen({super.key, required this.track, required this.queue});
  final MediaFileEntry track;
  final List<MediaFileEntry> queue;
  @override
  State<MusicPlayerScreen> createState() => _MusicPlayerScreenState();
}

class _MusicPlayerScreenState extends State<MusicPlayerScreen> {
  Timer? _timer;
  int _position = 0;
  int _duration = 0;
  bool _dragging = false;
  late MediaFileEntry _track;
  Color _playerColor = const Color(0xFF4B392E);
  bool _loadingLyrics = false;
  bool _isFavorite = false;

  @override
  void initState() {
    super.initState();
    _track = widget.track;
    _timer = Timer.periodic(const Duration(milliseconds: 450), (_) => _refresh());
    _refresh();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _applyPlayerSystemBars();
    });
    _loadDominantColor(_track.artwork);
    unawaited(_loadFavorite());
  }

  void _applyPlayerSystemBars() {
    if (!mounted) return;
    final useDarkIcons = _playerColor.computeLuminance() > .58;
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      statusBarIconBrightness: useDarkIcons ? Brightness.dark : Brightness.light,
      statusBarBrightness: useDarkIcons ? Brightness.light : Brightness.dark,
      systemNavigationBarIconBrightness: useDarkIcons ? Brightness.dark : Brightness.light,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
    ));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _favoriteKey => 'browseit_favorite_track_${_track.id}';

  Future<void> _loadFavorite() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final value = preferences.getBool(_favoriteKey) ?? false;
      if (mounted) setState(() => _isFavorite = value);
    } catch (_) {}
  }

  Future<void> _toggleFavorite() async {
    final next = !_isFavorite;
    setState(() => _isFavorite = next);
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(_favoriteKey, next);
    } catch (_) {}
  }

  Future<void> _selectQueueTrack(MediaFileEntry entry) async {
    try {
      await MediaLibraryService.play(entry, queue: widget.queue);
      if (!mounted) return;
      setState(() {
        _track = entry;
        _position = 0;
        _duration = entry.duration;
      });
      await _loadDominantColor(entry.artwork);
      await _loadFavorite();
    } catch (error) {
      if (mounted) showBrowseItSnackbar(context, flutter_material.SnackBar(content: Text(appText('track_play_failed', context).replaceAll('{error}', error.toString()))));
    }
  }

  Future<void> _showQueue() async {
    if (widget.queue.isEmpty) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(.40),
      sheetAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 320), reverseDuration: Duration(milliseconds: 230)),
      builder: (sheetContext) => BrowseItModalSurface(
        safeArea: false,
        backgroundColor: _playerColor,
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: MediaQuery.sizeOf(sheetContext).height * .72,
            child: Column(children: [
              const SizedBox(height: 11),
              Container(width: 36, height: 4, decoration: BoxDecoration(color: Colors.white54, borderRadius: BorderRadius.circular(2))),
              Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 12), child: Row(children: [Expanded(child: Text(appText('playback_queue', context), style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700))), Text('${widget.queue.length}', style: const TextStyle(color: Colors.white70, fontSize: 12))])),
              Expanded(
                child: ListView.builder(
                  itemCount: widget.queue.length,
                  itemBuilder: (context, index) {
                    final entry = widget.queue[index];
                    final active = entry.id == _track.id;
                    return ListTile(
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        unawaited(_selectQueueTrack(entry));
                      },
                      leading: ClipRRect(borderRadius: BorderRadius.circular(7), child: SizedBox(width: 42, height: 42, child: entry.artwork == null ? const ColoredBox(color: Colors.white12, child: Center(child: AppSvgIcon('music', color: Colors.white, size: 24))) : Image.memory(entry.artwork!, fit: BoxFit.cover))),
                      title: Text(entry.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
                      subtitle: Text(entry.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 11)),
                      trailing: active ? const AppSvgIcon('equalizer-bars', color: Colors.white, size: 24) : Text(_formatDuration(entry.duration), style: const TextStyle(color: Colors.white54, fontSize: 11)),
                    );
                  },
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Future<void> _loadDominantColor(Uint8List? bytes) async {
    if (bytes == null || bytes.isEmpty) {
      if (mounted) setState(() => _playerColor = const Color(0xFF343638));
      return;
    }
    try {
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 24, targetHeight: 24);
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      codec.dispose();
      if (data == null) return;
      var red = 0, green = 0, blue = 0, count = 0;
      for (var i = 0; i + 3 < data.lengthInBytes; i += 4) {
        final alpha = data.getUint8(i + 3);
        if (alpha < 100) continue;
        red += data.getUint8(i);
        green += data.getUint8(i + 1);
        blue += data.getUint8(i + 2);
        count++;
      }
      if (count == 0) return;
      final sampled = Color.fromARGB(255, red ~/ count, green ~/ count, blue ~/ count);
      final dark = Color.fromARGB(
        255,
        (sampled.red * .42).round(),
        (sampled.green * .42).round(),
        (sampled.blue * .42).round(),
      );
      if (!mounted) return;
      setState(() => _playerColor = dark);
      _applyPlayerSystemBars();
    } catch (_) {
      // A capa pode ter um formato não suportado; mantém a cor de fallback.
    }
  }

  Future<void> _showLyrics() async {
    if (_loadingLyrics) return;
    setState(() => _loadingLyrics = true);
    LyricsResult? result;
    try {
      result = await LyricsService.findLyrics(
        title: _track.title,
        artist: _track.artist,
        album: _track.album,
        durationMs: _track.duration,
      );
    } catch (_) {
      result = null;
    } finally {
      if (mounted) setState(() => _loadingLyrics = false);
    }
    if (!mounted) return;
    await _showLyricsSheet(
      result: result,
      emptyMessage: result == null ? appText('lyrics_not_found', context) : null,
    );
  }

  Future<void> _showLyricsSheet({LyricsResult? result, String? emptyMessage}) async {
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      showDragHandle: false,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 320),
        reverseDuration: Duration(milliseconds: 230),
      ),
      builder: (sheetContext) => BrowseItModalSurface(
        safeArea: false,
        backgroundColor: _playerColor,
        child: SafeArea(
          child: FractionallySizedBox(
            heightFactor: .86,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 9, 20, 22),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Center(child: Container(width: 34, height: 4, decoration: BoxDecoration(color: Colors.white54, borderRadius: BorderRadius.circular(99)))),
                const SizedBox(height: 15),
                Row(children: [
                  Expanded(child: Text(appText('lyrics_title', context), style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700))),
                  GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => Navigator.pop(sheetContext), child: const Padding(padding: EdgeInsets.all(4), child: AppSvgIcon('close', color: Colors.white, size: 24))),
                ]),
                const SizedBox(height: 5),
                Text('${_track.title} · ${_track.artist}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                const SizedBox(height: 15),
                Expanded(
                  child: result == null
                      ? Center(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: Text(emptyMessage ?? appText('lyrics_not_found', context), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.5))))
                      : SingleChildScrollView(child: SelectableText(result.text, style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.65))),
                ),
                const SizedBox(height: 12),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () async {
                    Navigator.pop(sheetContext);
                    await _importYoutubeCaptions();
                  },
                  child: Container(
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(.12),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Colors.white.withOpacity(.18)),
                    ),
                    child: const Text('Importar legendas de um vídeo do YouTube', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                ),
                const SizedBox(height: 9),
                Text(
                  result == null
                      ? 'Fontes automáticas: LRCLIB e Lyrics.ovh. Também podes procurar legendas no YouTube.'
                      : '${result.source}${result.synchronized ? ' · sincronizadas' : ''}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white54, fontSize: 10),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _importYoutubeCaptions() async {
    if (!mounted || _loadingLyrics) return;
    final controller = TextEditingController();
    final url = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      showDragHandle: false,
      builder: (sheetContext) => BrowseItModalSurface(
        safeArea: false,
        backgroundColor: _playerColor,
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(18, 12, 18, 20 + MediaQuery.viewInsetsOf(sheetContext).bottom),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(child: Container(width: 34, height: 4, decoration: BoxDecoration(color: Colors.white54, borderRadius: BorderRadius.circular(99)))),
              const SizedBox(height: 17),
              const Text('Legendas do YouTube', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 7),
              const Text('Cola o endereço do vídeo. O BrowseIt procura faixas de legendas que o próprio YouTube disponibiliza.', style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.45)),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(color: Colors.white.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
                child: TextField(
                  controller: controller,
                  autofocus: true,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (value) => Navigator.pop(sheetContext, value.trim()),
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  cursorColor: Colors.white,
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    hintText: 'https://www.youtube.com/watch?v=...',
                    hintStyle: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(height: 13),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.pop(sheetContext, controller.text.trim()),
                child: Container(
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                  child: const Text('Obter legendas', style: TextStyle(color: Color(0xFF171717), fontSize: 14, fontWeight: FontWeight.w700)),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
    controller.dispose();
    if (url == null || url.trim().isEmpty || !mounted) return;

    setState(() => _loadingLyrics = true);
    try {
      final result = await LyricsService.captionsFromYoutube(url.trim());
      if (!mounted) return;
      setState(() => _loadingLyrics = false);
      await _showLyricsSheet(result: result);
    } catch (error) {
      if (mounted) {
        showBrowseItSnackbar(context, flutter_material.SnackBar(
          content: Text(error.toString().replaceFirst('Bad state: ', '')),
        ));
      }
    } finally {
      if (mounted) setState(() => _loadingLyrics = false);
    }
  }

  Future<void> _refresh() async {
    try {
      final value = await MediaLibraryService.state();
      if (!mounted || _dragging) return;
      setState(() { _position = value['position'] ?? 0; _duration = value['duration'] ?? 0; });
    } catch (_) {}
  }

  Future<void> _changeTrack(int delta) async {
    if (widget.queue.isEmpty) return;
    final index = widget.queue.indexWhere((entry) => entry.id == _track.id);
    final next = (index + delta + widget.queue.length) % widget.queue.length;
    final entry = widget.queue[next];
    try {
      await MediaLibraryService.play(entry, queue: widget.queue);
      if (mounted) setState(() { _track = entry; _position = 0; _duration = entry.duration; });
      await _loadDominantColor(entry.artwork);
      await _loadFavorite();
    } catch (_) {}
  }

  String _time(int value) => '${(value ~/ 60000).toString().padLeft(2, '0')}:${((value ~/ 1000) % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final text = Colors.white;
    final useDarkIcons = _playerColor.computeLuminance() > .58;
    final systemStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      statusBarIconBrightness: useDarkIcons ? Brightness.dark : Brightness.light,
      statusBarBrightness: useDarkIcons ? Brightness.light : Brightness.dark,
      systemNavigationBarIconBrightness: useDarkIcons ? Brightness.dark : Brightness.light,
      systemNavigationBarContrastEnforced: false,
      systemNavigationBarDividerColor: Colors.transparent,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemStyle,
      child: Scaffold(
      backgroundColor: _playerColor,
      body: SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(22, 14, 22, 20), child: Column(children: [
        Row(children: [GestureDetector(onTap: () => Navigator.of(context).pop(), child: const AppSvgIcon('chevron-down', color: Colors.white, size: 26)), const Spacer(), Text(appText('now_playing', context), style: TextStyle(color: Colors.white70, fontSize: 14)), const Spacer(), const SizedBox(width: 26)]),
        const Spacer(),
        ClipRRect(borderRadius: BorderRadius.circular(9), child: Container(width: double.infinity, constraints: const BoxConstraints(maxWidth: 410), height: (MediaQuery.sizeOf(context).height * .33).clamp(175.0, 330.0).toDouble(), color: _playerColor.withOpacity(.72), child: _track.artwork != null ? Image.memory(_track.artwork!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Center(child: AppSvgIcon('music', color: Colors.white, size: 112))) : const Center(child: AppSvgIcon('music', color: Colors.white, size: 112)))),
        const SizedBox(height: 31),
        Align(alignment: Alignment.centerLeft, child: Text(_track.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: text, fontSize: 25, fontWeight: FontWeight.w700, height: 1.16))),
        const SizedBox(height: 6),
        Align(alignment: Alignment.centerLeft, child: Text(_track.artist, style: const TextStyle(color: Colors.white70, fontSize: 16))),
        const Spacer(),
        Row(children: [
          GestureDetector(onTap: _toggleFavorite, child: AppSvgIcon(_isFavorite ? 'heart-filled' : 'heart', color: Colors.white, size: 25)),
          const SizedBox(width: 18),
          GestureDetector(onTap: _loadingLyrics ? null : _showLyrics, child: _loadingLyrics ? const SizedBox(width: 22, height: 22, child: BrowseItLoader(size: 22, strokeWidth: 2, color: Colors.white)) : const AppSvgIcon('lyrics', color: Colors.white, size: 24)),
          const Spacer(),
          GestureDetector(onTap: _showQueue, child: Row(children: [Text(appText('queue_short', context), style: const TextStyle(color: Colors.white, fontSize: 13)), const SizedBox(width: 6), const AppSvgIcon('queue', color: Colors.white, size: 22)])),
        ]),
        Slider(value: _duration <= 0 ? 0 : _position.clamp(0, _duration).toDouble(), min: 0, max: (_duration > 0 ? _duration : 1).toDouble(), activeColor: Colors.white, inactiveColor: Colors.white30, onChangeStart: (_) => setState(() => _dragging = true), onChanged: (value) => setState(() => _position = value.round()), onChangeEnd: (value) { MediaLibraryService.seekTo(value.round()); setState(() => _dragging = false); }),
        Row(children: [Text(_time(_position), style: const TextStyle(color: Colors.white70, fontSize: 12)), const Spacer(), Text(_time(_duration), style: const TextStyle(color: Colors.white70, fontSize: 12))]),
        const SizedBox(height: 20),
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [GestureDetector(onTap: () => _changeTrack(-1), child: const AppSvgIcon('previous', color: Colors.white, size: 32)), ValueListenableBuilder<bool>(valueListenable: MediaLibraryService.isPlaying, builder: (context, playing, _) => GestureDetector(onTap: () => playing ? MediaLibraryService.pause() : MediaLibraryService.resume(), child: AppSvgIcon(playing ? 'pause' : 'play', color: Colors.white, size: 49))), GestureDetector(onTap: () => _changeTrack(1), child: const AppSvgIcon('next', color: Colors.white, size: 32))]),
        const SizedBox(height: 8),
      ]))),
    ));
  }
}

class _MusicLibraryMiniPlayer extends StatefulWidget {
  const _MusicLibraryMiniPlayer();
  @override
  State<_MusicLibraryMiniPlayer> createState() => _MusicLibraryMiniPlayerState();
}

class _MusicLibraryMiniPlayerState extends State<_MusicLibraryMiniPlayer> {
  String? _trackId;
  Color _dominant = const Color(0xFF263A38);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _refreshColor(MediaLibraryService.currentTrack.value);
  }

  Future<void> _refreshColor(MediaFileEntry? track) async {
    if (track == null || track.id == _trackId) return;
    _trackId = track.id;
    final bytes = track.artwork;
    if (bytes == null || bytes.isEmpty) {
      if (mounted) setState(() => _dominant = const Color(0xFF263A38));
      return;
    }
    try {
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 12, targetHeight: 12);
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      codec.dispose();
      if (data == null) return;
      var r = 0, g = 0, b = 0, count = 0;
      for (var i = 0; i + 3 < data.lengthInBytes; i += 4) {
        if (data.getUint8(i + 3) < 90) continue;
        r += data.getUint8(i); g += data.getUint8(i + 1); b += data.getUint8(i + 2); count++;
      }
      if (!mounted || count == 0) return;
      final color = Color.fromARGB(255, (r / count * .48).round(), (g / count * .48).round(), (b / count * .48).round());
      setState(() => _dominant = color);
    } catch (_) {
      if (mounted) setState(() => _dominant = const Color(0xFF263A38));
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<MediaFileEntry?>(
    valueListenable: MediaLibraryService.currentTrack,
    builder: (context, track, _) {
      if (track == null) return const SizedBox.shrink();
      if (_trackId != track.id) unawaited(_refreshColor(track));
      return ValueListenableBuilder<bool>(
        valueListenable: MediaLibraryService.isPlaying,
        builder: (context, playing, __) => SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Material(
            color: _dominant,
            borderRadius: BorderRadius.circular(32),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => unawaited(showMusicPlayerModal(context, track: track, queue: MediaLibraryService.currentQueue, slideUp: true)),
              child: SizedBox(height: 64, child: Row(children: [
                const SizedBox(width: 6),
                ClipRRect(borderRadius: BorderRadius.circular(28), child: SizedBox(width: 52, height: 52, child: track.artwork == null ? const ColoredBox(color: Colors.white12, child: Center(child: AppSvgIcon('music', color: Colors.white, size: 22))) : Image.memory(track.artwork!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: Colors.white12, child: Center(child: AppSvgIcon('music', color: Colors.white, size: 22)))))),
                const SizedBox(width: 10),
                Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)), const SizedBox(height: 2), Text(track.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 10.5))])),
                IconButton(onPressed: () => unawaited(playing ? MediaLibraryService.pause() : MediaLibraryService.resume()), icon: AppSvgIcon(playing ? 'pause' : 'play', color: Colors.white, size: 22)),
                IconButton(onPressed: () => unawaited(MediaLibraryService.next()), icon: const AppSvgIcon('next', color: Colors.white, size: 22)),
                const SizedBox(width: 3),
              ])),
            ),
          ),
        ),
      );
    },
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.title, required this.subtitle, required this.action, required this.onAction});
  final String icon, title, subtitle, action;
  final VoidCallback onAction;
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [AppSvgIcon(icon, size: 48, color: mutedText(context)), const SizedBox(height: 15), Text(title, style: TextStyle(color: mainText(context), fontSize: 17, fontWeight: FontWeight.w700)), const SizedBox(height: 6), Text(subtitle, textAlign: TextAlign.center, style: TextStyle(color: mutedText(context), fontSize: 12.5)), const SizedBox(height: 14), GestureDetector(onTap: onAction, child: Text(action, style: TextStyle(color: accentColor(context), fontWeight: FontWeight.w600)))])));
}

class _BackControl extends StatelessWidget {
  const _BackControl({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(onTap: onTap, child: AppSvgIcon('back', size: 25, color: mainText(context)));
}

class _MediaSearchDelegate extends SearchDelegate<String> {
  _MediaSearchDelegate({required this.onSubmit});
  final ValueChanged<String> onSubmit;
  @override
  List<Widget>? buildActions(BuildContext context) => [IconButton(onPressed: () => query = '', icon: const AppSvgIcon('close'))];
  @override
  Widget? buildLeading(BuildContext context) => IconButton(onPressed: () => close(context, ''), icon: const AppSvgIcon('back'));
  @override
  Widget buildResults(BuildContext context) { onSubmit(query); close(context, query); return const SizedBox.shrink(); }
  @override
  Widget buildSuggestions(BuildContext context) => const SizedBox.shrink();
}

Widget _mediaFallback(BuildContext context, bool audio, MediaFileEntry item) => Container(color: audio ? const Color(0xFFE8F4F0) : pillColor(context), alignment: Alignment.center, child: AppSvgIcon(audio ? 'music' : item.mimeType.startsWith('video/') ? 'video' : 'photo', size: 24, color: audio ? const Color(0xFF139879) : mutedText(context)));

void _noop() {}

String _formatDuration(int milliseconds) {
  final seconds = milliseconds ~/ 1000;
  return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
