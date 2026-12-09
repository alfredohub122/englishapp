import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'solar_icon.dart';

/// Ícone da aplicação. Os símbolos principais usam Solar via API Iconify,
/// com cache em disco e fallback para SVGs incluídos no APK.
class AppSvgIcon extends StatelessWidget {
  const AppSvgIcon(
    this.name, {
    super.key,
    this.size = 24,
    this.color,
    this.fit = BoxFit.contain,
    this.semanticLabel,
  });

  final String name;
  final double size;
  final Color? color;
  final BoxFit fit;
  final String? semanticLabel;

  static const Map<String, String> _solar = <String, String>{
    // Navegação principal e identidade BrowseIt.
    'home': 'home-smile-linear',
    'home-bold': 'home-smile-bold-duotone',
    'ai-models': 'face-scan-square-bold-duotone',
    'profile': 'user-circle-linear',
    'profile-bold': 'user-circle-bold-duotone',

    // Ficheiros e biblioteca multimédia: Solar Bold Duotone.
    'folder': 'folder-2-bold-duotone',
    'document': 'file-text-bold-duotone',
    'document-text': 'document-text-bold-duotone',
    'downloads': 'cloud-download-bold-duotone',
    'photo': 'gallery-bold-duotone',
    'video': 'videocamera-record-bold-duotone',
    'music': 'music-library-2-bold-duotone',
    'queue': 'playlist-bold-duotone',
    'bookmarks': 'bookmark-bold-duotone',
    'history': 'history-bold-duotone',
    'games': 'gamepad-bold-duotone',
    'calculator': 'calculator-bold-duotone',
    'sliders-horizontal': 'settings-bold-duotone',
    'timer': 'stopwatch-bold-duotone',
    'code': 'code-square-bold-duotone',
    'extensions': 'puzzle-bold-duotone',
    'archive': 'archive-bold-duotone',
    'printer': 'printer-bold-duotone',
    'mail': 'letter-bold-duotone',
    'notifications': 'bell-bold-duotone',

    // Controlos, ferramentas e configurações.
    'settings': 'settings-bold-duotone',
    'appearance': 'palette-bold-duotone',
    'security': 'shield-check-bold-duotone',
    'language': 'global-bold-duotone',
    'activity': 'chart-2-bold-duotone',
    'tools': 'widget-2-bold-duotone',
    'tools-bold': 'widget-2-bold',
    'search': 'magnifer-linear',
    'back': 'alt-arrow-left-linear',
    'close': 'close-circle-linear',
    'play': 'play-bold',
    'pause': 'pause-bold',
    'previous': 'skip-previous-bold',
    'next': 'skip-next-bold',
  };

  @override
  Widget build(BuildContext context) {
    final solarName = _solar[name];
    if (solarName != null) {
      return SolarIcon(
        name: solarName,
        fallbackAsset: switch (name) {
          'notifications' => 'info',
          'archive' => 'folder',
          _ => name,
        },
        size: size,
        color: color,
        fit: fit,
        semanticLabel: semanticLabel,
      );
    }
    return SvgPicture.asset(
      'assets/icons/svg/app/$name.svg',
      width: size,
      height: size,
      fit: fit,
      semanticsLabel: semanticLabel,
      colorFilter: color == null ? null : ColorFilter.mode(color!, BlendMode.srcIn),
      placeholderBuilder: (_) => SizedBox(width: size, height: size),
    );
  }
}
