import 'package:flutter/material.dart';

/// Switch nativo Material 3 compacto com check no estado ativo.
class M3ExpressiveSwitch extends StatelessWidget {
  const M3ExpressiveSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final activeTrack = isDark
        ? const Color(0xFFF2F2F7)
        : const Color(0xFF1C1C1E);

    final activeThumb = isDark
        ? const Color(0xFF1C1C1E)
        : const Color(0xFFFFFFFF);

    final activeCheck = isDark
        ? const Color(0xFFFFFFFF)
        : const Color(0xFF1C1C1E);

    final inactiveTrack = isDark
        ? const Color(0xFF444448)
        : const Color(0xFFE5E5EA);

    final inactiveThumb = isDark
        ? const Color(0xFFBDBDC3)
        : const Color(0xFFFAFAFC);

    final inactiveOutline = isDark
        ? const Color(0xFF77777D)
        : const Color(0xFFBFC0C6);

    final switchTheme = Theme.of(context).copyWith(
      useMaterial3: true,
      switchTheme: SwitchThemeData(
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: EdgeInsets.zero,

        thumbColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.disabled)) {
            return isDark
                ? const Color(0xFF77777D)
                : const Color(0xFFD1D1D6);
          }

          if (states.contains(WidgetState.selected)) {
            return activeThumb;
          }

          return inactiveThumb;
        }),

        trackColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.disabled)) {
            return isDark
                ? const Color(0xFF303034)
                : const Color(0xFFEDEDF0);
          }

          if (states.contains(WidgetState.selected)) {
            return activeTrack;
          }

          return inactiveTrack;
        }),

        trackOutlineColor:
            WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected) ||
              states.contains(WidgetState.disabled)) {
            return Colors.transparent;
          }

          return inactiveOutline;
        }),

        trackOutlineWidth:
            WidgetStateProperty.resolveWith<double?>((states) {
          return states.contains(WidgetState.selected) ? 0 : 1;
        }),

        overlayColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.pressed)) {
            return (isDark ? Colors.white : Colors.black)
                .withValues(alpha: .10);
          }

          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.focused)) {
            return (isDark ? Colors.white : Colors.black)
                .withValues(alpha: .06);
          }

          return Colors.transparent;
        }),

        // Ícone M3 nativo: acompanha a animação do movimento do thumb.
        thumbIcon: WidgetStateProperty.resolveWith<Icon?>((states) {
          if (states.contains(WidgetState.selected)) {
            return Icon(
              Icons.check_rounded,
              size: 15,
              color: activeCheck,
            );
          }

          return null;
        }),
      ),
    );

    return Theme(
      data: switchTheme,
      child: SizedBox(
        width: 48,
        height: 32,
        child: Center(
          child: Transform.scale(
            scale: .88,
            child: Switch(
              value: value,
              onChanged: onChanged,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: EdgeInsets.zero,
            ),
          ),
        ),
      ),
    );
  }
}