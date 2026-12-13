import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'app_svg_icon.dart';

/// Aliases legados mantidos para compatibilidade de chamadas existentes.
/// A renderização visual dos controlos é feita com os SVGs do BrowseIt.
class AppIcons {
  static const IconData arrowClockwise = Symbols.refresh_rounded;
  static const IconData arrowLeft = Symbols.arrow_back_rounded;
  static const IconData arrowRight = Symbols.arrow_forward_rounded;
  static const IconData arrowUp = Symbols.arrow_upward_rounded;
  static const IconData arrowUpLeft = Symbols.north_west_rounded;
  static const IconData bookmarkSimple = Symbols.bookmark_rounded;
  static const IconData bookmarksSimple = Symbols.bookmarks_rounded;
  static const IconData browser = Symbols.web_rounded;
  static const IconData calendar = Symbols.calendar_month_rounded;
  static const IconData caretDown = Symbols.keyboard_arrow_down_rounded;
  static const IconData caretLeft = Symbols.arrow_back_rounded;
  static const IconData caretRight = Symbols.chevron_right_rounded;
  static const IconData caretUp = Symbols.keyboard_arrow_up_rounded;
  static const IconData check = Symbols.check_rounded;
  static const IconData checkCircle = Symbols.check_circle_rounded;
  static const IconData circle = Symbols.circle_rounded;
  static const IconData circleDot = Symbols.radio_button_checked_rounded;
  static const IconData clockCounterClockwise = Symbols.history_rounded;
  static const IconData statistics = Symbols.bar_chart_rounded;
  static const IconData compass = Symbols.explore_rounded;
  static const IconData copy = Symbols.content_copy_rounded;
  static const IconData dotsThreeVertical = Symbols.more_vert_rounded;
  static const IconData redo = Symbols.redo_rounded;
  static const IconData downloadSimple = Symbols.download_rounded;
  static const IconData envelopeSimple = Symbols.mail_rounded;
  static const IconData eye = Symbols.visibility_rounded;
  static const IconData eyeSlash = Symbols.visibility_off_rounded;
  static const IconData fileArrowUp = Symbols.upload_file_rounded;
  static const IconData gauge = Symbols.speed_rounded;
  static const IconData gear = Symbols.settings_rounded;
  static const IconData globe = Symbols.public_rounded;
  static const IconData language = Symbols.translate_rounded;
  static const IconData aiModels = Symbols.auto_awesome_rounded;
  static const IconData statusSaver = Symbols.chat_rounded;
  static const IconData settings = Symbols.settings_rounded;
  static const IconData house = Symbols.home_rounded;
  static const IconData image = Symbols.image_rounded;
  static const IconData playCircle = Symbols.play_circle_rounded;
  static const IconData sportsEsports = Symbols.sports_esports_rounded;
  static const IconData info = Symbols.info_rounded;
  static const IconData link = Symbols.link_rounded;
  static const IconData list = Symbols.list_rounded;
  static const IconData listChecks = Symbols.checklist_rounded;
  static const IconData lockSimple = Symbols.lock_rounded;
  static const IconData magnifyingGlass = Symbols.search_rounded;
  static const IconData mapPin = Symbols.location_on_rounded;
  static const IconData menu = Symbols.menu_rounded;
  static const IconData person = Symbols.person_rounded;
  static const IconData key = Symbols.key_rounded;
  static const IconData microphone = Symbols.mic_rounded;
  static const IconData moon = Symbols.dark_mode_rounded;
  static const IconData notifications = Symbols.notifications_rounded;
  static const IconData palette = Symbols.palette_rounded;
  static const IconData pencilSimple = Symbols.edit_rounded;
  static const IconData plus = Symbols.add_rounded;
  static const IconData sealCheck = Symbols.verified_rounded;
  static const IconData shield = Symbols.shield_rounded;
  static const IconData shieldCheck = Symbols.verified_user_rounded;
  static const IconData signIn = Symbols.login_rounded;
  static const IconData signOut = Symbols.logout_rounded;
  static const IconData slidersHorizontal = Symbols.tune_rounded;
  static const IconData sparkles = Symbols.auto_awesome_rounded;
  static const IconData squaresFour = Symbols.grid_view_rounded;
  static const IconData trash = Symbols.delete_rounded;
  static const IconData uploadSimple = Symbols.upload_rounded;
  static const IconData wifiSlash = Symbols.wifi_off_rounded;
  static const IconData x = Symbols.close_rounded;
  static const IconData warningCircle = Symbols.warning_rounded;
  static const IconData incognito = Symbols.domino_mask_rounded;

