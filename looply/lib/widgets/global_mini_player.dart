import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../services/media_library_service.dart';
import '../screens/media_library_screen.dart';
import '../theme.dart';
import 'global_sites_fab.dart';
import 'app_svg_icon.dart';

/// Mini-player global e arrastável. Permanece acima das páginas do BrowseIt,
/// mas desaparece enquanto o leitor expandido está aberto.
class GlobalMiniPlayer extends StatefulWidget {
  const GlobalMiniPlayer({super.key});

  @override
  State<GlobalMiniPlayer> createState() => _GlobalMiniPlayerState();
}

class _GlobalMiniPlayerState extends State<GlobalMiniPlayer> {
  Offset? _position;
  Color _dominant = const Color(0xFF343638);
  String? _colorTrackId;
  bool _dragged = false;

  Future<void> _readDominant(MediaFileEntry track) async {
    if (_colorTrackId == track.id) return;
    _colorTrackId = track.id;
    final bytes = track.artwork;
    if (bytes == null || bytes.isEmpty) {
      if (mounted) setState(() => _dominant = const Color(0xFF343638));
      return;
    }
    try {
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 12, targetHeight: 12);
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      codec.dispose();
      if (data == null) return;
      var r = 0, g = 0, b = 0, n = 0;
      for (var i = 0; i + 3 < data.lengthInBytes; i += 4) {
        if (data.getUint8(i + 3) < 96) continue;
        r += data.getUint8(i); g += data.getUint8(i + 1); b += data.getUint8(i + 2); n++;
      }
      if (!mounted || n == 0) return;
      final color = Color.fromARGB(255, (r / n * .44).round(), (g / n * .44).round(), (b / n * .44).round());
      setState(() => _dominant = color);
    } catch (_) {
      if (mounted) setState(() => _dominant = const Color(0xFF343638));
    }
  }

  void _openPlayer(MediaFileEntry track) {
    final context = browseItNavigatorKey.currentContext;
    if (context == null) return;
    unawaited(showMusicPlayerModal(context, track: track, queue: MediaLibraryService.currentQueue));
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<MediaFileEntry?>(
      valueListenable: MediaLibraryService.currentTrack,
      builder: (context, track, _) {
        if (track == null) return const SizedBox.shrink();
        unawaited(_readDominant(track));
        return ValueListenableBuilder<bool>(
          valueListenable: MediaLibraryService.playerExpanded,
          builder: (context, expanded, __) => ValueListenableBuilder<bool>(
            valueListenable: MediaLibraryService.miniPlayerVisible,
            builder: (context, visible, ___) {
              if (expanded || !visible) return const SizedBox.shrink();
              return LayoutBuilder(builder: (context, constraints) {
                const width = 194.0;
                const height = 66.0;
                final maxLeft = (constraints.maxWidth - width - 8).clamp(8.0, double.infinity).toDouble();
                final maxTop = (constraints.maxHeight - height - 10).clamp(8.0, double.infinity).toDouble();
                _position ??= Offset(12, maxTop - 84);
                final safePosition = Offset(_position!.dx.clamp(0.0, maxLeft).toDouble(), _position!.dy.clamp(0.0, maxTop).toDouble());
                return Stack(children: [
                  AnimatedPositioned(
                    duration: _dragged ? Duration.zero : const Duration(milliseconds: 230),
                    curve: Curves.easeOutCubic,
                    left: safePosition.dx,
                    top: safePosition.dy,
                    width: width,
                    height: height,
                    child: GestureDetector(
                      onPanStart: (_) => setState(() => _dragged = true),
                      onPanUpdate: (details) => setState(() => _position = Offset(
                        ((_position?.dx ?? safePosition.dx) + details.delta.dx).clamp(0.0, maxLeft).toDouble(),
                        ((_position?.dy ?? safePosition.dy) + details.delta.dy).clamp(0.0, maxTop).toDouble(),
                      )),
                      onPanEnd: (_) {
                        final current = _position ?? safePosition;
                        setState(() {
                          _dragged = false;
                          _position = Offset(current.dx + width / 2 < constraints.maxWidth / 2 ? 8 : maxLeft, current.dy);
                        });
                      },
                      child: Material(
                        color: _dominant,
                        elevation: 8,
                        shadowColor: Colors.black.withOpacity(.35),
                        borderRadius: BorderRadius.circular(34),
                        clipBehavior: Clip.antiAlias,
                        child: Row(children: [
                          const SizedBox(width: 6),
                          GestureDetector(onTap: () => _openPlayer(track), child: ClipOval(child: SizedBox(width: 52, height: 52, child: track.artwork == null ? Container(color: pillColor(context), child: Center(child: AppSvgIcon('music', color: mainText(context), size: 23))) : Image.memory(track.artwork!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: pillColor(context), child: Center(child: AppSvgIcon('music', color: mainText(context), size: 23))))))),
                          const SizedBox(width: 8),
                          Expanded(child: GestureDetector(onTap: () => _openPlayer(track), child: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600)))),
                          ValueListenableBuilder<bool>(valueListenable: MediaLibraryService.isPlaying, builder: (context, playing, _) => IconButton(padding: EdgeInsets.zero, constraints: const BoxConstraints.tightFor(width: 36, height: 50), onPressed: () => unawaited(playing ? MediaLibraryService.pause() : MediaLibraryService.resume()), icon: AppSvgIcon(playing ? 'pause' : 'play', color: Colors.white, size: 22))),
                          IconButton(padding: EdgeInsets.zero, constraints: const BoxConstraints.tightFor(width: 30, height: 50), onPressed: () => MediaLibraryService.miniPlayerVisible.value = false, icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 20)),
                          const SizedBox(width: 2),
                        ]),
                      ),
                    ),
                  ),
                ]);
              });
            },
          ),
        );
      },
    );
  }
}
