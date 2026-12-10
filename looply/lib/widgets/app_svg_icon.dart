import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'solar_icon.dart';

/// Ícone da interface. Os símbolos são Solar; a ausência temporária de um
/// SVG usa um marcador neutro, nunca um ícone legado de outra coleção.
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
    // Navegação e identidade.
    'home': 'home-smile-linear',
    'home-bold': 'home-smile-bold-duotone',
    'ai-models': 'face-scan-square-linear',
    'profile': 'user-circle-linear',
    'profile-bold': 'user-circle-bold-duotone',
    'new-chat': 'pen-new-square-linear',
    'history': 'history-linear',
    'copy': 'copy-linear',
    'comment': 'chat-round-line-linear',
    'send': 'plain-linear',
    'folder-open': 'folder-open-linear',
    'file-pdf': 'file-text-linear',
    'transfer-horizontal': 'transfer-horizontal-linear',
    'compass': 'compass-linear',
    'camera': 'camera-linear',
    'equalizer-bars': 'soundwave-linear',
    'map-pin': 'map-point-linear',
    'weather': 'cloud-sun-linear',
    'image-error': 'gallery-remove-linear',
    'broken-image': 'gallery-minimalistic-linear',
    'tabs-counter': 'square-linear',
    'arrow-right': 'alt-arrow-right-linear',
    'arrow-up': 'alt-arrow-up-linear',
    'calendar': 'calendar-linear',
    'circle': 'circle-linear',
    'radio-dot': 'record-circle-linear',
    'microphone': 'microphone-linear',
    'open-in-new': 'square-top-down-linear',
    'star': 'star-linear',
    'lock': 'lock-keyhole-linear',
    'warning': 'danger-triangle-linear',
    'upload': 'upload-linear',
    'edit': 'pen-linear',
    'arrow-down': 'alt-arrow-down-linear',
    'water-drop': 'waterdrop-linear',
    'snowflake': 'snowflake-linear',
    'cloud': 'cloud-linear',
    'sun': 'sun-linear',
    'thunderstorm': 'cloud-storm-linear',
    'chart': 'chart-2-linear',
    'shopping-bag': 'bag-4-linear',
    'document-list': 'list-check-linear',
    'check-box': 'check-square-linear',
    'remove-circle': 'minus-circle-linear',
    'dashboard': 'widget-2-linear',
    'compare': 'square-sort-vertical-linear',
    'analytics': 'chart-square-linear',
    'help': 'question-circle-linear',
    'article': 'document-text-linear',
    'format-list': 'list-linear',
    'timeline': 'graph-new-linear',

    // Biblioteca e ficheiros — duotone.
    'folder': 'folder-2-linear',
    'document': 'file-text-linear',
    'document-text': 'document-text-linear',
    'downloads': 'download-minimalistic-linear',
    'photo': 'gallery-linear',
    'video': 'videocamera-record-linear',
    'music': 'music-library-2-linear',
    'queue': 'playlist-linear',
    'bookmarks': 'bookmark-linear',
    'games': 'gamepad-linear',
    'calculator': 'calculator-linear',
    'extensions': 'puzzle-linear',
    'archive': 'archive-linear',
    'printer': 'printer-linear',
    'mail': 'letter-linear',
    'notifications': 'bell-linear',
    'status-saver': 'chat-round-video-linear',

    // Definições com símbolos específicos (sem reutilizar o globo).
    'settings': 'settings-minimalistic-linear',
    'settings-bold': 'settings-minimalistic-bold',
    'appearance': 'pallete-2-linear',
    'security': 'shield-check-linear',
    'language': 'translation-linear',
    'browser': 'monitor-smartphone-linear',
    'activity': 'chart-2-linear',
    'tools': 'widget-2-linear',
    'tools-bold': 'widget-2-bold',
    'search': 'magnifer-linear',
    'search-engine': 'magnifer-linear',
    'global': 'global-linear',
    'convert': 'square-sort-vertical-linear',
    'sliders-horizontal': 'tuning-2-linear',
    'timer': 'stopwatch-linear',
    'back': 'alt-arrow-left-linear',
    'close': 'close-linear',
    'play': 'play-linear',
    'pause': 'pause-linear',
    'previous': 'skip-previous-linear',
    'next': 'skip-next-linear',
    'more': 'menu-dots-linear',
    'menu': 'menu-2-linear',
    'plus': 'add-linear',
    'check': 'check-linear',
    'chevron-down': 'alt-arrow-down-linear',
    'chevron-right': 'alt-arrow-right-linear',
    'trash': 'trash-bin-trash-linear',
    'link': 'link-linear',
    'list': 'list-linear',
    'list-select': 'checklist-minimalistic-linear',
    'lyrics': 'document-text-linear',
    'heart': 'heart-linear',
    'heart-filled': 'heart-bold',
    'refresh': 'refresh-linear',
    'share': 'share-linear',
    'theme': 'palette-linear',
    'moon': 'moon-stars-linear',
    'speed': 'speedometer-linear',
    'equalizer': 'tuning-2-linear',
    'incognito': 'incognito-linear',
    'incognito-bold': 'incognito-bold-duotone',
    'info': 'info-circle-linear',
    'paper': 'document-linear',
    'eye': 'eye-linear',
    'eye-off': 'eye-closed-linear',
    'import': 'import-linear',
    'adblock': 'shield-check-linear',
    'search-in-page': 'text-search-linear',
    'find-in-page': 'text-search-linear',
    'zoom-in': 'magnifer-zoom-in-linear',
    'zoom-out': 'magnifer-zoom-out-linear',
    'desktop': 'monitor-linear',
    'desktop-off': 'monitor-camera-linear',
    'translate': 'translation-linear',
    'football': 'football-linear',
    'code': 'code-square-linear',
    'default-browser': 'monitor-smartphone-linear',
  };

  @override
  Widget build(BuildContext context) {
    final iconSize = size < 24 ? 24.0 : size;
    final solarName = _solar[name];
    if (solarName != null) {
      return SolarIcon(
        name: solarName,
        fallbackAsset: 'none',
        size: iconSize,
        color: color,
        fit: fit,
        semanticLabel: semanticLabel,
      );
    }
    return SizedBox(width: iconSize, height: iconSize);
  }
}
