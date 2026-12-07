import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:material_ui/material_ui.dart';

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
      final items = await MediaLibraryService.query(widget.kind);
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

  Future<void> _play(MediaFileEntry entry) async {
    try {
      await MediaLibraryService.play(entry);
      if (!mounted) return;
      Navigator.of(context).push<void>(CupertinoPageRoute<void>(builder: (_) => MusicPlayerScreen(track: entry, queue: _filtered)));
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
                _BackControl(onTap: () => Navigator.of(context).maybePop()),
                const SizedBox(width: 13),
                Expanded(child: Text(widget.title, style: TextStyle(color: text, fontSize: 27, fontWeight: FontWeight.w700, letterSpacing: -.5))),
                GestureDetector(onTap: () => showSearch(context: context, delegate: _MediaSearchDelegate(onSubmit: (value) { _search.text = value; })), child: Padding(padding: const EdgeInsets.all(8), child: AppSvgIcon('search', color: text, size: 24))),
                GestureDetector(onTap: _load, child: Padding(padding: const EdgeInsets.all(8), child: AppSvgIcon('refresh', color: muted, size: 22))),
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
            Expanded(child: RefreshIndicator.adaptive(onRefresh: _load, child: body)),
            if (_isAudio) _MiniPlayer(onTap: () {
              final current = MediaLibraryService.currentTrack.value;
              if (current != null) Navigator.of(context).push<void>(CupertinoPageRoute<void>(builder: (_) => MusicPlayerScreen(track: current, queue: items)));
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildLibraryBody(BuildContext context, List<MediaFileEntry> items) {
    if (_isAudio && _tab == 1) {
      return _groupList(_groups((item) => item.artist), 'Artista');
    }
    if (_isAudio && _tab == 2) {
      return _groupList(_groups((item) => item.album), 'Pasta / álbum');
    }
    if (_isAudio && _tab == 3) {
      return _groupList(_groups((item) => item.album), 'Álbum');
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
          Container(width: compact ? 42 : 50, height: compact ? 42 : 50, decoration: BoxDecoration(color: audio ? const Color(0xFFE8F4F0) : pillColor(context), borderRadius: BorderRadius.circular(12)), child: Center(child: AppSvgIcon(audio ? 'music' : item.mimeType.startsWith('video/') ? 'video' : 'photo', size: 24, color: audio ? const Color(0xFF139879) : muted))),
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
  static const labels = ['Músicas', 'Artistas', 'Pastas', 'Álbuns'];
  @override
  Widget build(BuildContext context) => SizedBox(height: 43, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [for (var i = 0; i < labels.length; i++) GestureDetector(onTap: () => onSelect(i), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [Text(labels[i], style: TextStyle(color: selected == i ? mainText(context) : mutedText(context), fontSize: 14, fontWeight: selected == i ? FontWeight.w700 : FontWeight.w400)), const SizedBox(height: 8), Container(width: labels[i].length * 7.0, height: 3, decoration: BoxDecoration(color: selected == i ? const Color(0xFFE85A68) : Colors.transparent, borderRadius: BorderRadius.circular(99)))])))]));
}

class _MiniPlayer extends StatelessWidget {
  const _MiniPlayer({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<MediaFileEntry?>(valueListenable: MediaLibraryService.currentTrack, builder: (context, track, _) {
    if (track == null) return const SizedBox.shrink();
    return Container(margin: const EdgeInsets.fromLTRB(14, 4, 14, 12), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), decoration: BoxDecoration(color: const Color(0xFFDDF1EF), borderRadius: BorderRadius.circular(15)), child: Row(children: [const AppSvgIcon('music', color: Color(0xFF168D7B), size: 25), const SizedBox(width: 10), Expanded(child: GestureDetector(onTap: onTap, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontWeight: FontWeight.w600, fontSize: 13)), Text(track.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mutedText(context), fontSize: 11))]))), ValueListenableBuilder<bool>(valueListenable: MediaLibraryService.isPlaying, builder: (context, playing, _) => GestureDetector(onTap: () => playing ? MediaLibraryService.pause() : MediaLibraryService.resume(), child: AppSvgIcon(playing ? 'pause' : 'play', size: 24, color: mainText(context))))]));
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

  @override
  void initState() {
    super.initState();
    _track = widget.track;
    _timer = Timer.periodic(const Duration(milliseconds: 450), (_) => _refresh());
    _refresh();
  }

  @override
  void dispose() { _timer?.cancel(); super.dispose(); }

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
    } catch (_) {}
  }

  String _time(int value) => '${(value ~/ 60000).toString().padLeft(2, '0')}:${((value ~/ 1000) % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final text = Colors.white;
    return Scaffold(
      backgroundColor: const Color(0xFF4B392E),
      body: SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(22, 14, 22, 20), child: Column(children: [
        Row(children: [GestureDetector(onTap: () => Navigator.of(context).pop(), child: const AppSvgIcon('chevron-down', color: Colors.white, size: 26)), const Spacer(), const Text('A reproduzir', style: TextStyle(color: Colors.white70, fontSize: 14)), const Spacer(), GestureDetector(onTap: () => MediaLibraryService.stop(), child: const AppSvgIcon('more', color: Colors.white, size: 24))]),
        const Spacer(),
        Container(width: double.infinity, constraints: const BoxConstraints(maxWidth: 410), height: 330, decoration: BoxDecoration(color: const Color(0xFF725849), borderRadius: BorderRadius.circular(9)), child: const Center(child: AppSvgIcon('music', color: Colors.white, size: 112))),
        const SizedBox(height: 31),
        Align(alignment: Alignment.centerLeft, child: Text(_track.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: text, fontSize: 25, fontWeight: FontWeight.w700, height: 1.16))),
        const SizedBox(height: 6),
        Align(alignment: Alignment.centerLeft, child: Text(_track.artist, style: const TextStyle(color: Colors.white70, fontSize: 16))),
        const Spacer(),
        Row(children: [const AppSvgIcon('heart', color: Colors.white, size: 26), const Spacer(), const Text('Fila de reprodução', style: TextStyle(color: Colors.white, fontSize: 13)), const Spacer(), const AppSvgIcon('more', color: Colors.white, size: 25)]),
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

String _formatDuration(int milliseconds) {
  final seconds = milliseconds ~/ 1000;
  return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
