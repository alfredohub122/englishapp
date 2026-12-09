import 'dart:async';
import 'dart:convert';
import '../shell/slide_up_push_route.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/services.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';

import '../services/media_library_service.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';

class MediaLibraryScreen extends StatefulWidget {
  const MediaLibraryScreen({super.key, required this.kind, required this.title});
  final String kind;
  final String title;

  @override
  State<MediaLibraryScreen> createState() => _MediaLibraryScreenState();
}

class _MediaLibraryScreenState extends State<MediaLibraryScreen> {
  final TextEditingController _search = TextEditingController();
  List<MediaFileEntry> _entries = const [];
  bool _loading = true;
  String? _error;
  int _tab = 0;
  String _query = '';
  bool _newestFirst = true;

  bool get _isAudio => widget.kind == 'audio';
  String get _glyph => _isAudio ? 'music' : widget.kind == 'video' ? 'video' : 'photo';

  @override
  void initState() {
    super.initState();
    _search.addListener(_filterChanged);
    _load();
  }

  @override
  void dispose() {
    _search.removeListener(_filterChanged);
    _search.dispose();
    super.dispose();
  }

  void _filterChanged() => setState(() => _query = _search.text.trim().toLowerCase());

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      if (_isAudio) await MediaLibraryService.restoreRecentTrackId();
      final loaded = await MediaLibraryService.query(widget.kind);
      final items = _newestFirst ? loaded : (loaded.toList()..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase())));
      if (_isAudio && MediaLibraryService.currentTrack.value == null) {
        final recentId = MediaLibraryService.recentTrackId.value;
        if (recentId != null) {
          for (final item in items) {
            if (item.id == recentId) {
              await MediaLibraryService.restore(item, queue: items);
              break;
            }
          }
        }
      }
      if (!mounted) return;
      setState(() { _entries = items; _loading = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = error.toString().replaceFirst('PlatformException(', ''); _loading = false; });
    }
  }

  List<MediaFileEntry> get _filtered => _entries.where((entry) {
    final value = '${entry.title} ${entry.artist} ${entry.album} ${entry.name}'.toLowerCase();
    return value.contains(_query);
  }).toList(growable: false);

  Future<void> _play(MediaFileEntry entry, {List<MediaFileEntry>? queue}) async {
    final activeQueue = queue ?? _filtered;
    try {
      await MediaLibraryService.play(entry, queue: activeQueue);
      if (!mounted) return;
      Navigator.of(context).push<void>(BrowseItSlideUpRoute<void>(builder: (_) => MusicPlayerScreen(track: entry, queue: activeQueue)));
    } catch (error) {
      _message('Não foi possível reproduzir esta música: $error');
    }
  }

  Future<void> _open(MediaFileEntry entry) async {
    try {
      await MediaLibraryService.open(entry);
    } catch (error) {
      _message('Não foi possível abrir o ficheiro: $error');
    }
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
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
        ? const Center(child: CircularProgressIndicator.adaptive())
        : _error != null
            ? _EmptyState(icon: _glyph, title: 'Não foi possível carregar', subtitle: _error!, action: 'Tentar novamente', onAction: _load)
            : items.isEmpty
                ? _EmptyState(icon: _glyph, title: _query.isEmpty ? 'Ainda não há ficheiros' : 'Nenhum resultado', subtitle: _query.isEmpty ? 'Os ficheiros compatíveis do telemóvel aparecerão aqui.' : 'Experimenta outro termo de pesquisa.', action: 'Atualizar', onAction: _load)
                : _buildLibraryBody(context, items);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(17, 13, 17, 9),
              child: Row(children: [
                Expanded(child: Text(_isAudio ? 'Biblioteca' : widget.title, style: TextStyle(color: text, fontSize: 27, fontWeight: FontWeight.w700, letterSpacing: -.5))),
                GestureDetector(onTap: () => showSearch(context: context, delegate: _MediaSearchDelegate(onSubmit: (value) { _search.text = value; })), child: Padding(padding: const EdgeInsets.all(8), child: AppSvgIcon('search', color: text, size: 23))),
                Container(
                  decoration: BoxDecoration(border: Border.all(color: lineColor(context).withOpacity(.65)), borderRadius: BorderRadius.circular(24)),
                  child: Row(children: [
                    GestureDetector(onTap: _showMusicSettings, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8), child: AppSvgIcon('settings', color: text, size: 22))),
                    Container(width: 1, height: 25, color: lineColor(context).withOpacity(.65)),
                    GestureDetector(onTap: () => Navigator.of(context).maybePop(), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8), child: AppSvgIcon('close', color: text, size: 22))),
                  ]),
                ),
              ]),
            ),
            if (_isAudio) _MusicTabs(selected: _tab, onSelect: (value) => setState(() => _tab = value)),
            Padding(
              padding: const EdgeInsets.fromLTRB(17, 8, 17, 10),
              child: Container(
                height: 45,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(13), border: Border.all(color: lineColor(context).withOpacity(.55))),
                child: Row(children: [AppSvgIcon('search', color: muted, size: 19), const SizedBox(width: 9), Expanded(child: TextField(controller: _search, style: TextStyle(color: text, fontSize: 14), decoration: InputDecoration(hintText: 'Pesquisar ${widget.title.toLowerCase()}', hintStyle: TextStyle(color: muted), border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero))), if (_query.isNotEmpty) GestureDetector(onTap: _search.clear, child: AppSvgIcon('close', color: muted, size: 18))]),
              ),
            ),
            if (_isAudio) Padding(
              padding: const EdgeInsets.fromLTRB(19, 2, 19, 8),
              child: Row(children: [
                GestureDetector(onTap: _shuffleAll, child: Row(children: [AppSvgIcon('list', size: 18, color: muted), const SizedBox(width: 8), Text('Embaralhar tudo', style: TextStyle(color: muted, fontSize: 13))])),
                const Spacer(),
                GestureDetector(onTap: _showMusicSettings, child: Padding(padding: const EdgeInsets.all(5), child: AppSvgIcon('list-select', size: 21, color: muted))),
              ]),
            ),
            Expanded(child: RefreshIndicator.adaptive(onRefresh: _load, child: body)),
            if (_isAudio) _MiniPlayer(onTap: () {
              final current = MediaLibraryService.currentTrack.value;
              if (current != null) Navigator.of(context).push<void>(BrowseItSlideUpRoute<void>(builder: (_) => MusicPlayerScreen(track: current, queue: items)));
            }),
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

  void _showMusicSettings() {
    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(MediaQuery.sizeOf(context).width - 206, MediaQuery.paddingOf(context).top + 62, 12, MediaQuery.sizeOf(context).height - 170),
      color: settingsCardColor(context),
      items: const [
        PopupMenuItem(value: 'recent', child: Text('Mais recentes primeiro')),
        PopupMenuItem(value: 'name', child: Text('Ordenar por nome')),
      ],
    ).then((value) {
      if (!mounted || value == null) return;
      setState(() => _newestFirst = value == 'recent');
      _load();
    });
  }

  Widget _buildLibraryBody(BuildContext context, List<MediaFileEntry> items) {
    if (_isAudio && _tab == 1) {
      return const _EmptyState(icon: 'queue', title: 'Sem listas de reprodução', subtitle: 'As tuas listas aparecerão aqui quando forem criadas.', action: 'Voltar às músicas', onAction: _noop);
    }
    if (_isAudio && _tab == 2) {
      return _groupList(_groups((item) => item.album), 'Pasta / álbum');
    }
    if (_isAudio && _tab == 3) {
      return _groupList(_groups((item) => item.album), 'Álbum');
    }
    if (!_isAudio && (widget.kind == 'video' || widget.kind == 'image')) {
      return MasonryGridView.count(
        crossAxisCount: 2,
        mainAxisSpacing: 9,
        crossAxisSpacing: 9,
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
        itemCount: items.length,
        itemBuilder: (context, index) {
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
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 3, 16, 25),
      itemCount: items.length,
      separatorBuilder: (_, __) => Divider(height: 1, indent: 66, color: lineColor(context).withOpacity(.35)),
      itemBuilder: (context, index) => _MediaRow(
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
  static const labels = ['Músicas', 'Listas de reprodução', 'Pastas', 'Álbuns'];
  @override
  Widget build(BuildContext context) => SizedBox(height: 43, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [for (var i = 0; i < labels.length; i++) GestureDetector(onTap: () => onSelect(i), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [Text(labels[i], style: TextStyle(color: selected == i ? mainText(context) : mutedText(context), fontSize: 14, fontWeight: selected == i ? FontWeight.w700 : FontWeight.w400)), const SizedBox(height: 8), Container(width: labels[i].length * 7.0, height: 3, decoration: BoxDecoration(color: selected == i ? const Color(0xFFE85A68) : Colors.transparent, borderRadius: BorderRadius.circular(99)))])))]));
}

