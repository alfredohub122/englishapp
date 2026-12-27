part of '../rich_text_renderer.dart';

/// Adapta os IconData herdados do renderer para os SVGs locais do BrowseIt.
/// Assim, tabelas, alertas, gráficos e cartões meteorológicos não introduzem
/// uma segunda família de ícones na interface.
class _RichMaterialIcon extends StatelessWidget {
  const _RichMaterialIcon(this.icon, {this.size = 20, this.color});
  final IconData icon;
  final double size;
  final Color? color;

  static final Map<int, String> _aliases = <int, String>{
    Icons.ac_unit_rounded.codePoint: 'snowflake',
    Icons.analytics_rounded.codePoint: 'analytics',
    Icons.article_outlined.codePoint: 'article',
    Icons.bar_chart_rounded.codePoint: 'chart',
    Icons.calendar_month_rounded.codePoint: 'calendar',
    Icons.check_box_outline_blank_rounded.codePoint: 'check-box',
    Icons.check_box_rounded.codePoint: 'check-box',
    Icons.check_circle_outline_rounded.codePoint: 'check',
    Icons.check_circle_rounded.codePoint: 'check',
    Icons.check_rounded.codePoint: 'check',
    Icons.checklist_rounded.codePoint: 'list-select',
    Icons.circle_outlined.codePoint: 'circle',
    Icons.cloud_rounded.codePoint: 'cloud',
    Icons.compare_arrows_rounded.codePoint: 'compare',
    Icons.copy_rounded.codePoint: 'copy',
    Icons.dashboard_rounded.codePoint: 'dashboard',
    Icons.error_outline_rounded.codePoint: 'warning',
    Icons.format_list_numbered_rounded.codePoint: 'format-list',
    Icons.help_outline_rounded.codePoint: 'help',
    Icons.info_outline_rounded.codePoint: 'info',
    Icons.link_rounded.codePoint: 'link',
    Icons.list_alt_rounded.codePoint: 'list',
    Icons.location_on_outlined.codePoint: 'map-pin',
    Icons.location_on_rounded.codePoint: 'map-pin',
    Icons.photo_library_outlined.codePoint: 'photo',
    Icons.remove_circle_outline_rounded.codePoint: 'remove-circle',
    Icons.shopping_bag_outlined.codePoint: 'shopping-bag',
    Icons.show_chart_rounded.codePoint: 'chart',
    Icons.star_outline_rounded.codePoint: 'star',
    Icons.star_rounded.codePoint: 'star',
    Icons.thunderstorm.codePoint: 'thunderstorm',
    Icons.timeline_rounded.codePoint: 'timeline',
    Icons.track_changes_rounded.codePoint: 'activity',
    Icons.warning_amber_rounded.codePoint: 'warning',
    Icons.water_drop_rounded.codePoint: 'water-drop',
    Icons.wb_sunny_rounded.codePoint: 'sun',
  };

  @override
  Widget build(BuildContext context) => AppSvgIcon(
        _aliases[icon.codePoint] ?? 'info',
        size: size,
        color: color,
      );
}

/// Paleta leve para o renderer RichAiText. Adapta o componente do projeto de
/// referência às cores do BrowseIt sem depender do tema do outro aplicativo.
class BrowseRichTextPalette {
  const BrowseRichTextPalette({
    required this.isDark,
    required this.primary,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.outline,
    required this.pageBackground,
    required this.hover,
  });

  final bool isDark;
  final Color primary;
  final Color onSurface;
  final Color onSurfaceVariant;
  final Color outline;
  final Color pageBackground;
  final Color hover;

  factory BrowseRichTextPalette.fromContext(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return BrowseRichTextPalette(
      isDark: dark,
      primary: accentColor(context),
      onSurface: mainText(context),
      onSurfaceVariant: mutedText(context),
      outline: lineColor(context),
      pageBackground: pageBg(context),
      hover: pillColor(context),
    );
  }
}
