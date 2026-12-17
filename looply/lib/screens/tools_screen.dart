import 'dart:async';
import '../widgets/browseit_snackbar.dart';
import '../shell/slide_up_push_route.dart';

import 'package:material_ui/material_ui.dart';

import '../localization.dart';
import '../services/media_library_service.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/library_search_field.dart';
import '../widgets/recent_tab_previews_card.dart';
import '../widgets/staggered_tab_item.dart';
import 'downloads_screen.dart';
import 'media_library_screen.dart';
import 'documents_screen.dart';
import 'native_utilities_screen.dart';
import 'browseit_ai_screen.dart';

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

class _ToolsScreenState extends State<ToolsScreen> {
  bool _searchOpen = false;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String _query = '';
  bool _loadingMusic = true;
  List<MediaFileEntry> _music = const <MediaFileEntry>[];
  MediaFileEntry? _recentTrack;
  bool _filesExpanded = false;

  // Mostra uma linha de quatro atalhos antes de expandir a grelha.
  static const int _filesCollapsedRowSize = 4;

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadMusic());
  }

  Future<void> _loadMusic() async {
    try {
      await MediaLibraryService.restoreRecentTrackId();
      final items = await MediaLibraryService.query('audio', limit: 8);
      final savedId = MediaLibraryService.recentTrackId.value;
      var ordered = items.toList();
      final savedMatches = savedId == null ? <MediaFileEntry>[] : ordered.where((item) => item.id == savedId).toList(growable: false);
      MediaFileEntry? savedTrack = savedMatches.isEmpty ? null : savedMatches.first;
      if (savedId != null && savedTrack == null) {
        final match = await MediaLibraryService.query('audio', id: savedId, limit: 1);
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
      final recent = savedTrack ?? (ordered.isEmpty ? null : ordered.first);
      if (savedId != null && MediaLibraryService.currentTrack.value == null && recent != null && recent.id == savedId) {
        await MediaLibraryService.restore(recent, queue: ordered);
      }
      if (!mounted) return;
      setState(() { _music = ordered; _recentTrack = recent; _loadingMusic = false; });
    } catch (_) {
      if (mounted) setState(() { _music = const []; _recentTrack = null; _loadingMusic = false; });
    }
  }

  void _open(Widget screen) => Navigator.of(context).push<void>(BrowseItSlideUpRoute<void>(builder: (_) => screen));

  Future<void> _playTrack(MediaFileEntry item) async {
    try {
      await MediaLibraryService.play(item, queue: _music);
      if (!mounted) return;
      await showMusicPlayerModal(context, track: item, queue: _music);
    } catch (error) {
      if (mounted) showBrowseItSnackbar(context, flutter_material.SnackBar(content: Text(appText('playback_failed', context).replaceAll('{error}', error.toString()))));
    }
  }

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
    final muted = mutedText(context);
    final q = _query.trim().toLowerCase();
    bool show(String value) => q.isEmpty || value.toLowerCase().contains(q);

    return PopScope<void>(
      canPop: !_searchOpen,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBack();
      },
      child: Scaffold(
        backgroundColor: bg,
        body: SafeArea(child: Column(children: [
          StaggeredTabItem(
            active: widget.isActive,
            index: 0,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(19, 14, 15, 12),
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
                        onChanged: (value) => setState(() => _query = value),
                        onBack: _closeSearch,
                      )
                    : Row(
                        key: const ValueKey<String>('title'),
                        children: [
                          Expanded(child: Text(appText('explore', context), style: TextStyle(color: text, fontSize: 29, fontWeight: FontWeight.w700, letterSpacing: -.5))),
                          GestureDetector(onTap: _openSearch, child: Padding(padding: const EdgeInsets.all(8), child: AppSvgIcon('search', color: text, size: 23))),
                        ],
                      ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 26),
              children: [
                if (show(appText('recent', context))) ...[
                  StaggeredTabItem(active: widget.isActive, index: 2, child: RecentTabPreviewsCard(previewKeys: widget.previewKeys)),
                  const SizedBox(height: 16),
                ],
                if (show(appText('music', context))) StaggeredTabItem(active: widget.isActive, index: 3, child: _musicCard(context)),
                if (show(<String>[appText('files', context), appText('downloads', context), appText('music', context), appText('videos', context), appText('documents', context), appText('gallery', context), appText('artificial_intelligence', context), appText('calculator', context), appText('converter', context), appText('stopwatch', context)].join(' '))) ...[
                  const SizedBox(height: 16),
                  StaggeredTabItem(active: widget.isActive, index: 4, child: _filesCard(context)),
                ],
              ],
            ),
          ),
        ])),
      ),
    );
  }

  Widget _filesCard(BuildContext context) {
    final muted = mutedText(context);
    final allShortcuts = <_ToolShortcutData>[
      _ToolShortcutData(title: appText('artificial_intelligence', context), icon: 'ai-models', color: const Color(0xFF397D99), onTap: () => Navigator.of(context).push<void>(BrowseItAiOverlayRoute<void>(builder: (_) => const BrowseItAiScreen()))),
      _ToolShortcutData(title: appText('downloads', context), icon: 'downloads', color: const Color(0xFF4A79A8), onTap: () => _open(const DownloadsScreen())),
      _ToolShortcutData(title: appText('music', context), icon: 'music', color: const Color(0xFFB2586F), onTap: () => _open(MediaLibraryScreen(kind: 'audio', title: appText('library', context)))),
      _ToolShortcutData(title: appText('videos', context), icon: 'video', color: const Color(0xFF7C6392), onTap: () => _open(MediaLibraryScreen(kind: 'video', title: appText('videos', context)))),
      _ToolShortcutData(title: appText('documents', context), icon: 'document-text', color: const Color(0xFFA68A3B), onTap: () => _open(const DocumentsScreen())),
      _ToolShortcutData(title: appText('gallery', context), icon: 'photo', color: const Color(0xFF3F8572), onTap: () => _open(MediaLibraryScreen(kind: 'image', title: appText('gallery', context)))),
      _ToolShortcutData(title: appText('calculator', context), icon: 'calculator', color: const Color(0xFF4F6598), onTap: () => _open(const CalculatorScreen())),
      _ToolShortcutData(title: appText('converter', context), icon: 'convert', color: const Color(0xFF357A72), onTap: () => _open(const UnitConverterScreen())),
      _ToolShortcutData(title: appText('stopwatch', context), icon: 'timer', color: const Color(0xFFA8793F), onTap: () => _open(const StopwatchScreen())),
    ];

    final visible = _filesExpanded ? allShortcuts : allShortcuts.take(_filesCollapsedRowSize).toList(growable: false);
    final hasMore = allShortcuts.length > _filesCollapsedRowSize;

    return _sectionCard(
      context,
      title: appText('files', context),
      trailing: appText('recent', context),
      onTrailing: () => _open(const DownloadsScreen()),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
        child: Column(children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 460),
            curve: Curves.easeInOutCubicEmphasized,
            alignment: Alignment.topCenter,
            clipBehavior: Clip.hardEdge,
            child: GridView.count(
              crossAxisCount: 4,
              crossAxisSpacing: 4,
              mainAxisSpacing: 8,
              mainAxisExtent: 80,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [for (final shortcut in visible) _FileToolTile(data: shortcut)],
            ),
          ),
          if (hasMore) ...[
            const SizedBox(height: 8),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _filesExpanded = !_filesExpanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(_filesExpanded ? appText('show_less', context) : appText('show_more', context), style: TextStyle(color: muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    turns: _filesExpanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 380),
                    curve: Curves.easeInOutCubicEmphasized,
                    child: AppSvgIcon('chevron-down', color: muted, size: 18),
                  ),
                ]),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _musicCard(BuildContext context) {
    final muted = mutedText(context);
    final songs = _music.take(2).toList(growable: false);
    return _sectionCard(
      context,
      title: appText('music', context),
      trailing: appText('all_music', context),
      onTrailing: () => _open(MediaLibraryScreen(kind: 'audio', title: appText('library', context))),
      child: Padding(padding: const EdgeInsets.fromLTRB(13, 1, 13, 14), child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        GestureDetector(onTap: () => _recentTrack == null ? _open(MediaLibraryScreen(kind: 'audio', title: appText('library', context))) : _playTrack(_recentTrack!), child: ClipRRect(borderRadius: BorderRadius.circular(13), child: SizedBox(width: 90, height: 90, child: _recentTrack?.artwork != null ? Image.memory(_recentTrack!.artwork!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _musicCover(context)) : _musicCover(context)))),
        const SizedBox(width: 13),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(appText('recently_played', context), style: TextStyle(color: muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 5),
          if (_loadingMusic) const LinearProgressIndicator(minHeight: 2)
          else if (songs.isEmpty) Text(appText('no_music_found', context), style: TextStyle(color: muted, fontSize: 12))
          else for (final song in songs) _RecentSongRow(song: song, onTap: () => _playTrack(song)),
        ])),
      ])),
    );
  }

  Widget _musicCover(BuildContext context) => Container(color: const Color(0xFF0F9B79), alignment: Alignment.center, child: const AppSvgIcon('music', color: Colors.white, size: 42));

  Widget _sectionCard(BuildContext context, {required String title, required String trailing, required VoidCallback onTrailing, required Widget child}) {
    final text = mainText(context);
    final muted = mutedText(context);
    return Container(decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(34)), child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(15, 13, 13, 11), child: Row(children: [Expanded(child: Text(title, style: TextStyle(color: text, fontSize: 17, fontWeight: FontWeight.w700))), GestureDetector(onTap: onTrailing, child: Row(children: [Text(trailing, style: TextStyle(color: muted, fontSize: 12)), const SizedBox(width: 3), AppSvgIcon('chevron-right', color: muted, size: 17)]))])),
      child,
    ]));
  }
}

class _RecentSongRow extends StatelessWidget {
  const _RecentSongRow({required this.song, required this.onTap});
  final MediaFileEntry song;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(onTap: onTap, child: Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(children: [Expanded(child: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 12.5))), const SizedBox(width: 8), AppSvgIcon('play', size: 20, color: mainText(context))])));
}

class _ToolShortcutData {
  const _ToolShortcutData({required this.title, required this.icon, required this.color, required this.onTap});
  final String title, icon;
  final Color color;
  final VoidCallback onTap;
}

/// Atalho circular em grelha 4-colunas, no formato de ícone de aplicação.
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
                child: AppSvgIcon(data.icon, size: 23, color: Colors.white),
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