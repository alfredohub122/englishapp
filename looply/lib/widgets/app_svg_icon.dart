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
    this.preserveDuotone = false,
  });

  final String name;
  final double size;
  final Color? color;
  final BoxFit fit;
  final String? semanticLabel;
  final bool preserveDuotone;

  static const Map<String, String> _solar = <String, String>{
    // Navegação e identidade.
    'home': 'home-smile-linear',
    'home-bold': 'home-smile-bold-duotone',
    'ai-models': 'face-scan-square-bold-duotone',
    'profile': 'user-circle-linear',
    'profile-bold': 'user-circle-bold-duotone',
    'new-chat': 'pen-new-square-linear',
    'history': 'history-bold-duotone',
    'copy': 'copy-linear',
    'comment': 'chat-round-line-linear',
    'send': 'plain-linear',
    'folder-open': 'folder-open-linear',
    'file-pdf': 'file-text-bold-duotone',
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
    'voice': 'soundwave-linear',
    'open-in-new': 'square-top-down-linear',
    'star': 'star-linear',
    'lock': 'lock-keyhole-linear',
    'warning': 'danger-triangle-bold-duotone',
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
    'folder': 'folder-2-bold-duotone',
    'document': 'file-text-bold-duotone',
    'document-text': 'document-text-bold-duotone',
    'downloads': 'download-minimalistic-bold-duotone',
    'photo': 'gallery-bold-duotone',
    'video': 'videocamera-record-bold-duotone',
    'music': 'music-library-2-bold-duotone',
    'queue': 'playlist-bold-duotone',
    'bookmarks': 'bookmark-bold-duotone',
    'bookmark': 'bookmark-linear',
    'bookmark-filled': 'bookmark-bold-duotone',
    'games': 'gamepad-bold-duotone',
    'calculator': 'calculator-bold-duotone',
    'extensions': 'puzzle-bold-duotone',
    'archive': 'archive-bold-duotone',
    'printer': 'printer-bold-duotone',
    'mail': 'letter-bold-duotone',
    'notifications': 'bell-bold-duotone',
    'status-saver': 'chat-round-video-bold-duotone',

    // Definições com símbolos específicos (sem reutilizar o globo).
    'settings': 'settings-minimalistic-bold-duotone',
    'settings-bold': 'settings-minimalistic-bold-duotone',
    'appearance': 'pallete-2-bold-duotone',
    'security': 'shield-check-bold-duotone',
    'language': 'translation-bold-duotone',
    'browser': 'monitor-smartphone-bold-duotone',
    'activity': 'chart-2-bold-duotone',
    'tools': 'widget-2-linear',
    'tools-bold': 'widget-2-bold-duotone',
    'search': 'magnifer-linear',
    'search-engine': 'magnifer-linear',
    'global': 'global-linear',
    'convert': 'square-sort-vertical-linear',
    'sliders-horizontal': 'tuning-2-linear',
    'timer': 'stopwatch-linear',
    'back': 'alt-arrow-left-linear',
    'close': 'close-linear',
    'play': 'play-bold',
    'pause': 'pause-bold',
    'previous': 'skip-previous-bold',
    'next': 'skip-next-bold',
    'more': 'menu-dots-vertical-bold-duotone',
    'more-vertical': 'menu-dots-vertical-bold-duotone',
    'pin': 'pin-linear',
    'menu': 'menu-2-linear',
    'plus': 'add-linear',
    'check': 'check-circle-bold',
    'chevron-down': 'alt-arrow-down-linear',
    'chevron-right': 'alt-arrow-right-linear',
    'trash': 'trash-bin-trash-linear',
    'link': 'link-linear',
    'list': 'list-linear',
    'list-select': 'checklist-minimalistic-linear',
    'lyrics': 'document-text-linear',
    'heart': 'heart-linear',
    'heart-bold': 'heart-bold',
    'repost': 'repeat-linear',
    'heart-filled': 'heart-bold-duotone',
    'refresh': 'refresh-linear',
    'share': 'share-linear',
    'thumbs-up': 'like-linear',
    'thumbs-up-filled': 'like-bold-duotone',
    'thumbs-down': 'dislike-linear',
    'thumbs-down-filled': 'dislike-bold-duotone',
    'quote': 'quote-up-linear',
    'format-text': 'text-field-linear',
    'poll': 'chart-square-linear',
    'redo': 'redo-linear',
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
    final requestedSize = size.isFinite && size > 0 ? size : 24.0;
    final iconSize = requestedSize;
    final solarName = _solar[name];
    var iconColor = color;
    if (iconColor != null &&
        Theme.of(context).brightness == Brightness.light &&
        iconColor.red < 75 &&
        iconColor.green < 75 &&
        iconColor.blue < 75) {
      iconColor = Color.lerp(iconColor, const Color(0xFF555B61), .20);
    }
    if (solarName != null) {
      return SolarIcon(
        name: solarName,
        fallbackAsset: 'none',
        size: iconSize,
        color: preserveDuotone ? null : iconColor,
        preserveDuotone: preserveDuotone,
        fit: fit,
        semanticLabel: semanticLabel,
      );
    }
    return SizedBox(width: iconSize, height: iconSize);
  }
}
