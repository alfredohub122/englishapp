import 'package:flutter/material.dart';

import 'svg_asset_icon.dart';

/// Ícone de interface do BrowseIt, resolvido por nomes funcionais estáveis.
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

  static const Map<String, String> _assets = <String, String>{
    'activity': 'assets/icons/svg/data/chart_filled.svg',
    'adblock': 'assets/icons/svg/settings/security_filled.svg',
    'ai-models': 'assets/icons/svg/ai/face_scan_square.svg',
    'analytics': 'assets/icons/svg/data/chart_filled.svg',
    'appearance': 'assets/icons/svg/settings/appearance.svg',
    'archive': 'assets/icons/svg/files/archive_filled.svg',
    'arrow-down': 'assets/icons/svg/actions/arrow_down.svg',
    'arrow-right': 'assets/icons/svg/navigation/chevron_right.svg',
    'arrow-up': 'assets/icons/svg/actions/arrow_up.svg',
    'article': 'assets/icons/svg/files/document_text_filled.svg',
    'back': 'assets/icons/svg/navigation/chevron_left.svg',
    'bookmark': 'assets/icons/svg/actions/bookmark_filled.svg',
    'bookmark-filled': 'assets/icons/svg/actions/bookmark_filled.svg',
    'bookmarks': 'assets/icons/svg/actions/bookmark_filled.svg',
    'broken-image': 'assets/icons/svg/media/gallery_filled.svg',
    'browser': 'assets/icons/svg/browser/browser_filled.svg',
    'calculator': 'assets/icons/svg/tools/calculator.svg',
    'calendar': 'assets/icons/svg/data/calendar.svg',
    'camera': 'assets/icons/svg/media/camera.svg',
    'chart': 'assets/icons/svg/data/chart_filled.svg',
    'check': 'assets/icons/svg/actions/check.svg',
    'check-box': 'assets/icons/svg/data/checklist.svg',
    'chevron-down': 'assets/icons/svg/navigation/chevron_down.svg',
    'chevron-right': 'assets/icons/svg/navigation/chevron_right.svg',
    'circle': 'assets/icons/svg/actions/circle.svg',
    'close': 'assets/icons/svg/actions/close.svg',
    'cloud': 'assets/icons/svg/weather/cloud.svg',
    'code': 'assets/icons/svg/browser/code.svg',
    'comment': 'assets/icons/svg/actions/comment.svg',
    'compare': 'assets/icons/svg/data/compare.svg',
    'compass': 'assets/icons/svg/browser/compass.svg',
    'convert': 'assets/icons/svg/data/compare.svg',
    'copy': 'assets/icons/svg/actions/copy.svg',
    'dashboard': 'assets/icons/svg/data/widgets_outlined.svg',
    'default-browser': 'assets/icons/svg/browser/browser_filled.svg',
    'desktop': 'assets/icons/svg/browser/desktop.svg',
    'desktop-off': 'assets/icons/svg/browser/desktop_off.svg',
    'document': 'assets/icons/svg/files/document_text_filled.svg',
    'document-list': 'assets/icons/svg/data/checklist.svg',
    'document-text': 'assets/icons/svg/files/document_text_filled.svg',
    'downloads': 'assets/icons/svg/files/download_filled.svg',
    'edit': 'assets/icons/svg/actions/edit.svg',
    'equalizer': 'assets/icons/svg/settings/settings_filled.svg',
    'equalizer-bars': 'assets/icons/svg/media/equalizer.svg',
    'extensions': 'assets/icons/svg/actions/extensions_filled.svg',
    'eye': 'assets/icons/svg/browser/eye.svg',
    'eye-off': 'assets/icons/svg/browser/eye_off.svg',
    'file-pdf': 'assets/icons/svg/files/document_text_filled.svg',
    'find-in-page': 'assets/icons/svg/browser/find_in_page.svg',
    'folder': 'assets/icons/svg/files/folder.svg',
    'folder-open': 'assets/icons/svg/files/folder.svg',
    'football': 'assets/icons/svg/actions/football.svg',
    'format-list': 'assets/icons/svg/data/checklist.svg',
    'format-text': 'assets/icons/svg/actions/text.svg',
    'games': 'assets/icons/svg/games/gamepad.svg',
    'global': 'assets/icons/svg/browser/globe.svg',
    'heart': 'assets/icons/svg/media/heart_outlined.svg',
    'heart-bold': 'assets/icons/svg/media/heart_filled.svg',
    'heart-filled': 'assets/icons/svg/media/heart_filled.svg',
    'help': 'assets/icons/svg/actions/info.svg',
    'history': 'assets/icons/svg/actions/history_filled.svg',
    'home': 'assets/icons/svg/navigation/home_outlined.svg',
    'home-bold': 'assets/icons/svg/navigation/home_filled.svg',
    'image-error': 'assets/icons/svg/media/image_error.svg',
    'import': 'assets/icons/svg/actions/arrow_up.svg',
    'incognito': 'assets/icons/svg/browser/incognito_outlined.svg',
    'incognito-bold': 'assets/icons/svg/browser/incognito_filled.svg',
    'info': 'assets/icons/svg/actions/info.svg',
    'language': 'assets/icons/svg/settings/translate_filled.svg',
    'link': 'assets/icons/svg/actions/link.svg',
    'list': 'assets/icons/svg/data/checklist.svg',
    'list-select': 'assets/icons/svg/data/checklist.svg',
    'lock': 'assets/icons/svg/settings/lock.svg',
    'lyrics': 'assets/icons/svg/files/document_text_filled.svg',
    'mail': 'assets/icons/svg/actions/mail.svg',
    'map-pin': 'assets/icons/svg/browser/map_pin.svg',
    'menu': 'assets/icons/svg/navigation/menu.svg',
    'microphone': 'assets/icons/svg/media/microphone.svg',
    'moon': 'assets/icons/svg/weather/moon.svg',
    'more': 'assets/icons/svg/actions/more_vertical.svg',
    'more-vertical': 'assets/icons/svg/actions/more_vertical.svg',
    'music': 'assets/icons/svg/media/music_filled.svg',
    'new-chat': 'assets/icons/svg/actions/new_chat.svg',
    'next': 'assets/icons/svg/media/next.svg',
    'notifications': 'assets/icons/svg/actions/notifications.svg',
    'open-in-new': 'assets/icons/svg/browser/browser_filled.svg',
    'paper': 'assets/icons/svg/files/archive_filled.svg',
    'pause': 'assets/icons/svg/media/pause_filled.svg',
    'photo': 'assets/icons/svg/media/gallery_filled.svg',
    'pin': 'assets/icons/svg/actions/pin.svg',
    'play': 'assets/icons/svg/media/play_filled.svg',
    'plus': 'assets/icons/svg/actions/add_circle.svg',
    'poll': 'assets/icons/svg/data/chart_filled.svg',
    'previous': 'assets/icons/svg/media/previous.svg',
    'printer': 'assets/icons/svg/files/printer_filled.svg',
    'profile': 'assets/icons/svg/navigation/profile_outlined.svg',
    'profile-bold': 'assets/icons/svg/navigation/profile_filled.svg',
    'queue': 'assets/icons/svg/media/music_filled.svg',
    'quote': 'assets/icons/svg/actions/quote_up.svg',
    'radio-dot': 'assets/icons/svg/actions/circle.svg',
    'redo': 'assets/icons/svg/actions/redo.svg',
    'refresh': 'assets/icons/svg/actions/redo.svg',
    'remove-circle': 'assets/icons/svg/actions/remove_circle.svg',
    'repost': 'assets/icons/svg/actions/repeat.svg',
    'search': 'assets/icons/svg/browser/search.svg',
    'search-engine': 'assets/icons/svg/browser/search.svg',
    'search-in-page': 'assets/icons/svg/browser/find_in_page.svg',
    'security': 'assets/icons/svg/settings/security_filled.svg',
    'send': 'assets/icons/svg/actions/send.svg',
    'settings': 'assets/icons/svg/settings/settings_filled.svg',
    'settings-bold': 'assets/icons/svg/settings/settings_filled.svg',
    'share': 'assets/icons/svg/actions/share.svg',
    'shopping-bag': 'assets/icons/svg/actions/shopping_bag.svg',
    'sliders-horizontal': 'assets/icons/svg/settings/settings_filled.svg',
    'snowflake': 'assets/icons/svg/weather/snowflake.svg',
    'speed': 'assets/icons/svg/data/speed.svg',
    'star': 'assets/icons/svg/actions/star.svg',
    'sun': 'assets/icons/svg/weather/sun.svg',
    'tabs-counter': 'assets/icons/svg/navigation/tabs.svg',
    'theme': 'assets/icons/svg/settings/theme.svg',
    'thumbs-down': 'assets/icons/svg/media/thumbs_down_outlined.svg',
    'thumbs-down-filled': 'assets/icons/svg/media/thumbs_down_filled.svg',
    'thumbs-up': 'assets/icons/svg/media/thumbs_up_outlined.svg',
    'thumbs-up-filled': 'assets/icons/svg/media/thumbs_up_filled.svg',
    'thunderstorm': 'assets/icons/svg/weather/cloud_storm.svg',
    'timeline': 'assets/icons/svg/data/chart_filled.svg',
    'timer': 'assets/icons/svg/data/stopwatch.svg',
    'tools': 'assets/icons/svg/data/widgets_outlined.svg',
    'tools-bold': 'assets/icons/svg/data/widgets_filled.svg',
    'transfer-horizontal': 'assets/icons/svg/actions/transfer_horizontal.svg',
    'translate': 'assets/icons/svg/settings/translate_filled.svg',
    'trash': 'assets/icons/svg/actions/delete.svg',
    'upload': 'assets/icons/svg/actions/arrow_up.svg',
    'video': 'assets/icons/svg/media/video.svg',
    'voice': 'assets/icons/svg/media/equalizer.svg',
    'warning': 'assets/icons/svg/actions/warning.svg',
    'water-drop': 'assets/icons/svg/weather/water_drop.svg',
    'weather': 'assets/icons/svg/weather/cloud_sun.svg',
    'zoom-in': 'assets/icons/svg/browser/zoom_in.svg',
    'zoom-out': 'assets/icons/svg/browser/zoom_out.svg',
  };

  @override
  Widget build(BuildContext context) {
    final iconSize = size.isFinite && size > 0 ? size : 24.0;
    final asset = _assets[name];
    if (asset == null) return SizedBox(width: iconSize, height: iconSize);

    var iconColor = color;
    if (iconColor != null &&
        Theme.of(context).brightness == Brightness.light &&
        iconColor.red < 75 && iconColor.green < 75 && iconColor.blue < 75) {
      iconColor = Color.lerp(iconColor, const Color(0xFF555B61), .20);
    }

    return SvgAssetIcon(
      assetPath: asset,
      size: iconSize,
      color: preserveDuotone ? null : iconColor,
      preserveDuotone: preserveDuotone,
      fit: fit,
      semanticLabel: semanticLabel,
    );
  }
}
