import 'dart:async';
import '../shell/slide_up_push_route.dart';

import 'package:material_ui/material_ui.dart';

import '../services/media_library_service.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/library_search_field.dart';
import 'downloads_screen.dart';
import 'media_library_screen.dart';
import 'documents_screen.dart';
import 'status_saver_screen.dart';
import 'native_utilities_screen.dart';

class ToolsScreen extends StatefulWidget {
  const ToolsScreen({super.key});
  @override
  State<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends State<ToolsScreen> {
  bool _searchOpen = false;
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  bool _loadingMusic = true;
  List<MediaFileEntry> _music = const <MediaFileEntry>[];
  MediaFileEntry? _recentTrack;
  bool _filesExpanded = false;

  // Quantos atalhos cabem na primeira linha, agora que os cartões de
  // Ficheiros são retangulares (2 por linha) em vez de quadrados (4 por linha).
  static const int _filesCollapsedRowSize = 2;

  @override
  void dispose() {
    _searchController.dispose();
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
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Não foi possível reproduzir: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg = pageBg(context);
    final text = mainText(context);
    final muted = mutedText(context);
    final q = _query.trim().toLowerCase();
    bool show(String value) => q.isEmpty || value.toLowerCase().contains(q);
    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(child: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(19, 14, 15, 12), child: Row(children: [
          Expanded(child: Text('Ferramentas', style: TextStyle(color: text, fontSize: 29, fontWeight: FontWeight.w700, letterSpacing: -.5))),
          if (!_searchOpen) GestureDetector(onTap: () { _searchController.clear(); setState(() { _searchOpen = true; _query = ''; }); }, child: Padding(padding: const EdgeInsets.all(8), child: AppSvgIcon('search', color: text, size: 23))),
        ])),
        if (_searchOpen) Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
          child: LibrarySearchField(
            controller: _searchController,
            hintText: 'Pesquisar ferramentas',
            height: 40,
            onChanged: (value) => setState(() => _query = value),
            onBack: () {
              _searchController.clear();
              FocusScope.of(context).unfocus();
              setState(() { _searchOpen = false; _query = ''; });
            },
          ),
        ),
        Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(18, 0, 18, 26), children: [
          if (show('Música')) _musicCard(context),
          if (show('Ficheiros Downloads Música Vídeos Documentos Galeria Leitor de documentos Leitor de vídeos')) ...[
            const SizedBox(height: 16),
            _filesCard(context),
          ],
        ])),
      ])),
    );
  }

  Widget _filesCard(BuildContext context) {
    final muted = mutedText(context);
    final allShortcuts = <_ToolShortcutData>[
      _ToolShortcutData(title: 'Downloads', icon: 'downloads', color: const Color(0xFF4A79A8), onTap: () => _open(const DownloadsScreen())),
      _ToolShortcutData(title: 'Música', icon: 'music', color: const Color(0xFFB2586F), onTap: () => _open(const MediaLibraryScreen(kind: 'audio', title: 'Biblioteca'))),
      _ToolShortcutData(title: 'Vídeos', icon: 'video', color: const Color(0xFF7C6392), onTap: () => _open(const MediaLibraryScreen(kind: 'video', title: 'Vídeos'))),
      _ToolShortcutData(title: 'Documentos', icon: 'document-text', color: const Color(0xFFA68A3B), onTap: () => _open(const DocumentsScreen())),
      _ToolShortcutData(title: 'Galeria', icon: 'photo', color: const Color(0xFF3F8572), onTap: () => _open(const MediaLibraryScreen(kind: 'image', title: 'Galeria'))),
      _ToolShortcutData(title: 'Status Saver', icon: 'status-saver', color: const Color(0xFF358069), onTap: () => _open(const StatusSaverScreen())),
      _ToolShortcutData(title: 'Calculadora', icon: 'calculator', color: const Color(0xFF4F6598), onTap: () => _open(const CalculatorScreen())),
      _ToolShortcutData(title: 'Conversor', icon: 'convert', color: const Color(0xFF357A72), onTap: () => _open(const UnitConverterScreen())),
      _ToolShortcutData(title: 'Cronómetro', icon: 'timer', color: const Color(0xFFA8793F), onTap: () => _open(const StopwatchScreen())),
    ];

    final visible = _filesExpanded ? allShortcuts : allShortcuts.take(_filesCollapsedRowSize).toList(growable: false);
    final hasMore = allShortcuts.length > _filesCollapsedRowSize;

    return _sectionCard(
      context,
      title: 'Ficheiros',
      trailing: 'Recentes',
      onTrailing: () => _open(const DownloadsScreen()),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(13, 4, 13, 14),
        child: Column(children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [for (final shortcut in visible) _FileToolTile(data: shortcut)],
          ),
          if (hasMore) ...[
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () => setState(() => _filesExpanded = !_filesExpanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(_filesExpanded ? 'Mostrar menos' : 'Mostrar mais', style: TextStyle(color: muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    turns: _filesExpanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 180),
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
    final text = mainText(context);
    final muted = mutedText(context);
    final songs = _music.take(2).toList(growable: false);
    return _sectionCard(
      context,
      title: 'Música',
      trailing: 'Todas as músicas',
      onTrailing: () => _open(const MediaLibraryScreen(kind: 'audio', title: 'Biblioteca')),
      child: Padding(padding: const EdgeInsets.fromLTRB(13, 1, 13, 14), child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        GestureDetector(onTap: () => _recentTrack == null ? _open(const MediaLibraryScreen(kind: 'audio', title: 'Biblioteca')) : _playTrack(_recentTrack!), child: ClipRRect(borderRadius: BorderRadius.circular(13), child: SizedBox(width: 90, height: 90, child: _recentTrack?.artwork != null ? Image.memory(_recentTrack!.artwork!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _musicCover(context)) : _musicCover(context)))),
        const SizedBox(width: 13),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Ouvidos recentemente', style: TextStyle(color: muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 5),
          if (_loadingMusic) const LinearProgressIndicator(minHeight: 2)
          else if (songs.isEmpty) Text('Nenhuma música encontrada', style: TextStyle(color: muted, fontSize: 12))
          else for (final song in songs) _RecentSongRow(song: song, onTap: () => _playTrack(song)),
        ])),
      ])),
    );
  }

  Widget _musicCover(BuildContext context) => Container(color: const Color(0xFF0F9B79), alignment: Alignment.center, child: const AppSvgIcon('music', color: Colors.white, size: 42));

  Widget _sectionCard(BuildContext context, {required String title, required String trailing, required VoidCallback onTrailing, required Widget child}) {
    final text = mainText(context);
    final muted = mutedText(context);
    return Container(decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(22)), child: Column(children: [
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

/// Atalho retangular e totalmente arredondado (pill), dois por linha, usado
/// na secção Ficheiros. Substitui o antigo cartão quadrado de ícone + label
/// empilhados, que ficava com 4 por linha.
class _FileToolTile extends StatelessWidget {
  const _FileToolTile({required this.data});
  final _ToolShortcutData data;

  @override
  Widget build(BuildContext context) {
    final width = (MediaQuery.sizeOf(context).width - 36 - 26 - 10) / 2;
    return SizedBox(
      width: width,
      child: GestureDetector(
        onTap: data.onTap,
        child: Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(color: data.color, borderRadius: BorderRadius.circular(32)),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: Colors.white.withOpacity(.18), shape: BoxShape.circle),
              child: Center(child: AppSvgIcon(data.icon, size: 20, color: Colors.white)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                data.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}