class _MiniPlayer extends StatelessWidget {
  const _MiniPlayer({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<MediaFileEntry?>(valueListenable: MediaLibraryService.currentTrack, builder: (context, track, _) {
    if (track == null) return const SizedBox.shrink();
    return Container(margin: const EdgeInsets.fromLTRB(14, 4, 14, 12), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), decoration: BoxDecoration(color: const Color(0xFFDDF1EF), borderRadius: BorderRadius.circular(15)), child: Row(children: [track.artwork != null ? Image.memory(track.artwork!, width: 40, height: 40, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const AppSvgIcon('music', color: Color(0xFF168D7B), size: 25)) : const AppSvgIcon('music', color: Color(0xFF168D7B), size: 25), const SizedBox(width: 10), Expanded(child: GestureDetector(onTap: onTap, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontWeight: FontWeight.w600, fontSize: 13)), Text(track.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mutedText(context), fontSize: 11))]))), ValueListenableBuilder<bool>(valueListenable: MediaLibraryService.isPlaying, builder: (context, playing, _) => GestureDetector(onTap: () => playing ? MediaLibraryService.pause() : MediaLibraryService.resume(), child: AppSvgIcon(playing ? 'pause' : 'play', size: 24, color: mainText(context))))]));
  });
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

  @override
  void initState() {
    super.initState();
    _track = widget.track;
    _timer = Timer.periodic(const Duration(milliseconds: 450), (_) => _refresh());
    _refresh();
    _loadDominantColor(_track.artwork);
  }

  @override
  void dispose() {
    _timer?.cancel();
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    ));
    super.dispose();
  }

  Future<void> _loadDominantColor(Uint8List? bytes) async {
    if (bytes == null || bytes.isEmpty) return;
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
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
        statusBarColor: dark,
        systemNavigationBarColor: dark,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarIconBrightness: Brightness.light,
      ));
    } catch (_) {
      // A capa pode ter um formato não suportado; mantém a cor de fallback.
    }
  }

  Future<void> _showLyrics() async {
    if (_loadingLyrics) return;
    setState(() => _loadingLyrics = true);
    try {
      final artist = Uri.encodeComponent(_track.artist.trim());
      final title = Uri.encodeComponent(_track.title.trim());
      final uri = Uri.parse('https://api.lyrics.ovh/v1/$artist/$title');
      final response = await http.get(uri, headers: const {'Accept': 'application/json'}).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) throw StateError('Letra indisponível para esta música.');
      final decoded = jsonDecode(response.body);
      final lyrics = decoded is Map ? decoded['lyrics']?.toString().trim() ?? '' : '';
      if (lyrics.isEmpty) throw StateError('A API não encontrou a letra desta música.');
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: _playerColor,
        showDragHandle: false,
        builder: (sheetContext) => SafeArea(
          child: FractionallySizedBox(
            heightFactor: .86,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 9, 20, 22),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Center(child: Container(width: 34, height: 4, decoration: BoxDecoration(color: Colors.white54, borderRadius: BorderRadius.circular(99)))),
                const SizedBox(height: 15),
                Row(children: [Expanded(child: Text('Letra da música', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700))), GestureDetector(onTap: () => Navigator.pop(sheetContext), child: const AppSvgIcon('close', color: Colors.white, size: 24))]),
                const SizedBox(height: 5),
                Text('${_track.title} · ${_track.artist}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                const SizedBox(height: 15),
                Expanded(child: SingleChildScrollView(child: SelectableText(lyrics, style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.65)))),
                const SizedBox(height: 8),
                const Text('Letra fornecida por lyrics.ovh', style: TextStyle(color: Colors.white54, fontSize: 10)),
              ]),
            ),
          ),
        ),
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString().replaceFirst('Bad state: ', ''))));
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
      await MediaLibraryService.play(entry);
      if (mounted) setState(() { _track = entry; _position = 0; _duration = entry.duration; });
      await _loadDominantColor(entry.artwork);
    } catch (_) {}
  }

  String _time(int value) => '${(value ~/ 60000).toString().padLeft(2, '0')}:${((value ~/ 1000) % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final text = Colors.white;
    return Scaffold(
      backgroundColor: _playerColor,
      body: SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(22, 14, 22, 20), child: Column(children: [
        Row(children: [GestureDetector(onTap: () => Navigator.of(context).pop(), child: const AppSvgIcon('chevron-down', color: Colors.white, size: 26)), const Spacer(), const Text('A reproduzir', style: TextStyle(color: Colors.white70, fontSize: 14)), const Spacer(), GestureDetector(onTap: () => MediaLibraryService.stop(), child: const AppSvgIcon('more', color: Colors.white, size: 24))]),
        const Spacer(),
        ClipRRect(borderRadius: BorderRadius.circular(9), child: Container(width: double.infinity, constraints: const BoxConstraints(maxWidth: 410), height: 330, color: _playerColor.withOpacity(.72), child: _track.artwork != null ? Image.memory(_track.artwork!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Center(child: AppSvgIcon('music', color: Colors.white, size: 112))) : const Center(child: AppSvgIcon('music', color: Colors.white, size: 112)))),
        const SizedBox(height: 31),
        Align(alignment: Alignment.centerLeft, child: Text(_track.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: text, fontSize: 25, fontWeight: FontWeight.w700, height: 1.16))),
        const SizedBox(height: 6),
        Align(alignment: Alignment.centerLeft, child: Text(_track.artist, style: const TextStyle(color: Colors.white70, fontSize: 16))),
        const Spacer(),
        Row(children: [const AppSvgIcon('heart', color: Colors.white, size: 26), const SizedBox(width: 18), GestureDetector(onTap: _loadingLyrics ? null : _showLyrics, child: _loadingLyrics ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const AppSvgIcon('lyrics', color: Colors.white, size: 24)), const Spacer(), const Text('Fila de reprodução', style: TextStyle(color: Colors.white, fontSize: 13)), const Spacer(), const AppSvgIcon('more', color: Colors.white, size: 25)]),
        Slider(value: _duration <= 0 ? 0 : _position.clamp(0, _duration).toDouble(), min: 0, max: (_duration > 0 ? _duration : 1).toDouble(), activeColor: Colors.white, inactiveColor: Colors.white30, onChangeStart: (_) => setState(() => _dragging = true), onChanged: (value) => setState(() => _position = value.round()), onChangeEnd: (value) { MediaLibraryService.seekTo(value.round()); setState(() => _dragging = false); }),
        Row(children: [Text(_time(_position), style: const TextStyle(color: Colors.white70, fontSize: 12)), const Spacer(), Text(_time(_duration), style: const TextStyle(color: Colors.white70, fontSize: 12))]),
        const SizedBox(height: 20),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const AppSvgIcon('equalizer', color: Colors.white, size: 27), GestureDetector(onTap: () => _changeTrack(-1), child: const AppSvgIcon('previous', color: Colors.white, size: 32)), ValueListenableBuilder<bool>(valueListenable: MediaLibraryService.isPlaying, builder: (context, playing, _) => GestureDetector(onTap: () => playing ? MediaLibraryService.pause() : MediaLibraryService.resume(), child: AppSvgIcon(playing ? 'pause' : 'play', color: Colors.white, size: 49))), GestureDetector(onTap: () => _changeTrack(1), child: const AppSvgIcon('next', color: Colors.white, size: 32)), const AppSvgIcon('queue', color: Colors.white, size: 27)]),
        const SizedBox(height: 8),
      ]))),
    );
  }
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
