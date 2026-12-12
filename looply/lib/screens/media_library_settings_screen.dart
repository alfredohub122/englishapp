import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/media_library_service.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/looply_loader.dart';

class MediaLibrarySettingsScreen extends StatefulWidget {
  const MediaLibrarySettingsScreen({super.key, required this.kind, required this.title});
  final String kind;
  final String title;

  @override
  State<MediaLibrarySettingsScreen> createState() => _MediaLibrarySettingsScreenState();
}

class _MediaLibrarySettingsScreenState extends State<MediaLibrarySettingsScreen> {
  String _sortMode = 'recent';
  int _gridColumns = 2;
  bool _miniPlayer = true;
  bool _showVideoNames = true;
  bool _loading = true;

  bool get _audio => widget.kind == 'audio';
  bool get _video => widget.kind == 'video';

  List<(String, String)> get _sortOptions => _audio
      ? const <(String, String)>[
          ('recent', 'Mais recentes primeiro'),
          ('oldest', 'Mais antigos primeiro'),
          ('name', 'Nome A–Z'),
          ('artist', 'Artista A–Z'),
          ('album', 'Álbum A–Z'),
          ('duration', 'Maior duração'),
        ]
      : const <(String, String)>[
          ('recent', 'Mais recentes primeiro'),
          ('oldest', 'Mais antigos primeiro'),
          ('name', 'Nome A–Z'),
          ('largest', 'Maior tamanho'),
          ('smallest', 'Menor tamanho'),
        ];

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _sortMode = prefs.getString('browseit_media_${widget.kind}_sort') ?? 'recent';
        _gridColumns = prefs.getInt('browseit_media_${widget.kind}_grid_columns') ?? 2;
        _miniPlayer = prefs.getBool('browseit_media_audio_mini_player') ?? true;
        _showVideoNames = prefs.getBool('browseit_media_video_show_names') ?? true;
        _loading = false;
      });
      MediaLibraryService.miniPlayerVisible.value = _miniPlayer;
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setSort(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('browseit_media_${widget.kind}_sort', value);
    if (mounted) setState(() => _sortMode = value);
  }

  Future<void> _setGridColumns(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('browseit_media_${widget.kind}_grid_columns', value);
    if (mounted) setState(() => _gridColumns = value);
  }

  Future<void> _setMiniPlayer(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('browseit_media_audio_mini_player', value);
    MediaLibraryService.miniPlayerVisible.value = value;
    if (mounted) setState(() => _miniPlayer = value);
  }

  Future<void> _setVideoNames(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('browseit_media_video_show_names', value);
    if (mounted) setState(() => _showVideoNames = value);
  }

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: Theme.of(context).brightness == Brightness.dark
          ? SystemUiOverlayStyle.light.copyWith(statusBarColor: pageBg(context), systemNavigationBarColor: pageBg(context))
          : SystemUiOverlayStyle.dark.copyWith(statusBarColor: pageBg(context), systemNavigationBarColor: pageBg(context)),
      child: Scaffold(
        backgroundColor: pageBg(context),
        appBar: AppBar(
          backgroundColor: pageBg(context),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            tooltip: 'Voltar',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: AppSvgIcon('back', color: text, size: 24),
          ),
          title: Text('Definições de ${widget.title.toLowerCase()}', style: TextStyle(color: text, fontSize: 20, fontWeight: FontWeight.w700)),
        ),
        body: _loading
            ? const Center(child: BrowseItLoader(size: 32, strokeWidth: 3))
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                children: [
                  _SectionLabel('Ordenação'),
                  _SettingsCard(
                    children: [
                      for (var i = 0; i < _sortOptions.length; i++) ...[
                        _TextChoiceRow(
                          title: _sortOptions[i].$2,
                          selected: _sortMode == _sortOptions[i].$1,
                          onTap: () => _setSort(_sortOptions[i].$1),
                        ),
                        if (i != _sortOptions.length - 1) Divider(height: 1, indent: 16, endIndent: 16, color: lineColor(context)),
                      ],
                    ],
                  ),
                  if (!_audio) ...[
                    const SizedBox(height: 20),
                    _SectionLabel('Apresentação'),
                    _SettingsCard(
                      children: [
                        _TextChoiceRow(title: 'Duas colunas', selected: _gridColumns == 2, onTap: () => _setGridColumns(2)),
                        Divider(height: 1, indent: 16, endIndent: 16, color: lineColor(context)),
                        _TextChoiceRow(title: 'Três colunas', selected: _gridColumns == 3, onTap: () => _setGridColumns(3)),
                        if (_video) ...[
                          Divider(height: 1, indent: 16, endIndent: 16, color: lineColor(context)),
                          SwitchListTile.adaptive(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                            title: Text('Mostrar nome dos vídeos', style: TextStyle(color: text, fontSize: 14, fontWeight: FontWeight.w500)),
                            value: _showVideoNames,
                            onChanged: _setVideoNames,
                          ),
                        ],
                      ],
                    ),
                  ],
                  if (_audio) ...[
                    const SizedBox(height: 20),
                    _SectionLabel('Reprodução'),
                    _SettingsCard(
                      children: [
                        SwitchListTile.adaptive(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                          title: Text('Mostrar mini leitor', style: TextStyle(color: text, fontSize: 14, fontWeight: FontWeight.w500)),
                          subtitle: Text('Mantém os controlos da música visíveis na biblioteca.', style: TextStyle(color: muted, fontSize: 11.5)),
                          value: _miniPlayer,
                          onChanged: _setMiniPlayer,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 9),
        child: Text(label, style: TextStyle(color: mutedText(context), fontSize: 12.5, fontWeight: FontWeight.w700)),
      );
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: ColoredBox(color: settingsCardColor(context), child: Column(children: children)),
      );
}

class _TextChoiceRow extends StatelessWidget {
  const _TextChoiceRow({required this.title, required this.selected, required this.onTap});
  final String title;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 52,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Expanded(child: Text(title, style: TextStyle(color: selected ? accentColor(context) : mainText(context), fontSize: 14, fontWeight: selected ? FontWeight.w700 : FontWeight.w500))),
            ]),
          ),
        ),
      );
}