  // Mantém também os glifos usados diretamente pela Activity Kotlin na fonte
  // Rounded empacotada pelo Flutter (o Android reutiliza a mesma fonte).
  static const List<IconData> nativeBrowserGlyphs = [
    Symbols.home_rounded,
    Symbols.tab_rounded,
    Symbols.more_vert_rounded,
    Symbols.arrow_upward_rounded,
    Symbols.arrow_downward_rounded,
    Symbols.close_rounded,
    Symbols.arrow_back_rounded,
    Symbols.arrow_forward_rounded,
    Symbols.add_rounded,
    Symbols.bookmark_rounded,
    Symbols.bookmarks_rounded,
    Symbols.history_rounded,
    Symbols.download_rounded,
    Symbols.refresh_rounded,
    Symbols.search_rounded,
    Symbols.desktop_windows_rounded,
    Symbols.translate_rounded,
    Symbols.text_decrease_rounded,
    Symbols.text_increase_rounded,
    Symbols.print_rounded,
    Symbols.content_copy_rounded,
    Symbols.share_rounded,
    Symbols.info_rounded,
    Symbols.settings_rounded,
    Symbols.open_in_new_rounded,
    Symbols.star_rounded,
    Symbols.domino_mask_rounded,
  ];
  static const IconData tab = Symbols.tab_rounded;
  static const IconData arrowDown = Symbols.arrow_downward_rounded;
  static const IconData desktopWindows = Symbols.desktop_windows_rounded;
  static const IconData translate = Symbols.translate_rounded;
  static const IconData textDecrease = Symbols.text_decrease_rounded;
  static const IconData textIncrease = Symbols.text_increase_rounded;
  static const IconData print = Symbols.print_rounded;
  static const IconData share = Symbols.share_rounded;
  static const IconData openInNew = Symbols.open_in_new_rounded;
  static const IconData star = Symbols.star_rounded;
  static const IconData dominoMask = Symbols.domino_mask_rounded;
}

