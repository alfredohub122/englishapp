import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/media_library_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_bar_surface.dart';
import '../../../core/localization/app_localization.dart';
import '../../../shared/widgets/app_icon.dart';
import '../../../shared/widgets/app_loader.dart';
import '../../../shared/widgets/material_switch.dart';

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
      ? <(String, String)>[
          ('recent', appText('sort_recent', context)),
          ('oldest', appText('sort_oldest', context)),
          ('name', appText('sort_name_az', context)),
          ('artist', appText('sort_artist_az', context)),
          ('album', appText('sort_album_az', context)),
          ('duration', appText('sort_longest', context)),
        ]
      : <(String, String)>[
          ('recent', appText('sort_recent', context)),
          ('oldest', appText('sort_oldest', context)),
          ('name', appText('sort_name_az', context)),
          ('largest', appText('sort_largest', context)),
          ('smallest', appText('sort_smallest', context)),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (Theme.of(context).brightness == Brightness.dark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark)
          .copyWith(
        statusBarColor: pageBg(context),
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Theme.of(context).brightness == Brightness.dark ? Brightness.light : Brightness.dark,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        extendBodyBehindAppBar: false,
        backgroundColor: pageBg(context),
        appBar: AppBar(
          flexibleSpace: const FrostedAppBarBackground(),
          forceMaterialTransparency: true,
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            tooltip: appText('back_tooltip', context),
            onPressed: () => Navigator.of(context).maybePop(),
            icon: AppSvgIcon('back', color: text, size: 24),
          ),
          title: Text('${appText('settings', context)} · ${widget.title.toLowerCase()}', style: TextStyle(color: text, fontSize: 20, fontWeight: FontWeight.w700)),
        ),
        body: FrostedAppBarBody(
            toolbarHeight: 56,
            bottomHeight: 0,
            child: _loading
            ? const Center(child: BrowseItLoader(size: 32, strokeWidth: 3))
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                children: [
                  _SectionLabel(appText('sorting', context)),
                  _SettingsCard(
                    children: [
                      for (final option in _sortOptions)
                        _TextChoiceRow(
                          title: option.$2,
                          selected: _sortMode == option.$1,
                          onTap: () => _setSort(option.$1),
                        ),
                    ],
                  ),
                  if (!_audio) ...[
                    const SizedBox(height: 20),
                    _SectionLabel(appText('media_display', context)),
                    _SettingsCard(
                      children: [
                        _TextChoiceRow(title: appText('columns_two', context), selected: _gridColumns == 2, onTap: () => _setGridColumns(2)),
                        _TextChoiceRow(title: appText('columns_three', context), selected: _gridColumns == 3, onTap: () => _setGridColumns(3)),
                        if (_video)
                          _MediaSwitchRow(
                            title: appText('show_video_file_names', context),
                            value: _showVideoNames,
                            onChanged: _setVideoNames,
                          ),
                      ],
                    ),
                  ],
                  if (_audio) ...[
                    const SizedBox(height: 20),
                    _SectionLabel(appText('playback_settings', context)),
                    _SettingsCard(
                      children: [
                        _MediaSwitchRow(
                          title: appText('show_mini_player', context),
                          subtitle: appText('show_mini_player_description', context),
                          value: _miniPlayer,
                          onChanged: _setMiniPlayer,
                        ),
                      ],
                    ),
                  ],
                ],
              )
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
  Widget build(BuildContext context) {
    final radius = children.length == 1 ? 30.0 : 22.0;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: settingsCardColor(context),
        borderRadius: BorderRadius.circular(radius),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Container(height: 3, color: pageBg(context)),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _MediaSwitchRow extends StatelessWidget {
  const _MediaSwitchRow({
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final hasSubtitle = subtitle != null && subtitle!.isNotEmpty;
    return SizedBox(
      width: double.infinity,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: hasSubtitle ? 64 : 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(color: mainText(context), fontSize: 14, fontWeight: FontWeight.w500)),
                    if (hasSubtitle) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: TextStyle(color: mutedText(context), fontSize: 11.5, height: 1.2)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              M3ExpressiveSwitch(value: value, onChanged: onChanged),
            ],
          ),
        ),
      ),
    );
  }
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
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(children: [
              Expanded(child: Text(title, style: TextStyle(color: selected ? accentColor(context) : mainText(context), fontSize: 14, fontWeight: selected ? FontWeight.w700 : FontWeight.w500))),
            ]),
          ),
        ),
      );
}