/// Wrapper compatível com os antigos pontos de utilização de ícones.
/// Resolve cada alias para o SVG correspondente do conjunto BrowseIt.
class AppMaterialIcon extends StatelessWidget {
  const AppMaterialIcon(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.fill,
    this.weight,
    this.grade,
    this.opticalSize,
    this.shadows,
    this.semanticLabel,
    this.textDirection,
    this.applyTextScaling,
  });

  final IconData icon;
  final double? size;
  final Color? color;
  final double? fill;
  final double? weight;
  final double? grade;
  final double? opticalSize;
  final List<Shadow>? shadows;
  final String? semanticLabel;
  final TextDirection? textDirection;
  final bool? applyTextScaling;

  static final Map<int, String> _svgByCodePoint = <int, String>{
    AppIcons.arrowClockwise.codePoint: 'refresh',
    AppIcons.arrowLeft.codePoint: 'back',
    AppIcons.arrowRight.codePoint: 'arrow-right',
    AppIcons.arrowUp.codePoint: 'arrow-up',
    AppIcons.arrowUpLeft.codePoint: 'back',
    AppIcons.bookmarkSimple.codePoint: 'bookmarks',
    AppIcons.bookmarksSimple.codePoint: 'bookmarks',
    AppIcons.browser.codePoint: 'browser',
    AppIcons.calendar.codePoint: 'calendar',
    AppIcons.caretDown.codePoint: 'chevron-down',
    AppIcons.caretLeft.codePoint: 'back',
    AppIcons.caretRight.codePoint: 'chevron-right',
    AppIcons.caretUp.codePoint: 'chevron-down',
    AppIcons.check.codePoint: 'check',
    AppIcons.checkCircle.codePoint: 'check',
    AppIcons.circle.codePoint: 'circle',
    AppIcons.circleDot.codePoint: 'radio-dot',
    AppIcons.clockCounterClockwise.codePoint: 'history',
    AppIcons.statistics.codePoint: 'activity',
    AppIcons.compass.codePoint: 'compass',
    AppIcons.copy.codePoint: 'copy',
    AppIcons.dotsThreeVertical.codePoint: 'more-vertical',
    AppIcons.redo.codePoint: 'redo',
    AppIcons.downloadSimple.codePoint: 'downloads',
    AppIcons.envelopeSimple.codePoint: 'mail',
    AppIcons.eye.codePoint: 'eye',
    AppIcons.eyeSlash.codePoint: 'eye-off',
    AppIcons.fileArrowUp.codePoint: 'import',
    AppIcons.gauge.codePoint: 'speed',
    AppIcons.gear.codePoint: 'settings',
    AppIcons.settings.codePoint: 'settings',
    AppIcons.language.codePoint: 'language',
    AppIcons.aiModels.codePoint: 'ai-models',
    AppIcons.statusSaver.codePoint: 'status-saver',
    AppIcons.globe.codePoint: 'global',
    AppIcons.house.codePoint: 'home',
    AppIcons.image.codePoint: 'photo',
    AppIcons.playCircle.codePoint: 'play',
    AppIcons.sportsEsports.codePoint: 'games',
    AppIcons.info.codePoint: 'info',
    AppIcons.link.codePoint: 'link',
    AppIcons.list.codePoint: 'list',
    AppIcons.listChecks.codePoint: 'list-select',
    AppIcons.lockSimple.codePoint: 'lock',
    AppIcons.magnifyingGlass.codePoint: 'search',
    AppIcons.mapPin.codePoint: 'map-pin',
    AppIcons.menu.codePoint: 'menu',
    AppIcons.microphone.codePoint: 'microphone',
    AppIcons.moon.codePoint: 'moon',
    AppIcons.notifications.codePoint: 'notifications',
    AppIcons.palette.codePoint: 'theme',
    AppIcons.pencilSimple.codePoint: 'edit',
    AppIcons.plus.codePoint: 'plus',
    AppIcons.sealCheck.codePoint: 'shield-check',
    AppIcons.shield.codePoint: 'shield-check',
    AppIcons.shieldCheck.codePoint: 'shield-check',
    AppIcons.signIn.codePoint: 'profile',
    AppIcons.signOut.codePoint: 'profile',
    AppIcons.slidersHorizontal.codePoint: 'equalizer',
    AppIcons.sparkles.codePoint: 'ai-models',
    AppIcons.squaresFour.codePoint: 'games',
    AppIcons.trash.codePoint: 'trash',
    AppIcons.uploadSimple.codePoint: 'upload',
    AppIcons.wifiSlash.codePoint: 'adblock',
    AppIcons.x.codePoint: 'close',
    AppIcons.warningCircle.codePoint: 'warning',
    AppIcons.incognito.codePoint: 'incognito',
    AppIcons.openInNew.codePoint: 'open-in-new',
    AppIcons.star.codePoint: 'star',
    AppIcons.tab.codePoint: 'tabs-counter',
    AppIcons.arrowDown.codePoint: 'arrow-down',
    AppIcons.desktopWindows.codePoint: 'desktop',
    AppIcons.translate.codePoint: 'translate',
    AppIcons.textDecrease.codePoint: 'minus-circle',
    AppIcons.textIncrease.codePoint: 'plus',
    AppIcons.print.codePoint: 'printer',
    AppIcons.share.codePoint: 'share',
    AppIcons.dominoMask.codePoint: 'incognito',
  };

  @override
  Widget build(BuildContext context) {
    final svg = _svgByCodePoint[icon.codePoint] ?? 'info';
    final iconColor = icon.codePoint == AppIcons.trash.codePoint
        ? const Color(0xFFE44848)
        : color;
    return AppSvgIcon(
      svg,
      size: size ?? 24,
      color: iconColor,
      semanticLabel: semanticLabel,
    );
  }
}


/// Botão de navegação simples, sem cápsula/círculo de fundo.
/// Mantém a resposta tátil e a forma do ícone Material Symbols Rounded.
class AppBackButton extends StatelessWidget {
  const AppBackButton({
    super.key,
    required this.tooltip,
    this.onPressed,
    this.color,
    this.size = 24,
    this.buttonSize = 48,
  });

  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;
  final double size;
  final double buttonSize;

  @override
  Widget build(BuildContext context) {
    final foreground = color ?? Theme.of(context).colorScheme.onSurface;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: onPressed ?? () { Navigator.of(context).maybePop(); },
            child: SizedBox(
              width: buttonSize,
              height: buttonSize,
              child: Center(
                child: AppMaterialIcon(
                  AppIcons.arrowLeft,
                  size: size,
                  color: foreground,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
